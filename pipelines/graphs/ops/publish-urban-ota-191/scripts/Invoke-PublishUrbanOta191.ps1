#Requires -Version 5.1
<#
.SYNOPSIS
  Pack MaterialClient.Urban Velopack release and publish to formal 191 gateway /updates/urban feed.
.DESCRIPTION
  experimental cook for graphs/ops/publish-urban-ota-191.
  pack (default) builds Velopack artifacts locally (plus Inno Setup installer when ISCC.exe is installed).
  upload -Apply uploads release files to 191 VM /opt/urbanmanagement/updates/urban/ via shared SSH/SCP helpers
  and verifies http://191.12.234.212:5233/updates/urban/releases.win.json and RELEASES.
  verify only checks HTTP endpoints on 191 (direct, bypassing system proxy).
#>
[CmdletBinding()]
param(
    [ValidateSet("pack", "upload", "verify")]
    [string] $Mode = "pack",

    [ValidatePattern('^(\d+\.\d+\.\d+([-.][0-9A-Za-z.]+)?)?$')]
    [string] $Version = "",

    [string] $ReleaseDir = "",

    [switch] $Apply
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$GraphDir = Split-Path -Parent $PSScriptRoot

function Resolve-RepoRoot {
    $dir = $PSScriptRoot
    while ($true) {
        if ((Test-Path (Join-Path $dir ".hagicode")) -and (Test-Path (Join-Path $dir "pipelines"))) {
            return $dir
        }
        $parent = Split-Path -Parent $dir
        if ([string]::IsNullOrWhiteSpace($parent) -or $parent -eq $dir) {
            throw "Cannot resolve MaterialMonospec repo root from $PSScriptRoot"
        }
        $dir = $parent
    }
}

function Resolve-JunctionPath([string] $Path) {
    if (Test-Path -LiteralPath $Path) {
        $item = Get-Item -LiteralPath $Path
        if ($item.Target) {
            $t = @($item.Target)[0]
            if (-not [System.IO.Path]::IsPathRooted($t)) {
                $t = Join-Path (Split-Path -Parent $item.FullName) $t
            }
            return $t
        }
    }
    return $Path
}

function Read-FlatYaml([string] $Path) {
    $map = @{}
    foreach ($line in Get-Content -LiteralPath $Path) {
        if ($line -match '^\s*#' -or [string]::IsNullOrWhiteSpace($line)) { continue }
        if ($line -match '^([A-Za-z0-9_]+):\s*(.*)$') {
            $value = $Matches[2].Trim()
            if ($value -match '\s+#') {
                $value = ($value -split '\s+#', 2)[0].Trim()
            }
            if ($value.Length -ge 2 -and (($value.StartsWith('"') -and $value.EndsWith('"')) -or ($value.StartsWith("'") -and $value.EndsWith("'")))) {
                $value = $value.Substring(1, $value.Length - 2)
            }
            $map[$Matches[1]] = $value
        }
    }
    return $map
}

function Write-Utf8([string] $Path, [string] $Text) {
    [System.IO.File]::WriteAllText($Path, $Text, [System.Text.UTF8Encoding]::new($false))
}

function Invoke-DirectHttpGet([string] $Url) {
    # Use curl.exe --noproxy '*' when available so system HTTP proxies never mask direct 191 reachability.
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($curl) {
        $hdrFile = [System.IO.Path]::GetTempFileName()
        $bodyFile = [System.IO.Path]::GetTempFileName()
        try {
            $prevEa = $ErrorActionPreference; $ErrorActionPreference = "Continue"
            & $curl.Source --noproxy '*' -sS -m 15 -D $hdrFile -o $bodyFile $Url
            $rc = $LASTEXITCODE
            $ErrorActionPreference = $prevEa
            if ($rc -ne 0) { throw "curl GET $Url failed (exit=$rc)" }
            $hdrText = [System.IO.File]::ReadAllText($hdrFile, [System.Text.Encoding]::UTF8)
            $bodyText = [System.IO.File]::ReadAllText($bodyFile, [System.Text.Encoding]::UTF8)
            $status = 0
            if ($hdrText -match 'HTTP/\S+\s+(\d{3})') { $status = [int]$Matches[1] }
            $cacheControl = ""
            if ($hdrText -match '(?mi)^Cache-Control:\s*(.+)$') { $cacheControl = $Matches[1].Trim() }
            return [pscustomobject]@{ StatusCode = $status; CacheControl = $cacheControl; Content = $bodyText }
        } finally {
            Remove-Item -LiteralPath $hdrFile, $bodyFile -Force -ErrorAction SilentlyContinue
        }
    }
    [System.Net.WebRequest]::DefaultWebProxy = New-Object System.Net.WebProxy
    $resp = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 15
    return [pscustomobject]@{
        StatusCode   = [int]$resp.StatusCode
        CacheControl = [string]$resp.Headers["Cache-Control"]
        Content      = [string]$resp.Content
    }
}

$repoRoot = Resolve-RepoRoot
$mcRoot = Resolve-JunctionPath (Join-Path $repoRoot "repos\MaterialClient")
$runId = Get-Date -Format "yyyy-MM-ddTHHmmss"
$runDir = Join-Path $GraphDir ("runs\" + $runId)
$prepareDir = Join-Path $runDir "prepare"
New-Item -ItemType Directory -Force -Path $prepareDir | Out-Null

$resolvedReleaseDir = if ([string]::IsNullOrWhiteSpace($ReleaseDir)) {
    Join-Path $mcRoot ".build-verify\urban-releases-191"
} elseif ([System.IO.Path]::IsPathRooted($ReleaseDir)) {
    $ReleaseDir
} else {
    Join-Path $repoRoot $ReleaseDir
}

if ($Mode -eq "upload" -and -not $Apply) {
    throw "upload writes to production host 191. Re-run with -Mode upload -Apply after the upload-approval gate."
}

$gatewayBaseUrl = "http://191.12.234.212:5233"
$remoteUpdatesRoot = "/opt/urbanmanagement/updates"
$secrets = $null
if ($Mode -eq "upload") {
    $secretsPath = Join-Path $GraphDir "secrets.local.yaml"
    if (-not (Test-Path -LiteralPath $secretsPath)) {
        $fallbackSecrets = Join-Path (Split-Path -Parent $GraphDir) "deploy-urban-acceptance\secrets.local.yaml"
        if (Test-Path -LiteralPath $fallbackSecrets) {
            $secretsPath = $fallbackSecrets
        } else {
            throw "Missing secrets.local.yaml (and fallback deploy-urban-acceptance/secrets.local.yaml not found)."
        }
    }
    $secrets = Read-FlatYaml $secretsPath
    foreach ($key in @("host", "user")) {
        if (-not $secrets.Contains($key) -or [string]::IsNullOrWhiteSpace([string]$secrets[$key])) {
            throw "secrets missing $key ($secretsPath)"
        }
    }
    if (-not $secrets.Contains("port") -or [string]::IsNullOrWhiteSpace([string]$secrets["port"])) {
        $secrets["port"] = "2222"
    }
    if ($secrets.Contains("gatewayBaseUrl") -and -not [string]::IsNullOrWhiteSpace([string]$secrets["gatewayBaseUrl"])) {
        $gatewayBaseUrl = ([string]$secrets["gatewayBaseUrl"]).TrimEnd('/')
    }
    if ($secrets.Contains("remoteUpdatesRoot") -and -not [string]::IsNullOrWhiteSpace([string]$secrets["remoteUpdatesRoot"])) {
        $remoteUpdatesRoot = ([string]$secrets["remoteUpdatesRoot"]).TrimEnd('/')
    }
}

$achieved = "P0"
$deltaFiles = @()
$uploadedFiles = @()
$feedStatus = $null
$feedCacheControl = $null
$feedHasVersion = $false
$feedHasDelta = $false

if ($Mode -eq "pack") {
    if ([string]::IsNullOrWhiteSpace($Version)) {
        throw "Version is required in pack mode (e.g. -Version 2.0.0)."
    }
    $packScript = Join-Path $mcRoot "scripts\pack-urban-ota.ps1"
    Write-Host "[publish-urban-ota-191] Packing MaterialClient.Urban v$Version into $resolvedReleaseDir..." -ForegroundColor Cyan
    & $packScript -Version $Version -OutputDir $resolvedReleaseDir
    if ($LASTEXITCODE -ne 0) {
        throw "pack-urban-ota.ps1 exited with $LASTEXITCODE"
    }
    $deltaFiles = @(Get-ChildItem -Path $resolvedReleaseDir -Filter "*-delta.nupkg" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name)
    $allFiles = @(Get-ChildItem -Path $resolvedReleaseDir -File | Select-Object Name, Length, LastWriteTime)
    Write-Utf8 (Join-Path $prepareDir "release-files.json") ($allFiles | ConvertTo-Json -Depth 4)
    $achieved = "P0"
}

if ($Mode -eq "upload") {
    if (-not (Test-Path -LiteralPath $resolvedReleaseDir)) {
        throw "Release directory not found: $resolvedReleaseDir"
    }
    $filesToUpload = @(Get-ChildItem -Path $resolvedReleaseDir -File | Where-Object {
        $_.Name -in @("releases.win.json", "RELEASES", "assets.win.json") -or
        $_.Extension -in @(".nupkg", ".exe")
    })
    if ($filesToUpload.Count -eq 0) {
        throw "No Velopack release artifacts found in $resolvedReleaseDir"
    }
    $deltaFiles = @($filesToUpload | Where-Object { $_.Name -like "*-delta.nupkg" } | Select-Object -ExpandProperty Name)

    $sharedDir = Join-Path $repoRoot "pipelines\_shared\ops\ssh"
    $sharedResolve = Join-Path $sharedDir "Resolve-SshIdentity.ps1"
    $sharedUnlock = Join-Path $sharedDir "Unlock-SshIdentity.ps1"
    $sharedInvoke = Join-Path $sharedDir "Invoke-SshRemote.ps1"
    $sharedScp = Join-Path $sharedDir "Copy-ScpToRemote.ps1"

    $identityName = "docker-linux-ed25519"
    $identityForSsh = $identityName
    $batchPath = $null
    $passVal = if ($secrets.Contains("identityPassphrase")) { [string]$secrets["identityPassphrase"] } else { "" }

    try {
        if (-not [string]::IsNullOrWhiteSpace($passVal)) {
            $unlocked = & $sharedUnlock -Passphrase $passVal -RepoRoot $repoRoot -IdentityFileName $identityName -PassThru
            $identityForSsh = [string]$unlocked.identityFileName
            $batchPath = [string]$unlocked.identityFile
        } else {
            [void](& $sharedResolve -RepoRoot $repoRoot -IdentityFileName $identityName -HardenAcl -PassThru)
        }

        $sshCommon = @{
            HostName         = [string]$secrets["host"]
            User             = [string]$secrets["user"]
            Port             = [int]$secrets["port"]
            RepoRoot         = $repoRoot
            IdentityFileName = $identityForSsh
        }

        $remoteStage = "/tmp/um-ota-upload/$runId"
        $remoteUrbanDir = "$remoteUpdatesRoot/urban"

        [void](& $sharedInvoke @sshCommon -RemoteCommand "mkdir -p $remoteStage" -EvidenceDir (Join-Path $runDir "ssh-stage") -SkipDestructiveCheck)
        & $sharedScp @sshCommon -LocalPath @($filesToUpload | Select-Object -ExpandProperty FullName) -RemoteDir $remoteStage -EvidenceDir (Join-Path $runDir "scp")

        $installCmd = "set -euo pipefail; sudo install -d -m 755 $remoteUrbanDir; for f in $remoteStage/*; do sudo install -m 644 `"`$f`" `"$remoteUrbanDir/`$(basename `"`$f`")`"; done; rm -rf $remoteStage; ls -lh $remoteUrbanDir"
        [void](& $sharedInvoke @sshCommon -RemoteCommand $installCmd -EvidenceDir (Join-Path $runDir "ssh") -SkipDestructiveCheck)

        $uploadedFiles = @($filesToUpload | Select-Object -ExpandProperty Name)
        $achieved = "P1"
    } finally {
        if ($batchPath -and (Test-Path -LiteralPath $batchPath)) {
            & icacls.exe $batchPath /grant:r "${env:USERNAME}:(F)" | Out-Null
            Remove-Item -LiteralPath $batchPath -Force -ErrorAction SilentlyContinue
        }
    }
}

if ($Mode -eq "upload" -or $Mode -eq "verify") {
    $releasesUrl = "$gatewayBaseUrl/updates/urban/releases.win.json"
    $resp = Invoke-DirectHttpGet $releasesUrl
    $feedStatus = [int]$resp.StatusCode
    $feedCacheControl = [string]$resp.CacheControl
    Write-Utf8 (Join-Path $prepareDir "releases.win.json") $resp.Content

    $parsed = $resp.Content | ConvertFrom-Json
    $assets = @($parsed.Assets)
    $feedHasDelta = @($assets | Where-Object { $_.Type -eq "Delta" }).Count -gt 0
    $feedHasVersion = if ([string]::IsNullOrWhiteSpace($Version)) {
        $assets.Count -gt 0
    } else {
        @($assets | Where-Object { $_.Version -eq $Version }).Count -gt 0
    }

    $relResp = Invoke-DirectHttpGet "$gatewayBaseUrl/updates/urban/RELEASES"
    Write-Utf8 (Join-Path $prepareDir "RELEASES") $relResp.Content

    if ($feedStatus -eq 200 -and $relResp.StatusCode -eq 200 -and $feedHasVersion) {
        $achieved = "P2"
    }
}

$result = if ($Mode -eq "pack" -or $achieved -eq "P2") { "pass" } else { "fail" }
$summary = [ordered]@{
    graphId          = "publish-urban-ota-191"
    graphPath        = "pipelines/graphs/ops/publish-urban-ota-191"
    runId            = $runId
    mode             = $Mode
    result           = $result
    version          = $Version
    achievedLevel    = $achieved
    p3Acceptance     = "pending"
    deltaFiles       = $deltaFiles
    uploadedFiles    = $uploadedFiles
    feedStatus       = $feedStatus
    feedCacheControl = $feedCacheControl
    feedHasVersion   = $feedHasVersion
    feedHasDelta     = $feedHasDelta
}
Write-Utf8 (Join-Path $runDir "summary.json") ($summary | ConvertTo-Json -Depth 5)

$reportLines = @(
    "# publish-urban-ota-191 Run Report ($runId)",
    "",
    "- Mode: ``$Mode``",
    "- Result: **$result**",
    "- Version: ``$Version``",
    "- Achieved Level: **$achieved** (P3 pending user acceptance)",
    "- Uploaded files: $(if ($uploadedFiles.Count -gt 0) { $uploadedFiles -join ', ' } else { 'none' })",
    "- Delta files: $(if ($deltaFiles.Count -gt 0) { $deltaFiles -join ', ' } else { 'none' })",
    "- Feed HTTP Status: $feedStatus ($feedCacheControl)",
    "- Feed Contains Target Version: $feedHasVersion | Contains Delta: $feedHasDelta"
)
Write-Utf8 (Join-Path $runDir "report.md") ($reportLines -join "`n")

Write-Host "[publish-urban-ota-191] Done ($Mode). Result=$result Achieved=$achieved RunDir=pipelines/graphs/ops/publish-urban-ota-191/runs/$runId" -ForegroundColor Green
if ($result -ne "pass") { exit 1 }
