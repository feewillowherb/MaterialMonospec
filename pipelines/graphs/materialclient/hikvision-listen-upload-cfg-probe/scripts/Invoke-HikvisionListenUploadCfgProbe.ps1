# experimental
#Requires -Version 5.1
[CmdletBinding()]
param(
    [switch] $Apply,
    [switch] $SkipConfirm,
    [string] $ListenHost = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$graphRoot = Split-Path -Parent $PSScriptRoot
$repoRoot = (Resolve-Path (Join-Path $graphRoot "..\..\..\..")).Path
$secretsPath = Join-Path $graphRoot "secrets.local.yaml"
if (-not (Test-Path -LiteralPath $secretsPath)) {
    throw "Missing secrets.local.yaml. Copy secrets.example.yaml and fill device credentials."
}

function Get-YamlScalar([string] $text, [string] $key) {
    $m = [regex]::Match($text, "(?m)^\s*$([regex]::Escape($key))\s*:\s*(.+)\s*$")
    if (-not $m.Success) { return "" }
    $v = $m.Groups[1].Value.Trim()
    if ($v.StartsWith('"') -and $v.EndsWith('"')) { $v = $v.Substring(1, $v.Length - 2) }
    if ($v.StartsWith("'") -and $v.EndsWith("'")) { $v = $v.Substring(1, $v.Length - 2) }
    return $v
}

$secretsText = Get-Content -LiteralPath $secretsPath -Raw -Encoding UTF8
$deviceHost = Get-YamlScalar $secretsText "deviceHost"
$devicePort = Get-YamlScalar $secretsText "devicePort"
$user = Get-YamlScalar $secretsText "user"
$password = Get-YamlScalar $secretsText "password"
$listenHostSecret = Get-YamlScalar $secretsText "listenHost"
$listenPort = Get-YamlScalar $secretsText "listenPort"
$itsHostIndex = Get-YamlScalar $secretsText "itsHostIndex"
$itsChannel = Get-YamlScalar $secretsText "itsChannel"

if ([string]::IsNullOrWhiteSpace($deviceHost) -or [string]::IsNullOrWhiteSpace($user) -or [string]::IsNullOrWhiteSpace($password)) {
    throw "secrets.local.yaml requires deviceHost, user, password"
}
if ([string]::IsNullOrWhiteSpace($devicePort)) { $devicePort = "8000" }
if ([string]::IsNullOrWhiteSpace($listenPort)) { $listenPort = "9960" }
if ([string]::IsNullOrWhiteSpace($itsHostIndex)) { $itsHostIndex = "1" }
if ([string]::IsNullOrWhiteSpace($itsChannel)) { $itsChannel = "1" }

$listenHostFinal = if (-not [string]::IsNullOrWhiteSpace($ListenHost)) { $ListenHost } else { $listenHostSecret }

$sdkDir = Join-Path $repoRoot "repos\MaterialClient\src\MaterialClient.Common\HCNetSDK"
if (-not (Test-Path -LiteralPath (Join-Path $sdkDir "HCNetSDK.dll"))) {
    throw "HCNetSDK.dll not found at $sdkDir"
}
$env:PATH = "$sdkDir;$sdkDir\HCNetSDKCom;$env:PATH"

$runId = Get-Date -Format "yyyy-MM-ddTHHmmss"
$runDir = Join-Path $graphRoot "runs\$runId"
if (Test-Path -LiteralPath $runDir) { throw "Run dir already exists: $runDir" }
New-Item -ItemType Directory -Force -Path $runDir | Out-Null

$git = ""
try { $git = (git -C $repoRoot rev-parse --short HEAD).Trim() } catch { $git = "" }

Write-Host "[hikvision-listen-upload-cfg-probe] device=${deviceHost}:${devicePort} apply=$Apply run=$runId"
if (-not $SkipConfirm) {
    if ($Apply) {
        Write-Host "WARNING: -Apply will WRITE alarm-host / ITS upload host on the device."
        $ans = Read-Host "Type YES to continue"
        if ($ans -ne "YES") { throw "Aborted by user." }
    }
    else {
        $ans = Read-Host "Continue read-only Get? [y/N]"
        if ($ans -notmatch '^(y|yes)$') { throw "Aborted by user." }
    }
}

$proj = Join-Path $graphRoot "src\HikvisionListenUploadCfgProbe.csproj"
$argList = @(
    "run", "--project", $proj, "--configuration", "Release", "--",
    "--run", $runDir,
    "--device-host", $deviceHost,
    "--device-port", $devicePort,
    "--user", $user,
    "--password", $password,
    "--listen-port", $listenPort,
    "--its-host-index", $itsHostIndex,
    "--its-channel", $itsChannel,
    "--git", $git
)
if (-not [string]::IsNullOrWhiteSpace($listenHostFinal)) {
    $argList += @("--listen-host", $listenHostFinal)
}
if ($Apply) { $argList += "--apply" }

& dotnet @argList
$code = $LASTEXITCODE
Write-Host "pipelines/graphs/materialclient/hikvision-listen-upload-cfg-probe/runs/$runId"
if ($code -ne 0) {
    throw "probe failed exit=$code run=pipelines/graphs/materialclient/hikvision-listen-upload-cfg-probe/runs/$runId"
}
