#Requires -Version 5.1
# Experimental, Admin-only release through the formal 191 deployment Graph.
[CmdletBinding()]
param([switch] $Apply)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (-not $Apply) { throw 'Use -Apply for the authorized Admin-only rollout.' }

$graph = Split-Path -Parent $PSScriptRoot
$repo = (Resolve-Path (Join-Path $graph '..\..\..\..')).Path
$urban = Join-Path $repo 'repos\UrbanManagement'
$helpers = Join-Path $repo 'pipelines\_shared\ops\ssh'
$secrets = Get-Content -LiteralPath (Join-Path $graph 'secrets.local.yaml') -Raw
function Secret([string] $key) {
    $match = [regex]::Match($secrets, '(?m)^' + [regex]::Escape($key) + ':\s*([^\r\n]+)')
    return $match.Groups[1].Value.Trim().Trim('"').Trim("'")
}
function Run-Native([string] $program, [string[]] $arguments, [string] $log) {
    $oldPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        & $program @arguments *> $log
        if ($LASTEXITCODE -ne 0) { throw "$program failed. See $log." }
    }
    finally { $ErrorActionPreference = $oldPreference }
}

$target = Secret 'host'
$user = Secret 'user'
$port = Secret 'port'
if ($target -ne '191.12.234.212' -or -not $user -or $port -notmatch '^\d+$') {
    throw 'The production SSH configuration must point to 191.'
}
$branch = & git -C $urban branch --show-current
$commit = & git -C $urban rev-parse --short HEAD
$remoteCommit = & git -C $urban rev-parse --short origin/main
if ($branch -ne 'main' -or $commit -ne $remoteCommit -or (& git -C $urban status --porcelain)) {
    throw 'UrbanManagement must be clean on the pushed main revision.'
}

$run = Get-Date -Format 'yyyy-MM-ddTHHmmss'
$runDir = Join-Path $graph "runs\$run"
if (Test-Path -LiteralPath $runDir) { throw 'Run already exists.' }
$stage = Join-Path $repo "_tmp\deploy-urban-admin\$run"
$context = Join-Path $stage 'ctx'
$publish = Join-Path $context 'services\Admin'
New-Item -ItemType Directory -Path $runDir, $publish | Out-Null
Write-Host "[deploy-urban-admin] run=$run commit=$commit"
$summary = [ordered]@{
    graphId = 'deploy-urban-acceptance'; graphPath = 'pipelines/graphs/ops/deploy-urban-acceptance'
    runId = $run; mode = 'admin-only'; urbanCommit = $commit; result = 'fail'
    levels = [ordered]@{ P0 = $false; P1 = $false; P2 = $false; P3 = 'user-only' }
    otherContainersUnchanged = $false; externalReady = $null; recycleLive = $null
}
$batch = $null
try {
    $admin = Join-Path $urban 'src\UrbanManagement.Admin'
    Push-Location (Join-Path $admin 'client')
    try { Run-Native npm @('run', 'build') (Join-Path $runDir 'npm-build.log') }
    finally { Pop-Location }
    Run-Native dotnet @('publish', (Join-Path $admin 'UrbanManagement.Admin.csproj'), '-c', 'Release',
        '-o', $publish, '--nologo', '-v', 'q') (Join-Path $runDir 'dotnet-publish.log')

    $index = Get-Content -LiteralPath (Join-Path $publish 'wwwroot\index.html') -Raw
    $asset = [regex]::Match($index, 'src="/assets/(index-[A-Za-z0-9_-]+\.js)"').Groups[1].Value
    if (-not $asset) { throw 'Admin JavaScript entry was not found.' }
    $hash = (Get-FileHash -LiteralPath (Join-Path $publish "wwwroot\assets\$asset")).Hash.ToLowerInvariant()
    $summary.assetSha256 = $hash
    if (Test-Path -LiteralPath (Join-Path $publish 'appsettings.secret.json')) {
        throw 'Admin publish output contains a local secret file.'
    }
    foreach ($file in @('Dockerfile', 'docker-entrypoint.sh')) {
        Copy-Item -LiteralPath (Join-Path $urban "deploy\docker\$file") -Destination $context
    }
    $bundle = Join-Path $stage 'bundle.tgz'
    Run-Native tar.exe @('-czf', $bundle, '-C', $context, 'Dockerfile', 'docker-entrypoint.sh', 'services') (Join-Path $runDir 'tar.log')

    $remoteScript = Join-Path $runDir 'remote-urban-admin-deploy.sh'
    $shellScript = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'remote-urban-admin-deploy.sh')).Replace("`r`n", "`n")
    [IO.File]::WriteAllText($remoteScript, $shellScript, [Text.UTF8Encoding]::new($false))

    $identity = 'docker-linux-ed25519'
    $passphrase = Secret 'identityPassphrase'
    if ($passphrase) {
        $unlocked = & (Join-Path $helpers 'Unlock-SshIdentity.ps1') -Passphrase $passphrase -RepoRoot $repo -IdentityFileName $identity -BatchSuffix ".admin-$run.batch" -PassThru
        $identity = $unlocked.identityFileName
        $batch = $unlocked.identityFile
    }
    $ssh = @{ HostName = $target; User = $user; Port = [int]$port; RepoRoot = $repo; IdentityFileName = $identity }
    $remoteDir = "/tmp/um-admin-deploy/$run"
    $invoke = Join-Path $helpers 'Invoke-SshRemote.ps1'
    & $invoke @ssh -RemoteCommand "mkdir -p $remoteDir" -EvidenceDir (Join-Path $runDir 'stage') | Out-Null
    $summary.levels.P0 = $true
    & (Join-Path $helpers 'Copy-ScpToRemote.ps1') @ssh -LocalPath @($bundle, $remoteScript) -RemoteDir $remoteDir -EvidenceDir (Join-Path $runDir 'scp') | Out-Null
    $result = & $invoke @ssh -RemoteCommand "bash $remoteDir/remote-urban-admin-deploy.sh $run $asset $hash" -EvidenceDir (Join-Path $runDir 'ssh')
    $summary.levels.P1 = $true
    $summary.otherContainersUnchanged = $result.stdout -match '(?m)^@@ OTHER_CONTAINERS_UNCHANGED=yes\s*$'
    $summary.externalReady = (& curl.exe --noproxy '*' --retry 3 --retry-delay 2 --retry-all-errors -fsS -o NUL -w '%{http_code}' --max-time 10 "http://${target}:5233/health/ready")
    $summary.recycleLive = (& curl.exe --noproxy '*' --retry 3 --retry-delay 2 --retry-all-errors -fsS -o NUL -w '%{http_code}' --max-time 10 "http://${target}:5234/health/live")
    $summary.levels.P2 = $summary.otherContainersUnchanged -and
        $result.stdout.Contains("@@ ADMIN_ASSET_SHA256=$hash") -and
        $summary.externalReady -eq '200' -and $summary.recycleLive -eq '200'
    if (-not $summary.levels.P2) { throw 'Admin-only rollout failed the external checks.' }
    $summary.result = 'pass'
}
catch {
    $summary.error = $_.Exception.Message
    throw
}
finally {
    $summary | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $runDir 'summary.json') -Encoding utf8
    if ($batch -and (Test-Path -LiteralPath $batch)) {
        & icacls.exe $batch /grant:r "${env:USERNAME}:(F)" | Out-Null
        Remove-Item -LiteralPath $batch -Force
    }
    Write-Host "[deploy-urban-admin] run=$run result=$($summary.result)"
}
