# experimental
# Dry-run by default. -Apply resets and reseeds the lab 138 Recycle database for the bound 5020 project.
[CmdletBinding()]
param(
    [switch] $Apply
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$GraphRoot = Split-Path -Parent $PSScriptRoot
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..\..')).Path
$PipelinesRoot = Join-Path $RepoRoot 'pipelines'
$ConfigPath = Join-Path $GraphRoot 'config.yaml'
$RunId = Get-Date -Format 'yyyy-MM-ddTHHmmss'
$RunDir = Join-Path $GraphRoot (Join-Path 'runs' $RunId)
$PrepareDir = Join-Path $RunDir 'prepare'
New-Item -ItemType Directory -Force -Path $PrepareDir | Out-Null

function Read-YamlScalar([string] $Text, [string] $Key) {
    $pattern = '(?m)^\s*' + [regex]::Escape($Key) + ':\s*"?([^"#\r\n]+?)"?\s*(?:#.*)?$'
    $match = [regex]::Match($Text, $pattern)
    if (-not $match.Success) { return $null }
    return $match.Groups[1].Value.Trim().Trim('"').Trim("'")
}

$configText = [System.IO.File]::ReadAllText($ConfigPath, [System.Text.UTF8Encoding]::new($false))
$sourceProId = Read-YamlScalar $configText 'sourceProId'
$secretsRef = Read-YamlScalar $configText 'secretsRef'
$container = Read-YamlScalar $configText 'sqlContainer'
$database = Read-YamlScalar $configText 'database'
$secretsPath = Join-Path $GraphRoot $secretsRef
if (-not (Test-Path -LiteralPath $secretsPath)) { throw "missing secrets file: $secretsRef" }
$secretText = [System.IO.File]::ReadAllText($secretsPath, [System.Text.UTF8Encoding]::new($false))
$hostName = Read-YamlScalar $secretText 'host'
$userName = Read-YamlScalar $secretText 'user'
$password = Read-YamlScalar $secretText 'password'
$remoteWork = Read-YamlScalar $secretText 'remoteWork'
$composeDir = Read-YamlScalar $secretText 'remoteComposeDir'
$portText = Read-YamlScalar $secretText 'port'
$port = if ([string]::IsNullOrWhiteSpace($portText)) { 22 } else { [int]$portText }

$toolPath = Join-Path $GraphRoot 'scripts\plan-reset-seed.ts'
Push-Location $PipelinesRoot
try {
    if (-not (Test-Path -LiteralPath (Join-Path $PipelinesRoot 'node_modules\tsx'))) {
        & pnpm install
        if ($LASTEXITCODE -ne 0) { throw 'pnpm install failed' }
    }
    & pnpm exec tsx $toolPath --proId $sourceProId --outDir $PrepareDir
    if ($LASTEXITCODE -ne 0) { throw 'plan failed' }
}
finally {
    Pop-Location
}

$plan = Get-Content -LiteralPath (Join-Path $PrepareDir 'plan.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$stage = Join-Path $RunDir 'upload'
New-Item -ItemType Directory -Force -Path $stage | Out-Null
$bundle = 'recycle-reset-' + $RunId
Copy-Item -LiteralPath (Join-Path $PrepareDir 'seed.preview.sql') -Destination (Join-Path $stage ($bundle + '.preview.sql'))
Copy-Item -LiteralPath (Join-Path $PrepareDir 'seed.apply.sql') -Destination (Join-Path $stage ($bundle + '.apply.sql'))
Copy-Item -LiteralPath (Join-Path $GraphRoot 'scripts\remote-reset-seed.ps1') -Destination (Join-Path $stage ($bundle + '.ps1'))
$utf8 = [System.Text.UTF8Encoding]::new($false)
[System.IO.File]::WriteAllText((Join-Path $stage ($bundle + '.proid.txt')), $sourceProId, $utf8)
[System.IO.File]::WriteAllText((Join-Path $stage ($bundle + '.mode.txt')), $(if ($Apply) { 'apply' } else { 'preview' }), $utf8)
[System.IO.File]::WriteAllText((Join-Path $stage ($bundle + '.container.txt')), $container, $utf8)
[System.IO.File]::WriteAllText((Join-Path $stage ($bundle + '.database.txt')), $database, $utf8)
[System.IO.File]::WriteAllText((Join-Path $stage ($bundle + '.compose-dir.txt')), $composeDir, $utf8)

$ssh = Join-Path $RepoRoot 'pipelines\_shared\ops\ssh\Invoke-SshRemote.ps1'
$scp = Join-Path $RepoRoot 'pipelines\_shared\ops\ssh\Copy-ScpToRemote.ps1'
$sshCommon = @{
    HostName = $hostName
    User = $userName
    Password = $password
    Port = $port
    RepoRoot = $RepoRoot
    EvidenceDir = (Join-Path $RunDir 'ssh')
}
$files = Get-ChildItem -LiteralPath $stage -File | ForEach-Object { $_.FullName }
& $scp @sshCommon -LocalPath $files -RemoteDir $remoteWork | Out-Null
$remote = & $ssh @sshCommon -RemoteCommand ("powershell -NoProfile -File " + $remoteWork.TrimEnd('\') + '\' + $bundle + '.ps1')
$counts = @{}
foreach ($line in ($remote.stdout -split "`n")) {
    if ($line -match '^(gov5020|companies|materials|vehicles|contracts|histories|transports|applied)=(\d+)\s*$') {
        $counts[$Matches[1]] = [int]$Matches[2]
    }
}

$summary = [ordered]@{
    graphId = 'recycle-web-lab-reset-seed'
    runId = $RunId
    mode = $(if ($Apply) { 'apply' } else { 'preview' })
    result = 'pass'
    sourceProId = $sourceProId
    planned = $plan.planned
    counts = $counts
}
[System.IO.File]::WriteAllText((Join-Path $RunDir 'summary.json'), ($summary | ConvertTo-Json -Depth 6) + "`n", $utf8)
$countText = ($counts.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ' '
Write-Output "[recycle-web-lab-reset-seed] run=$RunId mode=$($summary.mode) $countText"
