param(
    [Parameter(Mandatory = $true)]
    [string] $ConfigPath
)

$ErrorActionPreference = "Stop"

$cfg = Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json
$workDir = $cfg.workDir
$composeDir = $cfg.composeDir
$urbanComposeDir = $cfg.urbanComposeDir
$bundlePath = $cfg.bundlePath
$imageTag = $cfg.imageTag
$hostIp = $cfg.hostIp
$resultFile = $cfg.resultFile
$logFile = $cfg.logFile

function Log([string] $msg) {
    $line = "[{0}] {1}" -f (Get-Date -Format "HH:mm:ss"), $msg
    Write-Output $line
    Add-Content -LiteralPath $logFile -Value $line -Encoding UTF8
}

function Write-Utf8NoBom([string] $path, [string] $content) {
    [System.IO.File]::WriteAllText($path, $content, [System.Text.UTF8Encoding]::new($false))
}

function Read-DotEnv([string] $path) {
    $m = @{}
    if (-not (Test-Path -LiteralPath $path)) { return $m }
    foreach ($line in Get-Content -LiteralPath $path) {
        if ($line -match '^\s*#' -or [string]::IsNullOrWhiteSpace($line)) { continue }
        if ($line -match '^([A-Za-z0-9_]+)=(.*)$') {
            $v = $Matches[2].Trim()
            if ($v.Length -ge 2 -and (($v.StartsWith('"') -and $v.EndsWith('"')) -or ($v.StartsWith("'") -and $v.EndsWith("'")))) {
                $v = $v.Substring(1, $v.Length - 2)
            }
            $m[$Matches[1]] = $v
        }
    }
    return $m
}

try {
    New-Item -ItemType Directory -Force -Path $workDir, $composeDir, (Join-Path $composeDir "config") | Out-Null
    $extractDir = Join-Path $workDir "extract"
    if (Test-Path -LiteralPath $extractDir) { Remove-Item -Recurse -Force -LiteralPath $extractDir }
    New-Item -ItemType Directory -Force -Path $extractDir | Out-Null

    Log "Extracting bundle $bundlePath ..."
    & tar.exe -xf $bundlePath -C $extractDir
    if ($LASTEXITCODE -ne 0) { throw "tar extract failed: $LASTEXITCODE" }

    Copy-Item -Force -LiteralPath (Join-Path $extractDir "compose.yaml") -Destination (Join-Path $composeDir "compose.yaml")

    # Read DB password & PublicApi ApiKey locally on 138 from urbanmanagement stack (never logged)
    $umEnv = Read-DotEnv (Join-Path $urbanComposeDir ".env")
    $dbPassword = $umEnv["UM_DB_PASSWORD"]
    if ([string]::IsNullOrWhiteSpace($dbPassword)) {
        throw "UM_DB_PASSWORD not found in $urbanComposeDir\.env"
    }

    $publicApiKey = ""
    $umProdPath = Join-Path $urbanComposeDir "appsettings.Production.json"
    if (Test-Path -LiteralPath $umProdPath) {
        $umProd = Get-Content -LiteralPath $umProdPath -Raw | ConvertFrom-Json
        if ($null -ne $umProd.PublicApiServiceAuth -and -not [string]::IsNullOrWhiteSpace([string]$umProd.PublicApiServiceAuth.ApiKey)) {
            $publicApiKey = [string]$umProd.PublicApiServiceAuth.ApiKey
        }
    }

    $rabbitUser = "fdsoft"
    $rabbitPass = "fdsoft123456"
    $envPath = Join-Path $composeDir ".env"
    if (-not (Test-Path -LiteralPath $envPath)) {
        $envText = @(
            "FDSOFT_TAG=$imageTag"
            "FDSOFT_SSO_PORT=8500"
            "FDSOFT_BP_PORT=8501"
            "FDSOFT_PUBLICAPI_PORT=8551"
            "FDSOFT_RABBITMQ_USER=$rabbitUser"
            "FDSOFT_RABBITMQ_PASS=$rabbitPass"
        ) -join "`n"
        Write-Utf8NoBom $envPath ($envText + "`n")
        Log "Initialized $envPath"
    } else {
        $fdEnv = Read-DotEnv $envPath
        if ($fdEnv.ContainsKey("FDSOFT_RABBITMQ_USER") -and $fdEnv["FDSOFT_RABBITMQ_USER"]) { $rabbitUser = $fdEnv["FDSOFT_RABBITMQ_USER"] }
        if ($fdEnv.ContainsKey("FDSOFT_RABBITMQ_PASS") -and $fdEnv["FDSOFT_RABBITMQ_PASS"]) { $rabbitPass = $fdEnv["FDSOFT_RABBITMQ_PASS"] }
    }

    $connBase = "Data Source=mssql,1433;User ID=um_app;Password=$dbPassword;Initial Catalog=FD_Base;Persist Security Info=True;TrustServerCertificate=True;"
    $connLogs = "Data Source=mssql,1433;User ID=um_app;Password=$dbPassword;Initial Catalog=Fd_Logs;Persist Security Info=True;TrustServerCertificate=True;"
    $redisDefault = "redis:6379,defaultDatabase=0,poolsize=50,ssl=false,writeBuffer=10240,prefix="
    $redisCache   = "redis:6379,defaultDatabase=0,poolsize=50,ssl=false,writeBuffer=10240,prefix=cache:"
    $redisSession = "redis:6379,defaultDatabase=0,poolsize=50,ssl=false,writeBuffer=10240,prefix=session:"
    $rabbitNode   = "amqp://${rabbitUser}:${rabbitPass}@fdsoft-rabbitmq:5672/{0}"
    $corsUrls     = "http://${hostIp}:8500,http://${hostIp}:8501,http://${hostIp}:8551,http://${hostIp}:5333,http://${hostIp}:5334,http://localhost:8500,http://localhost:8501"

    $ssoCfg = [ordered]@{
        urls = "http://+:8080"
        corsUrls = $corsUrls
        InitDb = $false
        ConnectionStrings = [ordered]@{
            Default = $connBase
            conn_db_type = "1"
        }
        RedisServer = [ordered]@{
            Default = $redisDefault
            Cache = $redisCache
            Session = $redisSession
        }
    }

    $bpCfg = [ordered]@{
        urls = "http://+:8080"
        corsUrls = $corsUrls
        FdSoftSSOUrl = "http://${hostIp}:8500"
        InitDb = $false
        ConnectionStrings = [ordered]@{
            Default = $connBase
            FdLogs = $connLogs
            conn_db_type = "1"
        }
        RedisServer = [ordered]@{
            Default = $redisDefault
            Cache = $redisCache
            Session = $redisSession
        }
        RabbitMQ = [ordered]@{
            Node1 = $rabbitNode
            Node2 = $rabbitNode
        }
    }

    $paCfg = [ordered]@{
        urls = "http://+:8080"
        ConnectionStrings = [ordered]@{
            Default = $connBase
            conn_db_type = "1"
        }
        RedisServer = [ordered]@{
            Default = $redisDefault
            Cache = $redisCache
            Session = $redisSession
        }
        RabbitMQ = [ordered]@{
            Node1 = $rabbitNode
            Node2 = $rabbitNode
        }
        ProjectCatalogSync = [ordered]@{
            Enabled = (-not [string]::IsNullOrWhiteSpace($publicApiKey))
            ApiKey = $publicApiKey
        }
        PublicApiServiceAuth = [ordered]@{
            Enabled = (-not [string]::IsNullOrWhiteSpace($publicApiKey))
            ApiKey = $publicApiKey
        }
    }

    Write-Utf8NoBom (Join-Path $composeDir "config\sso.appsettings.Production.json") ($ssoCfg | ConvertTo-Json -Depth 6)
    Write-Utf8NoBom (Join-Path $composeDir "config\baseplatform.appsettings.Production.json") ($bpCfg | ConvertTo-Json -Depth 6)
    Write-Utf8NoBom (Join-Path $composeDir "config\publicapi.appsettings.Production.json") ($paCfg | ConvertTo-Json -Depth 6)
    Log "Wrote config/*.appsettings.Production.json (PublicApiKeySet=$(-not [string]::IsNullOrWhiteSpace($publicApiKey)))"

    # Avoid docker-credential-desktop failure in non-interactive SSH sessions
    $noCredsDir = Join-Path $workDir ".docker-nocreds"
    New-Item -ItemType Directory -Force -Path $noCredsDir | Out-Null
    Write-Utf8NoBom (Join-Path $noCredsDir "config.json") '{"credsStore":"","auths":{}}'
    $env:DOCKER_CONFIG = $noCredsDir

    # Build 3 slim images
    $specs = @(
        @{ Name = "fdsoft-sso";          Dir = "sso";          Dll = "FdSoft.SSO.WebApi.dll" },
        @{ Name = "fdsoft-baseplatform"; Dir = "baseplatform"; Dll = "FdSoft.BasePlatform.dll" },
        @{ Name = "fdsoft-publicapi";    Dir = "publicapi";    Dll = "FdSoft.BasePlatform.PublicApi.dll" }
    )

    foreach ($sp in $specs) {
        $ignore = @(
            "*"
            "!Dockerfile"
            "!services/$($sp.Dir)"
            "!services/$($sp.Dir)/**"
        ) -join "`n"
        Write-Utf8NoBom (Join-Path $extractDir ".dockerignore") ($ignore + "`n")
        $tag = "$($sp.Name):$imageTag"
        Log "Building image $tag ..."
        $prevEap = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        try {
            & docker build -f (Join-Path $extractDir "Dockerfile") --build-arg "SERVICE_DIR=$($sp.Dir)" --build-arg "ENTRY_DLL=$($sp.Dll)" -t $tag $extractDir 2>&1 | ForEach-Object {
                Add-Content -LiteralPath $logFile -Value ([string]$_) -Encoding UTF8
            }
            $buildCode = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $prevEap
        }
        if ($buildCode -ne 0) { throw "docker build failed for $tag : $buildCode" }
        Log "Built $tag"
    }

    Log "Running docker compose up -d ..."
    Push-Location -LiteralPath $composeDir
    try {
        $env:FDSOFT_TAG = $imageTag
        $prevEap = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        try {
            & docker compose up -d --remove-orphans --force-recreate 2>&1 | ForEach-Object {
                Add-Content -LiteralPath $logFile -Value ([string]$_) -Encoding UTF8
            }
            $upCode = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $prevEap
        }
        if ($upCode -ne 0) { throw "docker compose up failed: $upCode" }
    } finally {
        Pop-Location
    }

    Log "BUILD_DONE"
    Write-Utf8NoBom $resultFile "BUILD_DONE`n"
}
catch {
    $err = $_.Exception.Message
    Log "BUILD_FAILED: $err"
    Write-Utf8NoBom $resultFile ("BUILD_FAILED " + $err + "`n")
    exit 1
}
