#Requires -Version 5.1
<#
.SYNOPSIS
  Ingest cook: deploy UrbanManagement (one image per service project: gateway, ingest x2, attachment, realtime, admin,
  recycle, worker, migrator + mssql + redis) to the Docker VM. Default deployProfile=production (host probe 5233 + worker GovSync OK);
  acceptance profile keeps GovSync-off. Gateway publicPort/externalProbePort=5233; Recycle recyclePublicPort=5234.
.DESCRIPTION
  Modes:
    deploy  mutating (requires -Apply): local dotnet publish (each service, import tool) -> bundle -> scp ->
            remote release, SMB automount, config from the IIS site (read-only share; local fallback), .env,
            image, mssql/redis, database/login, import into an empty database, migrator + roles + gateway,
            checks. -ResetDatabase drops the database first (human gate).
    verify  read-only: remote checks + external http://<host>:<port>/health/ready from this machine.
  Secrets: VM-generated passwords stay in /opt/urbanmanagement/.env; the local appsettings.secret.json
  (fallback only) travels on SSH stdin and is never written to evidence.
#>
[CmdletBinding()]
param(
    [ValidateSet("deploy", "verify")]
    [string] $Mode = "verify",
    [switch] $Apply,
    [switch] $ResetDatabase,
    [switch] $SkipPublish,
    [string] $RunDir = "",
    [switch] $SkipConfirm
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$GraphRoot = Split-Path -Parent $PSScriptRoot
$RepoRoot = (Resolve-Path (Join-Path $GraphRoot "..\..\..\..")).Path
$ConfigPath = Join-Path $GraphRoot "config.yaml"
$SecretsLocal = Join-Path $GraphRoot "secrets.local.yaml"
$SharedDir = Join-Path $RepoRoot "pipelines\_shared\ops\ssh"
$SharedResolve = Join-Path $SharedDir "Resolve-SshIdentity.ps1"
$SharedUnlock = Join-Path $SharedDir "Unlock-SshIdentity.ps1"
$SharedInvoke = Join-Path $SharedDir "Invoke-SshRemote.ps1"
$SharedScp = Join-Path $SharedDir "Copy-ScpToRemote.ps1"

function Get-YamlScalar {
    param([string] $Text, [string] $Key, [int] $Indent = 0)
    $pad = " " * $Indent
    $pattern = '(?m)^' + [regex]::Escape($pad) + [regex]::Escape($Key) + ':\s*(.+)$'
    if ($Text -match $pattern) {
        $v = $Matches[1].Trim()
        if ($v -match '^(.*?)\s+#') { $v = $Matches[1].Trim() }
        if ($v.StartsWith('"') -and $v.EndsWith('"')) { $v = $v.Substring(1, $v.Length - 2) }
        if ($v.StartsWith("'") -and $v.EndsWith("'")) { $v = $v.Substring(1, $v.Length - 2) }
        return $v
    }
    return $null
}

function Write-Utf8NoBom {
    param([string] $Path, [string] $Content)
    [System.IO.File]::WriteAllText($Path, $Content, (New-Object System.Text.UTF8Encoding($false)))
}

function Get-OrDefault {
    param([string] $Value, [string] $Default)
    if ([string]::IsNullOrWhiteSpace($Value)) { return $Default }
    return $Value
}

function Invoke-Native {
    param([string] $Exe, [string[]] $Arguments, [string] $LogPath)
    # Windows PowerShell turns redirected native stderr into terminating errors under "Stop".
    $ErrorActionPreference = "Continue"
    & $Exe @Arguments *> $LogPath
    if ($LASTEXITCODE -ne 0) { throw "$Exe exited $LASTEXITCODE (see $LogPath)" }
}

Write-Host "[deploy-urban-acceptance] starting mode=$Mode"

if ($Mode -eq "deploy" -and -not $Apply) {
    throw "Mode 'deploy' changes the VM (fstab, /opt/urbanmanagement, containers, database). Re-run with -Apply after an explicit human gate."
}
if ($ResetDatabase -and ($Mode -ne "deploy")) { throw "-ResetDatabase only applies to deploy." }

foreach ($p in @($ConfigPath, $SharedResolve, $SharedUnlock, $SharedInvoke, $SharedScp)) {
    if (-not (Test-Path -LiteralPath $p)) { throw "Missing file: $p" }
}
if (-not (Test-Path -LiteralPath $SecretsLocal)) { throw "Missing secrets.local.yaml (copy secrets.example.yaml)." }

$configText = [System.IO.File]::ReadAllText($ConfigPath, [System.Text.Encoding]::UTF8)
$secretsText = [System.IO.File]::ReadAllText($SecretsLocal, [System.Text.Encoding]::UTF8)
function C([string] $Key, [string] $Default) { return Get-OrDefault (Get-YamlScalar $configText $Key 2) $Default }

$identityName = C "identityFileName" "docker-linux-ed25519"
$stableHost = C "stableHostAddress" "191.12.234.212"
$uploadsShare = C "uploadsShare" "um-uploads"
$wwwrootShare = C "wwwrootShare" "wwwroot"
$iisSiteDir = C "iisSiteDir" "UrbanManagement"
$credPath = C "credentialsPath" "/etc/um-uploads.cred"
$legacyRoot = C "legacyStorageRoot" "C:/wwwroot/UrbanManagement/Uploads"
$publicPort = C "publicPort" "5233"
$externalProbePort = C "externalProbePort" "5233"
if ([string]::IsNullOrWhiteSpace($externalProbePort)) { $externalProbePort = $publicPort }
$deployProfile = (C "deployProfile" "production").ToLowerInvariant()
if ($deployProfile -notin @("production", "acceptance")) {
    throw "target.deployProfile must be 'production' or 'acceptance' (got '$deployProfile')."
}
$mssqlMemMb = C "mssqlMemoryLimitMb" "1280"
$memMinMb = C "memMinAvailableMb" "500"
$recyclePublicPort = C "recyclePublicPort" "5234"
$expectedServiceImages = C "expectedServiceImages" "8"
$urbanRepo = Join-Path $RepoRoot ((C "urbanRepoRel" "repos/UrbanManagement") -replace '/', '\')
if (Test-Path -LiteralPath $urbanRepo) {
    $urbanLink = Get-Item -LiteralPath $urbanRepo
    if ($urbanLink.Target) {
        $target = @($urbanLink.Target)[0]
        if (-not [System.IO.Path]::IsPathRooted($target)) {
            $target = Join-Path (Split-Path -Parent $urbanLink.FullName) $target
        }
        $urbanRepo = $target
    }
}
$sourceDb = Join-Path $RepoRoot ((C "importSourceRel" "_tmp/UrbanManagement_test.upgraded.db") -replace '/', '\')
$stageRoot = Join-Path $RepoRoot ((C "stageRootRel" "_tmp/deploy-urban") -replace '/', '\')
$remoteScript = Join-Path $GraphRoot ((C "remoteScriptRel" "scripts/remote-urban-deploy.sh") -replace '/', '\')

$hostVal = Get-YamlScalar $secretsText "host" 0
$userVal = Get-YamlScalar $secretsText "user" 0
$portVal = 0
[void][int]::TryParse((Get-OrDefault (Get-YamlScalar $secretsText "port" 0) (C "defaultPort" "2222")), [ref]$portVal)
$passVal = Get-YamlScalar $secretsText "identityPassphrase" 0
$adminSsoBaseUrl = Get-YamlScalar $secretsText "adminSsoBaseUrl" 0
$adminSsoWebProductCode = Get-OrDefault (Get-YamlScalar $secretsText "adminSsoWebProductCode" 0) "5040"
$secretsRecyclePort = Get-YamlScalar $secretsText "recyclePublicPort" 0
if (-not [string]::IsNullOrWhiteSpace($secretsRecyclePort)) { $recyclePublicPort = $secretsRecyclePort }
if ([string]::IsNullOrWhiteSpace($hostVal) -or [string]::IsNullOrWhiteSpace($userVal)) {
    throw "Missing SSH target. Set secrets.local.yaml host/user."
}
$hasSourceDb = Test-Path -LiteralPath $sourceDb
if ($Mode -eq "deploy" -and $ResetDatabase -and -not $hasSourceDb) { throw "Import source not found (required for -ResetDatabase): $sourceDb" }
if ($Mode -eq "deploy" -and [string]::IsNullOrWhiteSpace($adminSsoBaseUrl)) {
    throw "Missing secrets.local.yaml adminSsoBaseUrl (required for um-admin / um-recycle SSO)."
}

if (-not $SkipConfirm) {
    Write-Host "[deploy-urban-acceptance] target=${userVal}@${hostVal}:$portVal mode=$Mode apply=$Apply reset=$ResetDatabase"
    $ans = Read-Host "Continue? [y/N]"
    if ($ans -notmatch '^(y|yes)$') { throw "Aborted by user." }
}

if ([string]::IsNullOrWhiteSpace($RunDir)) {
    $RunDir = Join-Path $GraphRoot ("runs\" + (Get-Date -Format "yyyy-MM-ddTHHmmss"))
}
if (Test-Path -LiteralPath $RunDir) { throw "Run dir already exists (runs/ are append-only): $RunDir" }
$runId = Split-Path -Leaf $RunDir
$prepareDir = Join-Path $RunDir "prepare"
$sshDir = Join-Path $RunDir "ssh"
New-Item -ItemType Directory -Force -Path $prepareDir, $sshDir | Out-Null
Write-Host "[deploy-urban-acceptance] runDir=$RunDir"

$batchPath = $null
$identityForSsh = $identityName
$stageDir = Join-Path $stageRoot $runId
try {
    if (-not [string]::IsNullOrWhiteSpace($passVal)) {
        $unlocked = & $SharedUnlock -Passphrase $passVal -RepoRoot $RepoRoot -IdentityFileName $identityName -PassThru
        $identityForSsh = [string]$unlocked.identityFileName
        $batchPath = [string]$unlocked.identityFile
    }
    else {
        [void](& $SharedResolve -RepoRoot $RepoRoot -IdentityFileName $identityName -HardenAcl -PassThru)
    }
    $sshCommon = @{ HostName = $hostVal; User = $userVal; Port = $portVal; RepoRoot = $RepoRoot; IdentityFileName = $identityForSsh }

    $build = [ordered]@{ skipped = $true }
    $services = @("Gateway", "Ingest", "Attachment", "Realtime", "Admin", "Recycle", "Worker", "Migrator")
    if ($Mode -eq "deploy") {
        $commit = (& git -C $urbanRepo rev-parse --short HEAD).Trim()
        $branch = (& git -C $urbanRepo rev-parse --abbrev-ref HEAD).Trim()
        $dirty = [bool](& git -C $urbanRepo status --porcelain)
        $bundle = Join-Path $stageDir "bundle.tgz"
        if (-not $SkipPublish) {
            New-Item -ItemType Directory -Force -Path (Join-Path $stageDir "ctx") | Out-Null
            $ctx = Join-Path $stageDir "ctx"
            $started = Get-Date
            $adminClient = Join-Path $urbanRepo "src\UrbanManagement.Admin\client"
            if (Test-Path -LiteralPath (Join-Path $adminClient "package.json")) {
                Write-Host "[deploy-urban-acceptance] npm run build (Admin client)"
                $prevEa = $ErrorActionPreference
                $ErrorActionPreference = "Continue"
                Push-Location -LiteralPath $adminClient
                try {
                    & npm run build *> (Join-Path $prepareDir "npm-admin-client.log")
                    if ($LASTEXITCODE -ne 0) { throw "Admin client npm build failed (see prepare/npm-admin-client.log)" }
                }
                finally {
                    Pop-Location
                    $ErrorActionPreference = $prevEa
                }
            }
            $recycleClient = Join-Path $urbanRepo "src\UrbanManagement.Recycle\client"
            if (Test-Path -LiteralPath (Join-Path $recycleClient "package.json")) {
                Write-Host "[deploy-urban-acceptance] npm run build (Recycle client)"
                $prevEa = $ErrorActionPreference
                $ErrorActionPreference = "Continue"
                Push-Location -LiteralPath $recycleClient
                try {
                    & npm run build *> (Join-Path $prepareDir "npm-recycle-client.log")
                    if ($LASTEXITCODE -ne 0) { throw "Recycle client npm build failed (see prepare/npm-recycle-client.log)" }
                }
                finally {
                    Pop-Location
                    $ErrorActionPreference = $prevEa
                }
            }
            Write-Host "[deploy-urban-acceptance] dotnet publish ($($services -join ', '), import tool)"
            foreach ($svc in $services) {
                Invoke-Native "dotnet" @("publish", (Join-Path $urbanRepo "src\UrbanManagement.$svc\UrbanManagement.$svc.csproj"), "-c", "Release", "-o", (Join-Path $ctx "services\$svc"), "--nologo", "-v", "q") (Join-Path $prepareDir "publish-$($svc.ToLower()).log")
            }
            Invoke-Native "dotnet" @("publish", (Join-Path $urbanRepo "tools\UrbanManagement.DataImport\UrbanManagement.DataImport.csproj"), "-c", "Release", "-o", (Join-Path $ctx "tools\import"), "--nologo", "-v", "q") (Join-Path $prepareDir "publish-import.log")
            $dockerFiles = @("Dockerfile", "compose.yaml", ".env.example", "otel-collector.yaml", "docker-entrypoint.sh")
            $bundleNames = New-Object System.Collections.Generic.List[string]
            [void]$bundleNames.Add("services")
            [void]$bundleNames.Add("tools")
            foreach ($f in $dockerFiles) {
                $src = Join-Path $urbanRepo "deploy\docker\$f"
                if (Test-Path -LiteralPath $src) {
                    Copy-Item -LiteralPath $src -Destination (Join-Path $ctx $f)
                    [void]$bundleNames.Add($f)
                }
            }
            $tar = Join-Path $env:SystemRoot "System32\tar.exe"
            if (-not (Test-Path -LiteralPath $tar)) { $tar = "tar.exe" }
            Invoke-Native $tar (@("-czf", $bundle, "-C", $ctx) + $bundleNames.ToArray()) (Join-Path $prepareDir "tar.log")
            $build = [ordered]@{
                skipped = $false; urbanCommit = $commit; urbanBranch = $branch; urbanDirty = $dirty; services = $services
                bundleBytes = (Get-Item -LiteralPath $bundle).Length; publishSeconds = [int]((Get-Date) - $started).TotalSeconds
                secretJsonInBundle = @(Get-ChildItem -Path (Join-Path $ctx "services") -Recurse -Filter "appsettings.secret.json").Count -gt 0
                expectedServiceImages = [int]$expectedServiceImages
            }
        }
        elseif (-not (Test-Path -LiteralPath $bundle)) { throw "-SkipPublish needs an existing bundle: $bundle" }
        Write-Utf8NoBom -Path (Join-Path $prepareDir "build.json") -Content ($build | ConvertTo-Json)

        [void](& $SharedInvoke @sshCommon -RemoteCommand "mkdir -p /tmp/um-deploy/$runId" -EvidenceDir (Join-Path $RunDir "ssh-stage") -SkipDestructiveCheck)
        if ($hasSourceDb) {
            & $SharedScp @sshCommon -LocalPath @($bundle, $sourceDb) -RemoteDir "/tmp/um-deploy/$runId" -EvidenceDir (Join-Path $RunDir "scp")
            [void](& $SharedInvoke @sshCommon -RemoteCommand "mv /tmp/um-deploy/$runId/$(Split-Path -Leaf $sourceDb) /tmp/um-deploy/$runId/source.db" -EvidenceDir (Join-Path $RunDir "ssh-stage-rename") -SkipDestructiveCheck)
        }
        else {
            & $SharedScp @sshCommon -LocalPath @($bundle) -RemoteDir "/tmp/um-deploy/$runId" -EvidenceDir (Join-Path $RunDir "scp")
        }
    }

    $localSecret = Join-Path $urbanRepo "src\UrbanManagement.Hosting\appsettings.secret.json"
    $stdinText = "`n"
    if ($Mode -eq "deploy" -and (Test-Path -LiteralPath $localSecret)) {
        $stdinText = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($localSecret)) + "`n"
    }
    else {
        $stdinText = "`n"
    }
    $hostEnvLines = @(
        "UM_ADMIN_SSO_BASE_URL=$adminSsoBaseUrl"
        "UM_ADMIN_SSO_WEB_PRODUCT_CODE=$adminSsoWebProductCode"
        "UM_RECYCLE_PUBLIC_PORT=$recyclePublicPort"
    ) -join "`n"
    if ($Mode -eq "deploy") {
        $stdinText += [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($hostEnvLines)) + "`n"
    }
    else {
        $stdinText += "`n"
    }
    $body = [System.IO.File]::ReadAllText($remoteScript, [System.Text.Encoding]::UTF8) -replace "`r`n", "`n" -replace "`r", "`n"
    $remoteScriptLf = Join-Path $prepareDir "remote-urban-deploy.sh"
    Write-Utf8NoBom -Path $remoteScriptLf -Content $body
    if ($Mode -ne "deploy") {
        [void](& $SharedInvoke @sshCommon -RemoteCommand "mkdir -p /tmp/um-deploy/$runId" -EvidenceDir (Join-Path $RunDir "ssh-stage") -SkipDestructiveCheck)
    }
    & $SharedScp @sshCommon -LocalPath @($remoteScriptLf) -RemoteDir "/tmp/um-deploy/$runId" -EvidenceDir (Join-Path $RunDir "scp-script")
    $reset = $(if ($ResetDatabase) { "yes" } else { "no" })
    $remoteCommand = "bash /tmp/um-deploy/$runId/remote-urban-deploy.sh $Mode $runId $stableHost $uploadsShare $wwwrootShare $credPath $reset '$legacyRoot' $publicPort $iisSiteDir $mssqlMemMb $memMinMb $recyclePublicPort; _rc=`$?; rm -f /tmp/um-deploy/$runId/remote-urban-deploy.sh; rmdir /tmp/um-deploy/$runId 2>/dev/null || true; exit `$_rc"

    $probeError = $null
    $result = $null
    try {
        $result = & $SharedInvoke @sshCommon -RemoteCommand $remoteCommand -EvidenceDir $sshDir -ConnectTimeoutSeconds 20 -SkipDestructiveCheck -StdinText $stdinText
    }
    catch { $probeError = $_.Exception.Message }
    finally { $stdinText = $null }

    $stdout = ""
    if ($result) { $stdout = [string]$result.stdout }
    elseif (Test-Path (Join-Path $sshDir "stdout.txt")) { $stdout = [System.IO.File]::ReadAllText((Join-Path $sshDir "stdout.txt")) }
    $exitCode = 1
    if (Test-Path (Join-Path $sshDir "meta.json")) {
        $exitCode = [int]((Get-Content (Join-Path $sshDir "meta.json") -Raw | ConvertFrom-Json).exitCode)
    }

    $marks = [ordered]@{}
    foreach ($line in ($stdout -split "\r?\n")) {
        if ($line -match '^@@ ([A-Z0-9_]+)=(.*)$') { $marks[$Matches[1]] = $Matches[2].Trim() }
    }
    function M([string] $k) { if ($marks.Contains($k)) { return [string]$marks[$k] } return "" }

    function Test-ExternalReady([string] $port) {
        if ([string]::IsNullOrWhiteSpace($port)) { return "skipped" }
        $url = "http://${stableHost}:$port/health/ready"
        try {
            # A system proxy would answer for the host (e.g. 502) and hide whether the port is really reachable.
            [System.Net.WebRequest]::DefaultWebProxy = New-Object System.Net.WebProxy
            $resp = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 8
            return [string]$resp.StatusCode
        }
        catch {
            if ($_.Exception.Response) { return [string][int]$_.Exception.Response.StatusCode }
            return "unreachable"
        }
    }

    # Host and VM gateway both use 5233 after port unify; Recycle uses 5234 on the VM.
    $externalUrl = "http://${stableHost}:$externalProbePort/health/ready"
    $external = Test-ExternalReady $externalProbePort
    $marks["EXTERNAL_READY_HTTP"] = $external
    $marks["EXTERNAL_PROBE_PORT"] = $externalProbePort
    $marks["VM_PUBLIC_PORT"] = $publicPort
    $marks["DEPLOY_PROFILE"] = $deployProfile

    $rationale = @()
    $gate = $null
    $resultText = "fail"
    function N([string] $k) { $v = 0; [void][int]::TryParse((M $k), [ref]$v); return $v }
    $remoteOk = (M "DONE") -eq "yes" -and (M "READY_HTTP") -eq "200" -and (M "LIVE_HTTP") -eq "200" -and (M "GW_HEALTH_HTTP") -eq "200"
    $roleKeys = @("INGEST", "INGEST_2", "ATTACHMENT", "REALTIME", "ADMIN", "WORKER")
    $nonWorkerKeys = $roleKeys | Where-Object { $_ -ne "WORKER" }
    function RoleMarks([string] $suffix) { ($roleKeys | ForEach-Object { "$($_.ToLower())=$(M "ROLE_$($_)_$suffix")" }) -join " " }
    function LogMarks([string] $suffix) { ($roleKeys | ForEach-Object { "$($_.ToLower())=$(M "LOG_$($_)_$suffix")" }) -join " " }
    $rolesOk = @($roleKeys | Where-Object { (M "ROLE_$($_)_READY") -ne "200" }).Count -eq 0 -and
        (M "MIGRATOR_EXIT") -eq "0" -and (N "LOG_MIGRATOR_MIGRATED") -ge 1 -and (M "UM_APP_PRESENT") -eq "0"
    $hubOk = (M "ROLE_REALTIME_HUB") -eq "400" -and
        @($roleKeys | Where-Object { $_ -ne "REALTIME" -and (M "ROLE_$($_)_HUB") -eq "400" }).Count -eq 0
    $routingOk = (M "GW_TUS_OPTIONS_HTTP") -eq "204" -and -not [string]::IsNullOrWhiteSpace((M "GW_TUS_VERSION")) -and
        (M "GW_HUB_HTTP") -eq "400" -and (M "GW_NEGOTIATE_HTTP") -eq "200" -and $hubOk -and
        (M "ROLE_ATTACHMENT_TUS_OPTIONS") -eq "204" -and (M "ROLE_INGEST_TUS_OPTIONS") -ne "204" -and
        (M "ROLE_ADMIN_ROOT") -in @("200", "302") -and (M "ROLE_REALTIME_ROOT") -eq "404" -and
        (M "GW_INTERNAL_HTTP") -eq "404" -and (M "ADMIN_TO_REALTIME_INTERNAL") -eq "200" -and
        (M "GW_CLIENT_LOG_APP_HTTP") -eq "200"
    $govSyncTotal = 0; foreach ($k in $roleKeys) { $govSyncTotal += (N "LOG_$($k)_GOVSYNC_REGISTERED") }
    $govSyncNonWorker = 0; foreach ($k in $nonWorkerKeys) { $govSyncNonWorker += (N "LOG_$($k)_GOVSYNC_REGISTERED") }
    # acceptance: no GovSync anywhere (parallel-IIS dry stack).
    # production: GovSync may register on um-worker only (formal sync/polling enabled in .env).
    $govSyncOk = if ($deployProfile -eq "production") {
        $govSyncNonWorker -eq 0
    } else {
        $govSyncTotal -eq 0
    }
    $workersOk = @($nonWorkerKeys | Where-Object { (N "LOG_$($_)_SNAPSHOT_REGISTERED") -ne 0 }).Count -eq 0 -and
        (N "LOG_WORKER_SNAPSHOT_REGISTERED") -ge 1 -and $govSyncOk
    # Project split: each container runs its own service assembly and carries no other service's assembly;
    # tus only in attachment, Vue SPA index only in admin (and recycle), no Blazor DLL, the import tool only in worker.
    $serviceOf = @{ INGEST = "Ingest"; INGEST_2 = "Ingest"; ATTACHMENT = "Attachment"; REALTIME = "Realtime"; ADMIN = "Admin"; WORKER = "Worker" }
    $splitBad = @($roleKeys | Where-Object {
            $svc = $serviceOf[$_]
            (M "LOG_$($_)_SERVICE") -ne "UrbanManagement.$svc" -or
            (M "ROLE_$($_)_SERVICE_DLLS") -ne "UrbanManagement.$svc" -or
            (M "ROLE_$($_)_TUS_DLL") -ne $(if ($svc -eq "Attachment") { "yes" } else { "no" }) -or
            (M "ROLE_$($_)_SPA_INDEX") -ne $(if ($svc -eq "Admin") { "yes" } else { "no" }) -or
            (M "ROLE_$($_)_BLAZOR_DLL") -ne "no" -or
            (M "ROLE_$($_)_IMPORT_TOOL") -ne $(if ($svc -eq "Worker") { "yes" } else { "no" })
        })
    $expectedImages = 0
    [void][int]::TryParse($expectedServiceImages, [ref]$expectedImages)
    if ($expectedImages -le 0) { $expectedImages = 8 }
    $splitOk = $splitBad.Count -eq 0 -and (N "SERVICE_IMAGES") -eq $expectedImages
    $recycleOk = (M "RECYCLE_LIVE_HTTP") -eq "200" -and
        ((M "ROLE_RECYCLE_SERVICE_DLLS") -eq "UrbanManagement.Recycle" -or (M "ROLE_RECYCLE_SERVICE_DLLS") -like "*UrbanManagement.Recycle*") -and
        (M "ROLE_RECYCLE_SPA_INDEX") -eq "yes"
    $backplaneOk = (N "BACKPLANE_CHANNELS") -ge 1
    $smb = @("smb2", "smb3", "cifs")
    $containerOk = @($roleKeys | Where-Object { (M "ROLE_$($_)_UPLOADS_FS") -notin $smb }).Count -eq 0 -and
        (M "CONTAINER_TUS_WRITABLE") -eq "yes" -and (M "CONTAINER_SECRET_JSON") -eq "absent" -and (M "UPLOADS_FSTYPE") -eq "cifs"
    $importOk = $Mode -eq "verify" -or (M "IMPORT") -in @("done", "skipped-nonempty")
    $memOk = (M "MEM_OK") -eq "yes"
    $stackOk = $remoteOk -and $rolesOk -and $routingOk -and $workersOk -and $splitOk -and $recycleOk -and $backplaneOk -and $containerOk -and $importOk
    if (-not $marks.Count) {
        $resultText = "blocked"
        $rationale += "SSH execution failed (exitCode=$exitCode): $probeError"
    }
    elseif ($stackOk) {
        if (-not $memOk) {
            $resultText = "blocked"; $gate = "vm-memory-below-threshold"
            $rationale += "Stack is healthy but VM available memory $(M 'MEM_AVAILABLE_MB') MB < $(M 'MEM_MIN_MB') MB (D14): VM expansion is a human decision."
        }
        elseif ($external -eq "200") { $resultText = "pass" }
        else {
            $resultText = "blocked"; $gate = "host-portproxy-required"
            $rationale += "Stack is healthy inside the VM, but $externalUrl from this machine is ${external}: host portproxy / firewall for $externalProbePort (→ VM $publicPort) is a human step."
        }
    }
    else {
        if (M "FAILED_AT") { $rationale += "Remote step failed at $(M 'FAILED_AT')." }
        if (-not $remoteOk) { $rationale += "Gateway health: ready=$(M 'READY_HTTP') live=$(M 'LIVE_HTTP') gateway=$(M 'GW_HEALTH_HTTP') done=$(M 'DONE')." }
        if (-not $rolesOk) { $rationale += "Roles ready: $(RoleMarks 'READY'); migrator exit=$(M 'MIGRATOR_EXIT') migrated=$(M 'LOG_MIGRATOR_MIGRATED') um-app present=$(M 'UM_APP_PRESENT')." }
        if (-not $routingOk) { $rationale += "Routing: tus OPTIONS=$(M 'GW_TUS_OPTIONS_HTTP') Tus-Version=$(M 'GW_TUS_VERSION') hub=$(M 'GW_HUB_HTTP') negotiate=$(M 'GW_NEGOTIATE_HTTP'); role hub $(RoleMarks 'HUB'); tus attachment/ingest=$(M 'ROLE_ATTACHMENT_TUS_OPTIONS')/$(M 'ROLE_INGEST_TUS_OPTIONS'); root admin/realtime=$(M 'ROLE_ADMIN_ROOT')/$(M 'ROLE_REALTIME_ROOT'); gateway /internal=$(M 'GW_INTERNAL_HTTP'); admin->realtime internal=$(M 'ADMIN_TO_REALTIME_INTERNAL'); gateway /api/app/client-log=$(M 'GW_CLIENT_LOG_APP_HTTP')." }
        if (-not $workersOk) {
            $rationale += "Workers: snapshot registered $(LogMarks 'SNAPSHOT_REGISTERED'); govsync total=$govSyncTotal nonWorker=$govSyncNonWorker profile=$deployProfile."
        }
        if (-not $splitOk) { $rationale += "Project split: images=$(M 'SERVICE_IMAGES') expected=$expectedImages; mismatched $($splitBad -join ','); service $(LogMarks 'SERVICE'); dlls $(RoleMarks 'SERVICE_DLLS'); tus $(RoleMarks 'TUS_DLL'); spa $(RoleMarks 'SPA_INDEX'); blazor $(RoleMarks 'BLAZOR_DLL'); import $(RoleMarks 'IMPORT_TOOL')." }
        if (-not $recycleOk) { $rationale += "Recycle: live=$(M 'RECYCLE_LIVE_HTTP') ready=$(M 'RECYCLE_READY_HTTP') state=$(M 'ROLE_RECYCLE_STATE') dlls=$(M 'ROLE_RECYCLE_SERVICE_DLLS') spa=$(M 'ROLE_RECYCLE_SPA_INDEX') port=$(M 'RECYCLE_PUBLIC_PORT')." }
        if (-not $backplaneOk) { $rationale += "SignalR backplane: Redis channels UM:signalr*=$(M 'BACKPLANE_CHANNELS')." }
        if (-not $containerOk) { $rationale += "Container checks: uploads fs $(RoleMarks 'UPLOADS_FS'); host fs=$(M 'UPLOADS_FSTYPE') tus writable=$(M 'CONTAINER_TUS_WRITABLE') secret json=$(M 'CONTAINER_SECRET_JSON')." }
        if (-not $importOk) { $rationale += "Import: $(M 'IMPORT') exit=$(M 'IMPORT_EXIT') result=$(M 'IMPORT_RESULT')." }
    }
    $rationale += "Profile=$deployProfile; host probe $externalProbePort=$external; VM publish port=$publicPort."
    $rationale += "Config source=$(M 'CONFIG_SOURCE') (IIS files: $(M 'IIS_FILES'); mount error: $(M 'IIS_MOUNT_ERROR')); Windows-path keys: $(M 'PROD_WINDOWS_PATH_KEYS'). After cutover, CONFIG_SOURCE=local with IIS mount denied is expected when wwwroot share is unavailable."
    $rationale += "Import=$(M 'IMPORT') rows=$(M 'IMPORT_SOURCE_ROWS') tables=$(M 'IMPORT_TABLES') blocking=$(M 'IMPORT_BLOCKING') checks failed=$(M 'IMPORT_CHECKS_FAILED')/$(M 'IMPORT_CHECKS') missing attachments=$(M 'IMPORT_MISSING_ATTACHMENTS'); DB rows now=$(M 'DB_USER_ROWS')."
    $rationale += "Logs: $(M 'LOG_ERRORS') error lines across roles. Memory available=$(M 'MEM_AVAILABLE_MB') MB (min $(M 'MEM_MIN_MB')); MSSQL cap=$(M 'MSSQL_MEMORY_LIMIT_MB') MB; $(M 'DOCKER_MEM')."

    $parse = [ordered]@{ stage = $Mode; analyzedBy = "agent"; result = $resultText; gate = $gate; markers = $marks; rationale = $rationale }
    Write-Utf8NoBom -Path (Join-Path $prepareDir "deploy-$Mode-parse.json") -Content ($parse | ConvertTo-Json -Depth 6)

    $p0 = [bool](Get-Command ssh -ErrorAction SilentlyContinue)
    $p1 = $exitCode -eq 0
    $p2 = $p1 -and $stackOk -and $memOk
    $summary = [ordered]@{
        graphId = "deploy-urban-acceptance"; graphPath = "pipelines/graphs/ops/deploy-urban-acceptance"
        runId = $runId; result = $resultText; mode = $Mode; resetDatabase = [bool]$ResetDatabase
        host = $hostVal; user = $userVal; port = $portVal; exitCode = $exitCode
        levels = [ordered]@{ P0 = $p0; P1 = $p1; P2 = $p2; P3 = "user-only" }
        gate = $gate; deployProfile = $deployProfile
        externalReady = $external; externalProbePort = $externalProbePort; vmPublicPort = $publicPort
        recyclePublicPort = $recyclePublicPort
        recycleLive = (M "RECYCLE_LIVE_HTTP"); recycleReady = (M "RECYCLE_READY_HTTP")
        build = $build; error = $probeError
    }
    Write-Utf8NoBom -Path (Join-Path $RunDir "summary.json") -Content ($summary | ConvertTo-Json -Depth 6)

    $markMd = ($marks.Keys | ForEach-Object { "| $_ | $($marks[$_]) |" }) -join "`n"
    $ratMd = ($rationale | ForEach-Object { "- $_" }) -join "`n"
    Write-Utf8NoBom -Path (Join-Path $RunDir "report.md") -Content @"
# deploy-urban-acceptance report ($Mode) — Agent analysis

- run: ``$runId`` · mode: ``$Mode`` · result: ``$resultText``$(if ($gate) { " · gate: ``$gate``" })
- target: ``${userVal}@${hostVal}:$portVal`` · external: ``$externalUrl`` → ``$external``
- P0/P1/P2: $p0 / $p1 / $p2

## Rationale (Agent)

$ratMd

## Markers

| key | value |
|-----|-------|
$markMd

证据：``ssh/`` ``scp/`` ``prepare/``。Pipeline 结果不是产品 APPROVED；P3 由用户确认。
"@
    Write-Utf8NoBom -Path (Join-Path $RunDir "acceptance.md") -Content @"
# Acceptance — deploy-urban-acceptance (run $runId, mode $Mode)

| 项 | 值 |
|----|----|
| P0 | $(if ($p0) { "pass" } else { "fail" }) |
| P1 | $(if ($p1) { "pass" } else { "fail" }) |
| P2 | $(if ($p2) { "pass" } else { "fail" }) |
| 外部 ``$publicPort`` | $external |
| P3（用户采纳） | pending |
"@

    Write-Host "[deploy-urban-acceptance] result=$resultText$(if ($gate) { " gate=$gate" }) external=$external"
    if ($resultText -eq "pass") { exit 0 } else { exit 1 }
}
finally {
    if ($batchPath -and (Test-Path -LiteralPath $batchPath)) {
        & icacls.exe $batchPath /grant:r "${env:USERNAME}:(F)" | Out-Null
        Remove-Item -LiteralPath $batchPath -Force -ErrorAction SilentlyContinue
        Write-Host "[deploy-urban-acceptance] removed temp batch identity"
    }
}
