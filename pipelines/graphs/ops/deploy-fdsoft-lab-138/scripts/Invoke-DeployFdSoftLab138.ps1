#Requires -Version 5.1
<#
.SYNOPSIS
  Publish FdSoft.SSO, FdSoft.BasePlatform, and FdSoft.BasePlatform.PublicApi and deploy to lab 138 Docker.
.DESCRIPTION
  experimental cook for graphs/ops/deploy-fdsoft-lab-138.
#>
[CmdletBinding()]
param(
    [ValidateSet("publish", "deploy", "verify")]
    [string] $Mode = "publish",
    [switch] $Apply
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$GraphDir = Split-Path -Parent $PSScriptRoot
$ImageTag = "lab"
$SsoPort = 8500
$BpPort = 8501
$PublicApiPort = 8551

function Resolve-RepoRoot {
    $dir = $PSScriptRoot
    while ($true) {
        if ((Test-Path (Join-Path $dir ".hagicode")) -and (Test-Path (Join-Path $dir "pipelines"))) { return $dir }
        $parent = Split-Path -Parent $dir
        if ([string]::IsNullOrWhiteSpace($parent) -or $parent -eq $dir) { throw "Cannot resolve repo root" }
        $dir = $parent
    }
}

function Read-FlatYaml([string] $Path) {
    $map = @{}
    foreach ($line in Get-Content -LiteralPath $Path) {
        if ($line -match '^\s*#' -or [string]::IsNullOrWhiteSpace($line)) { continue }
        if ($line -match '^([A-Za-z0-9_]+):\s*(.*)$') {
            $value = $Matches[2].Trim()
            if ($value.Length -ge 2 -and $value.StartsWith('"') -and $value.EndsWith('"')) {
                $value = $value.Substring(1, $value.Length - 2)
            }
            $map[$Matches[1]] = $value
        }
    }
    return $map
}

function Resolve-JunctionTarget([string] $Path) {
    $item = Get-Item -LiteralPath $Path
    if ($item.Target) {
        $t = @($item.Target)[0]
        if (-not [System.IO.Path]::IsPathRooted($t)) { $t = Join-Path (Split-Path -Parent $item.FullName) $t }
        return $t
    }
    return $item.FullName
}

function Write-Utf8([string] $Path, [string] $Text) {
    [System.IO.File]::WriteAllText($Path, $Text, [System.Text.UTF8Encoding]::new($false))
}

function ConvertTo-EncodedCommand([string] $Script) {
    return [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($Script))
}

$repoRoot = Resolve-RepoRoot
$runId = Get-Date -Format "yyyy-MM-ddTHHmmss"
$runDir = Join-Path $GraphDir ("runs\" + $runId)
$prepare = Join-Path $runDir "prepare"
New-Item -ItemType Directory -Force -Path $prepare | Out-Null

$ssh = Join-Path $repoRoot "pipelines\_shared\ops\ssh\Invoke-SshRemote.ps1"
$scp = Join-Path $repoRoot "pipelines\_shared\ops\ssh\Copy-ScpToRemote.ps1"

if ($Mode -eq "deploy" -and -not $Apply) {
    throw "deploy writes the lab host. Re-run with -Mode deploy -Apply."
}

$secrets = $null
if ($Mode -ne "publish") {
    $secretsPath = Join-Path $GraphDir "secrets.local.yaml"
    if (-not (Test-Path -LiteralPath $secretsPath)) {
        throw "Missing secrets.local.yaml. Copy secrets.example.yaml and fill host, user, remoteWork, remoteComposeDir, urbanComposeDir."
    }
    $secrets = Read-FlatYaml $secretsPath
    foreach ($key in @("host", "user", "remoteWork", "remoteComposeDir", "urbanComposeDir")) {
        if (-not $secrets.Contains($key) -or [string]::IsNullOrWhiteSpace([string]$secrets[$key])) {
            throw "secrets.local.yaml missing $key"
        }
    }
    if (-not $secrets.Contains("port") -or [string]::IsNullOrWhiteSpace([string]$secrets["port"])) {
        $secrets["port"] = "22"
    }
}

function Invoke-LabSsh([string] $Script, [string] $EvidenceName) {
    $enc = ConvertTo-EncodedCommand $Script
    $invokeArgs = @{
        HostName              = [string]$secrets["host"]
        User                  = [string]$secrets["user"]
        Port                  = [int]$secrets["port"]
        RemoteCommand         = "powershell -NoProfile -EncodedCommand $enc"
        RepoRoot              = $repoRoot
        ConnectTimeoutSeconds = 30
    }
    if (-not [string]::IsNullOrWhiteSpace($EvidenceName)) {
        $invokeArgs.EvidenceDir = Join-Path $runDir $EvidenceName
    }
    if ($secrets.Contains("password") -and -not [string]::IsNullOrWhiteSpace([string]$secrets["password"])) {
        $invokeArgs.Password = [string]$secrets["password"]
    }
    return (& $ssh @invokeArgs)
}

function Invoke-LabScp([string[]] $Paths) {
    $copyArgs = @{
        HostName    = [string]$secrets["host"]
        User        = [string]$secrets["user"]
        Port        = [int]$secrets["port"]
        LocalPath   = $Paths
        RemoteDir   = ([string]$secrets["remoteWork"] -replace '\\', '/')
        RepoRoot    = $repoRoot
        EvidenceDir = Join-Path $runDir "scp"
    }
    if ($secrets.Contains("password") -and -not [string]::IsNullOrWhiteSpace([string]$secrets["password"])) {
        $copyArgs.Password = [string]$secrets["password"]
    }
    & $scp @copyArgs
}

$bundlePath = $null
if ($Mode -ne "verify") {
    $stage = Join-Path $prepare "stage"
    New-Item -ItemType Directory -Force -Path (Join-Path $stage "services") | Out-Null

    $ssoProj = Join-Path (Resolve-JunctionTarget (Join-Path $repoRoot "repos\FdSoft.SSO")) "FdSoft.SSO.WebApi\FdSoft.SSO.WebApi.csproj"
    $bpProj  = Join-Path (Resolve-JunctionTarget (Join-Path $repoRoot "repos\FdSoft.BasePlatform")) "FdSoft.BasePlatform\FdSoft.BasePlatform.csproj"
    $paProj  = Join-Path (Resolve-JunctionTarget (Join-Path $repoRoot "repos\FdSoft.BasePlatform.PublicApi")) "FdSoft.BasePlatform.PublicApi.csproj"

    $targets = @(
        @{ Name = "sso";          Proj = $ssoProj },
        @{ Name = "baseplatform"; Proj = $bpProj  },
        @{ Name = "publicapi";    Proj = $paProj  }
    )

    foreach ($t in $targets) {
        Write-Host "[fdsoft-lab-138] dotnet publish $($t.Name)"
        $outDir = Join-Path $stage ("services\" + $t.Name)
        & dotnet publish $t.Proj -c Release -o $outDir --nologo -v quiet
        if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed for $($t.Name): $LASTEXITCODE" }
    }

    # BasePlatform uses Lazy.Captcha.Core 2.0.6 -> SkiaSharp 2.88.3 without Linux native assets.
    # Inject libSkiaSharp.so (NoDependencies) into the published output so Linux containers work without modifying repos/.
    $skiaCacheDir = Join-Path $repoRoot "_tmp\skiasharp-linux-2.88.3"
    $skiaSo = Join-Path $skiaCacheDir "runtimes\linux-x64\native\libSkiaSharp.so"
    if (-not (Test-Path -LiteralPath $skiaSo)) {
        Write-Host "[fdsoft-lab-138] Downloading SkiaSharp.NativeAssets.Linux.NoDependencies 2.88.3..."
        $nupkg = Join-Path $repoRoot "_tmp\skiasharp.linux.2.88.3.nupkg"
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $nupkg) | Out-Null
        Invoke-WebRequest -Uri "https://api.nuget.org/v3-flatcontainer/skiasharp.nativeassets.linux.nodependencies/2.88.3/skiasharp.nativeassets.linux.nodependencies.2.88.3.nupkg" -OutFile $nupkg -UseBasicParsing
        if (Test-Path -LiteralPath $skiaCacheDir) { Remove-Item -Recurse -Force -LiteralPath $skiaCacheDir }
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [System.IO.Compression.ZipFile]::ExtractToDirectory($nupkg, $skiaCacheDir)
    }
    Copy-Item -Force -LiteralPath $skiaSo -Destination (Join-Path $stage "services\baseplatform\libSkiaSharp.so")

    Copy-Item -Force -LiteralPath (Join-Path $GraphDir "docker\Dockerfile") -Destination (Join-Path $stage "Dockerfile")
    Copy-Item -Force -LiteralPath (Join-Path $GraphDir "docker\compose.yaml") -Destination (Join-Path $stage "compose.yaml")

    $bundlePath = Join-Path $prepare "fdsoft-lab-bundle.tar.gz"
    Write-Host "[fdsoft-lab-138] Packaging bundle..."
    & tar.exe -czf $bundlePath -C $stage Dockerfile compose.yaml services
    if ($LASTEXITCODE -ne 0) { throw "tar bundle failed: $LASTEXITCODE" }
    $sizeMb = [math]::Round((Get-Item -LiteralPath $bundlePath).Length / 1MB, 1)
    Write-Host "[fdsoft-lab-138] Bundle ready: $bundlePath ($sizeMb MB)"
}

$buildResult = "SKIPPED"
if ($Mode -eq "deploy") {
    $remoteWork = [string]$secrets["remoteWork"]
    $remoteComposeDir = [string]$secrets["remoteComposeDir"]
    $urbanComposeDir = [string]$secrets["urbanComposeDir"]

    Write-Host "[fdsoft-lab-138] Ensuring remote work dir..."
    Invoke-LabSsh "New-Item -ItemType Directory -Force -Path '$remoteWork','$remoteComposeDir' | Out-Null; Write-Host 'OK'" "ssh-ready" | Out-Null

    $remoteScriptLocal = Join-Path $PSScriptRoot "remote-build.ps1"
    $remoteCfgLocal = Join-Path $prepare "remote-config.json"
    $remoteCfg = [ordered]@{
        workDir         = $remoteWork
        composeDir      = $remoteComposeDir
        urbanComposeDir = $urbanComposeDir
        bundlePath      = ($remoteWork.TrimEnd('\') + "\fdsoft-lab-bundle.tar.gz")
        imageTag        = $ImageTag
        hostIp          = [string]$secrets["host"]
        resultFile      = ($remoteWork.TrimEnd('\') + "\build-result.txt")
        logFile         = ($remoteWork.TrimEnd('\') + "\build-$runId.log")
    }
    Write-Utf8 $remoteCfgLocal ($remoteCfg | ConvertTo-Json -Depth 4)

    Write-Host "[fdsoft-lab-138] Uploading bundle and scripts..."
    Invoke-LabScp @($bundlePath, $remoteScriptLocal, $remoteCfgLocal)

    Write-Host "[fdsoft-lab-138] Running remote build & compose up..."
    $runRemote = @"
& '$($remoteWork.TrimEnd('\'))\remote-build.ps1' -ConfigPath '$($remoteWork.TrimEnd('\'))\remote-config.json'
"@
    $res = Invoke-LabSsh $runRemote "ssh-build"
    $buildResult = "BUILD_DONE"
}

$probes = @()
if ($Mode -ne "publish") {
    $hostIp = [string]$secrets["host"]
    Start-Sleep -Seconds 3
    $urls = @(
        @{ Name = "sso";          Url = "http://${hostIp}:${SsoPort}/" },
        @{ Name = "baseplatform"; Url = "http://${hostIp}:${BpPort}/BasePlatform/Home/Login" },
        @{ Name = "publicapi";    Url = "http://${hostIp}:${PublicApiPort}/Api/Auth/ActivateUrban" }
    )
    foreach ($u in $urls) {
        $status = 0
        $err = ""
        try {
            $resp = Invoke-WebRequest -Uri $u.Url -Method Get -TimeoutSec 10 -UseBasicParsing -ErrorAction Stop
            $status = [int]$resp.StatusCode
        } catch {
            if ($_.Exception.Response) {
                $status = [int]$_.Exception.Response.StatusCode
            } else {
                $err = $_.Exception.Message
            }
        }
        Write-Host ("[fdsoft-lab-138] Probe {0} ({1}) -> HTTP {2} {3}" -f $u.Name, $u.Url, $status, $err)
        $probes += [ordered]@{ name = $u.Name; url = $u.Url; status = $status; error = $err }
    }
}

$summary = [ordered]@{
    graphId     = "deploy-fdsoft-lab-138"
    runId       = $runId
    mode        = $Mode
    buildResult = $buildResult
    probes      = $probes
}
Write-Utf8 (Join-Path $runDir "summary.json") ($summary | ConvertTo-Json -Depth 6)
Write-Host "[fdsoft-lab-138] Done. Summary: $runDir\summary.json"
