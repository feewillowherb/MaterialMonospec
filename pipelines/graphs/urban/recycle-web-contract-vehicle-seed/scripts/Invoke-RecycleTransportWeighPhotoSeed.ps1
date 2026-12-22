# experimental
# Attach XNYH sand-addbatch weigh photos to today's Recycle transport rows on lab 138.
# Default is dry-run (plan only). -Apply copies files into Uploads and inserts RecycleAttachments.
[CmdletBinding()]
param(
    [switch] $Apply,
    [string] $CreatedOn = '2026-12-17',
    [ValidateSet('Weighing', 'ReceivingProof')]
    [string] $Purpose = 'Weighing'
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$GraphRoot = Split-Path -Parent $PSScriptRoot
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..\..')).Path
$ConfigPath = Join-Path $GraphRoot 'config.yaml'
$RunId = Get-Date -Format 'yyyy-MM-ddTHHmmss'
$RunDir = Join-Path $GraphRoot (Join-Path 'runs' ("weigh-photo-" + $RunId))
$PrepareDir = Join-Path $RunDir 'prepare'
$PhotoStage = Join-Path $RunDir 'photos'
New-Item -ItemType Directory -Force -Path $PrepareDir, $PhotoStage | Out-Null

function Read-YamlScalar([string] $Text, [string] $Key) {
    $pattern = '(?m)^\s*' + [regex]::Escape($Key) + ':\s*"?([^"#\r\n]+?)"?\s*(?:#.*)?$'
    $match = [regex]::Match($Text, $pattern)
    if (-not $match.Success) { return $null }
    return $match.Groups[1].Value.Trim().Trim('"').Trim("'")
}

function GuidN([string] $GuidText) {
    return ([guid]$GuidText).ToString('N').ToLowerInvariant()
}

$configText = [IO.File]::ReadAllText($ConfigPath)
$SourceProId = Read-YamlScalar $configText 'sourceProId'
$secretsRef = Read-YamlScalar $configText 'secretsRef'
$container = Read-YamlScalar $configText 'sqlContainer'
$database = Read-YamlScalar $configText 'database'
$secretsPath = Join-Path $GraphRoot $secretsRef
$secretText = [IO.File]::ReadAllText($secretsPath)
$hostName = Read-YamlScalar $secretText 'host'
$userName = Read-YamlScalar $secretText 'user'
$password = Read-YamlScalar $secretText 'password'
$remoteWork = Read-YamlScalar $secretText 'remoteWork'
$portText = Read-YamlScalar $secretText 'port'
$port = 22
if (-not [string]::IsNullOrWhiteSpace($portText)) { $port = [int]$portText }

$purposeCode = if ($Purpose -eq 'ReceivingProof') { 3 } else { 4 }
$receivedFilter = if ($Purpose -eq 'ReceivingProof') { ' AND t.ReceivingTime IS NOT NULL' } else { '' }
$nextDay = ([datetime]::ParseExact($CreatedOn, 'yyyy-MM-dd', $null)).AddDays(1).ToString('yyyy-MM-dd')
$listSql = @"
SET NOCOUNT ON;
SELECT CONVERT(varchar(36), t.Id) AS Id,
       ISNULL(t.PlateNumber,'') AS Plate,
       CONVERT(varchar(19), t.CreationTime, 120) AS Created,
       ISNULL((SELECT COUNT_BIG(*) FROM dbo.RecycleAttachments a
               WHERE a.ProId=t.ProId AND a.IsDeleted=0 AND a.BusinessType=4 AND a.Purpose=$purposeCode AND a.BusinessId=t.Id),0) AS WeighCnt
FROM dbo.RecycleTransportRecords t
WHERE t.ProId='$SourceProId' AND t.IsDeleted=0
  AND t.CreationTime >= '$CreatedOn' AND t.CreationTime < '$nextDay'$receivedFilter
ORDER BY t.CreationTime, t.PlateNumber;
"@
[IO.File]::WriteAllText((Join-Path $PrepareDir 'list-transports.sql'), $listSql, [Text.UTF8Encoding]::new($false))

$stage = Join-Path $RunDir 'upload'
New-Item -ItemType Directory -Force -Path $stage | Out-Null
$bundle = 'recycle-weigh-photo-' + $RunId
Copy-Item (Join-Path $PrepareDir 'list-transports.sql') (Join-Path $stage ($bundle + '.list.sql'))
$listRemote = @'
$ErrorActionPreference="Stop"
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$base = [IO.Path]::GetFileNameWithoutExtension($MyInvocation.MyCommand.Name) -replace '\.list$',''
$sqlPath = Join-Path $dir ($base + ".list.sql")
$container = Get-Content -LiteralPath (Join-Path $dir ($base + ".container.txt")) -Raw
$database = Get-Content -LiteralPath (Join-Path $dir ($base + ".database.txt")) -Raw
$container = $container.Trim(); $database = $database.Trim()
docker cp $sqlPath "${container}:/tmp/list.sql" | Out-Null
$bash = "SQLCMDPASSWORD=`"`$MSSQL_SA_PASSWORD`" /opt/mssql-tools18/bin/sqlcmd -b -C -I -S localhost -U sa -d $database -h -1 -W -f 65001 -i /tmp/list.sql"
docker exec $container bash -lc $bash
docker exec -u root $container bash -lc "rm -f /tmp/list.sql" | Out-Null
'@
[IO.File]::WriteAllText((Join-Path $stage ($bundle + '.list.ps1')), $listRemote, [Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText((Join-Path $stage ($bundle + '.container.txt')), $container, [Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText((Join-Path $stage ($bundle + '.database.txt')), $database, [Text.UTF8Encoding]::new($false))

$ssh = Join-Path $RepoRoot 'pipelines\_shared\ops\ssh\Invoke-SshRemote.ps1'
$scp = Join-Path $RepoRoot 'pipelines\_shared\ops\ssh\Copy-ScpToRemote.ps1'
$sshCommon = @{
    HostName = $hostName
    User = $userName
    Password = $password
    Port = $port
    RepoRoot = $RepoRoot
    EvidenceDir = (Join-Path $RunDir 'ssh-list')
}
New-Item -ItemType Directory -Force -Path $sshCommon.EvidenceDir | Out-Null
$listFiles = @(
    (Join-Path $stage ($bundle + '.list.sql')),
    (Join-Path $stage ($bundle + '.list.ps1')),
    (Join-Path $stage ($bundle + '.container.txt')),
    (Join-Path $stage ($bundle + '.database.txt'))
)
& $scp @sshCommon -LocalPath $listFiles -RemoteDir $remoteWork | Out-Null
$listOut = & $ssh @sshCommon -RemoteCommand ("powershell -NoProfile -File " + $remoteWork.TrimEnd('\') + '\' + $bundle + '.list.ps1')
$transportRows = @()
foreach ($line in ($listOut.stdout -split "`n")) {
    $trim = $line.Trim()
    if ($trim -match '^[0-9a-fA-F-]{36}\s+\S+\s+\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}\s+\d+$') {
        $parts = $trim -split '\s+'
        $transportRows += [pscustomobject]@{
            Id = $parts[0].ToLowerInvariant()
            Plate = $parts[1]
            Created = ($parts[2] + ' ' + $parts[3])
            WeighCnt = [int]$parts[4]
        }
    }
}
if ($transportRows.Count -eq 0) { throw 'no transports found for CreatedOn=' + $CreatedOn }

$manifestPath = Join-Path $RepoRoot 'pipelines\graphs\govsync\XNYH20251113001\sand-addbatch-submit\seeds\2026-01\source-run\2026-09-09T152356\photo-manifest.jsonl'
$byPlate = @{}
$fallback = New-Object System.Collections.Generic.List[string]
foreach ($line in [IO.File]::ReadLines($manifestPath)) {
    if ([string]::IsNullOrWhiteSpace($line)) { continue }
    $row = $line | ConvertFrom-Json
    if (-not $row.photoPath) { continue }
    if (-not (Test-Path -LiteralPath $row.photoPath)) { continue }
    if (-not $byPlate.ContainsKey([string]$row.carNo)) {
        $byPlate[[string]$row.carNo] = [string]$row.photoPath
        if ($fallback.Count -lt 80) { $fallback.Add([string]$row.photoPath) }
    }
}
if ($fallback.Count -eq 0) {
    $cachedPhotos = Join-Path $GraphRoot 'runs\weigh-photo-2026-12-17T140428\photos'
    if (Test-Path -LiteralPath $cachedPhotos) {
        foreach ($f in (Get-ChildItem -LiteralPath $cachedPhotos -File -Filter '*.jpg')) {
            $fallback.Add($f.FullName)
        }
    }
}
if ($fallback.Count -eq 0) { throw 'no readable photos in XNYH photo-manifest' }

$proN = GuidN $SourceProId
$planItems = @()
$rng = if ($Purpose -eq 'ReceivingProof') { [Random]::new(20261222) } else { [Random]::new(20261217) }
foreach ($row in $transportRows) {
    if ($row.WeighCnt -gt 0) {
        $planItems += [ordered]@{
            transportId = $row.Id
            plate = $row.Plate
            skip = $true
            reason = 'already-has-weigh-photo'
        }
        continue
    }
    $photo = $null
    $matched = $false
    if ($byPlate.ContainsKey($row.Plate)) {
        $photo = $byPlate[$row.Plate]
        $matched = $true
    } else {
        $photo = $fallback[$rng.Next(0, $fallback.Count)]
    }
    $attId = [guid]::NewGuid().ToString().ToLowerInvariant()
    $ext = [IO.Path]::GetExtension($photo).ToLowerInvariant()
    if ([string]::IsNullOrWhiteSpace($ext)) { $ext = '.jpg' }
    $stored = (GuidN $attId) + $ext
    $bizN = GuidN $row.Id
    $rel = "Uploads/Recycle/$proN/$bizN/$stored"
    $destName = "$attId$ext"
    Copy-Item -LiteralPath $photo -Destination (Join-Path $PhotoStage $destName) -Force
    $size = (Get-Item -LiteralPath (Join-Path $PhotoStage $destName)).Length
    if ($size -le 0) { throw "empty photo $photo" }
    $planItems += [ordered]@{
        transportId = $row.Id
        plate = $row.Plate
        skip = $false
        matchedPlate = $matched
        attachmentId = $attId
        fileName = [IO.Path]::GetFileName($photo)
        stagedName = $destName
        storageKey = $rel
        hostDir = "C:\wwwroot\UrbanManagement\Uploads\Recycle\$proN\$bizN"
        size = $size
        sourcePhoto = $photo
    }
}

$toWrite = @($planItems | Where-Object { -not $_.skip })
$plan = [ordered]@{
    marker = 'recycle-transport-weigh-photo-seed'
    createdOn = $CreatedOn
    sourceProId = $SourceProId
    transports = $transportRows.Count
    alreadyHad = @($planItems | Where-Object { $_.skip }).Count
    toAttach = $toWrite.Count
    items = $planItems
}
$planJson = $plan | ConvertTo-Json -Depth 8
[IO.File]::WriteAllText((Join-Path $PrepareDir 'plan.json'), $planJson + "`n", [Text.UTF8Encoding]::new($false))

$sqlLines = New-Object System.Collections.Generic.List[string]
$sqlLines.Add('SET QUOTED_IDENTIFIER ON;')
$sqlLines.Add('SET ANSI_NULLS ON;')
$sqlLines.Add('SET XACT_ABORT ON;')
$sqlLines.Add('SET NOCOUNT ON;')
$sqlLines.Add('BEGIN TRAN;')
$stamp = ('seedweigh' + ($RunId -replace '[^0-9]', '')).Substring(0, [Math]::Min(40, ('seedweigh' + ($RunId -replace '[^0-9]', '')).Length))
foreach ($item in $toWrite) {
    $fn = ($item.fileName -replace "'", "''")
    $sk = ($item.storageKey -replace "'", "''")
    $sqlLines.Add(@"
IF NOT EXISTS (
  SELECT 1 FROM dbo.RecycleAttachments
  WHERE ProId='$SourceProId' AND IsDeleted=0 AND BusinessType=4 AND Purpose=$purposeCode AND BusinessId='$($item.transportId)')
AND EXISTS (
  SELECT 1 FROM dbo.RecycleTransportRecords
  WHERE Id='$($item.transportId)' AND ProId='$SourceProId' AND IsDeleted=0)
BEGIN
  INSERT INTO dbo.RecycleAttachments (
    Id, ProId, BusinessType, BusinessId, Purpose, StorageKey, FileName, ContentType, Size,
    ExtraProperties, ConcurrencyStamp, CreationTime, CreatorId, LastModificationTime, LastModifierId,
    IsDeleted, DeleterId, DeletionTime)
  VALUES (
    '$($item.attachmentId)', '$SourceProId', 4, '$($item.transportId)', $purposeCode, N'$sk', N'$fn', N'image/jpeg', $($item.size),
    N'{}', N'$stamp', SYSUTCDATETIME(), NULL, NULL, NULL, 0, NULL, NULL);
END
"@.Trim())
}
$sqlLines.Add(@"
SELECT CONCAT('targetTransports=', COUNT_BIG(*)) FROM dbo.RecycleTransportRecords t
 WHERE t.ProId='$SourceProId' AND t.IsDeleted=0 AND t.CreationTime >= '$CreatedOn' AND t.CreationTime < '$nextDay'$receivedFilter;
SELECT CONCAT('weighOnTarget=', COUNT_BIG(*)) FROM dbo.RecycleAttachments a
 WHERE a.ProId='$SourceProId' AND a.IsDeleted=0 AND a.BusinessType=4 AND a.Purpose=$purposeCode
   AND a.BusinessId IN (
     SELECT t.Id FROM dbo.RecycleTransportRecords t
     WHERE t.ProId='$SourceProId' AND t.IsDeleted=0 AND t.CreationTime >= '$CreatedOn' AND t.CreationTime < '$nextDay'$receivedFilter);
COMMIT;
"@.Trim())
[IO.File]::WriteAllText((Join-Path $PrepareDir 'seed.apply.sql'), ($sqlLines -join "`n") + "`n", [Text.UTF8Encoding]::new($false))

$summaryPath = Join-Path $RunDir 'summary.json'
$reportPath = Join-Path $RunDir 'report.md'
if (-not $Apply) {
    $summary = [ordered]@{
        graphId = 'recycle-web-contract-vehicle-seed'
        runId = $RunId
        mode = 'preview'
        result = 'pass'
        createdOn = $CreatedOn
        transports = $transportRows.Count
        alreadyHad = $plan.alreadyHad
        toAttach = $plan.toAttach
    }
    [IO.File]::WriteAllText($summaryPath, (($summary | ConvertTo-Json -Depth 5) + "`n"), [Text.UTF8Encoding]::new($false))
    $report = @"
# recycle transport weigh photo $RunId

mode: preview
result: pass
createdOn: $CreatedOn
transports: $($transportRows.Count)
alreadyHad: $($plan.alreadyHad)
toAttach: $($plan.toAttach)

Pass -Apply to copy XNYH photos into Uploads and insert RecycleAttachments (Purpose=Weighing).
"@
    [IO.File]::WriteAllText($reportPath, $report.Trim() + "`n", [Text.UTF8Encoding]::new($false))
    Write-Output ("result=pass mode=preview run=" + $RunId + " toAttach=" + $plan.toAttach)
    exit 0
}

if ($toWrite.Count -eq 0) {
    $summary = [ordered]@{
        graphId = 'recycle-web-contract-vehicle-seed'
        runId = $RunId
        mode = 'apply'
        result = 'pass'
        reason = 'nothing-to-attach'
        createdOn = $CreatedOn
        transports = $transportRows.Count
        alreadyHad = $plan.alreadyHad
        toAttach = 0
    }
    [IO.File]::WriteAllText($summaryPath, (($summary | ConvertTo-Json -Depth 5) + "`n"), [Text.UTF8Encoding]::new($false))
    Write-Output ("result=pass mode=apply run=" + $RunId + " nothing-to-attach")
    exit 0
}

# stage apply bundle
Copy-Item (Join-Path $PrepareDir 'seed.apply.sql') (Join-Path $stage ($bundle + '.apply.sql')) -Force
Copy-Item (Join-Path $PrepareDir 'plan.json') (Join-Path $stage ($bundle + '.plan.json')) -Force
$applyRemote = @'
$ErrorActionPreference="Stop"
$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$base = [IO.Path]::GetFileNameWithoutExtension($MyInvocation.MyCommand.Name)
$plan = Get-Content -LiteralPath (Join-Path $dir ($base + ".plan.json")) -Raw -Encoding UTF8 | ConvertFrom-Json
$photoRoot = Join-Path $dir ($base + "-photos")
$copied = 0
foreach ($item in $plan.items) {
  if ($item.skip) { continue }
  $src = Join-Path $photoRoot ([string]$item.stagedName)
  if (-not (Test-Path -LiteralPath $src)) { throw ("missing staged photo " + $item.stagedName) }
  New-Item -ItemType Directory -Force -Path ([string]$item.hostDir) | Out-Null
  $leaf = Split-Path -Leaf (($item.storageKey -replace '/', '\'))
  $dest = Join-Path ([string]$item.hostDir) $leaf
  Copy-Item -LiteralPath $src -Destination $dest -Force
  $copied++
}
Write-Output ("copied=" + $copied)
$container = (Get-Content -LiteralPath (Join-Path $dir ($base + ".container.txt")) -Raw).Trim()
$database = (Get-Content -LiteralPath (Join-Path $dir ($base + ".database.txt")) -Raw).Trim()
$sqlPath = Join-Path $dir ($base + ".apply.sql")
docker cp $sqlPath "${container}:/tmp/weigh-apply.sql" | Out-Null
$bash = "SQLCMDPASSWORD=`"`$MSSQL_SA_PASSWORD`" /opt/mssql-tools18/bin/sqlcmd -b -C -I -S localhost -U sa -d $database -h -1 -W -f 65001 -i /tmp/weigh-apply.sql"
$output = docker exec $container bash -lc $bash | Out-String
$code = $LASTEXITCODE
docker exec -u root $container bash -lc "rm -f /tmp/weigh-apply.sql" | Out-Null
if ($code -ne 0) {
  Write-Output $output
  throw "sql-failed"
}
foreach ($line in ($output -split "`n")) {
  if ($line -match '^(targetTransports|weighOnTarget)=\d+') { Write-Output $line.Trim() }
}
Write-Output "applied=1"
'@
[IO.File]::WriteAllText((Join-Path $stage ($bundle + '.ps1')), $applyRemote, [Text.UTF8Encoding]::new($false))

$localPhotoBundle = Join-Path $stage ($bundle + '-photos')
New-Item -ItemType Directory -Force -Path $localPhotoBundle | Out-Null
foreach ($item in $toWrite) {
    Copy-Item (Join-Path $PhotoStage $item.stagedName) (Join-Path $localPhotoBundle $item.stagedName) -Force
}

$applyEvidence = Join-Path $RunDir 'ssh-apply'
New-Item -ItemType Directory -Force -Path $applyEvidence | Out-Null
$applyCommon = @{
    HostName = $hostName
    User = $userName
    Password = $password
    Port = $port
    RepoRoot = $RepoRoot
    EvidenceDir = $applyEvidence
}
$uploadFiles = @(
    (Join-Path $stage ($bundle + '.ps1')),
    (Join-Path $stage ($bundle + '.apply.sql')),
    (Join-Path $stage ($bundle + '.plan.json')),
    (Join-Path $stage ($bundle + '.container.txt')),
    (Join-Path $stage ($bundle + '.database.txt'))
) + @(Get-ChildItem -LiteralPath $localPhotoBundle -File | ForEach-Object { $_.FullName })

# SCP photos into remote subdir: upload scripts first, then photos into bundle-photos
& $scp @applyCommon -LocalPath $uploadFiles[0..4] -RemoteDir $remoteWork | Out-Null
& $scp @applyCommon -LocalPath @(Get-ChildItem -LiteralPath $localPhotoBundle -File | ForEach-Object { $_.FullName }) -RemoteDir ($remoteWork.TrimEnd('\') + '\' + $bundle + '-photos') | Out-Null
$remote = & $ssh @applyCommon -RemoteCommand ("powershell -NoProfile -File " + $remoteWork.TrimEnd('\') + '\' + $bundle + '.ps1')
$counts = @{}
foreach ($line in ($remote.stdout -split "`n")) {
    if ($line -match '^(copied|targetTransports|weighOnTarget|applied)=(\d+)\s*$') {
        $counts[$Matches[1]] = [int]$Matches[2]
    }
}
$ok = ($counts['applied'] -eq 1) -and ($counts['copied'] -eq $toWrite.Count) -and ($counts['weighOnTarget'] -ge $transportRows.Count)
$result = if ($ok) { 'pass' } else { 'fail' }
$summary = [ordered]@{
    graphId = 'recycle-web-contract-vehicle-seed'
    runId = $RunId
    mode = 'apply'
    result = $result
    createdOn = $CreatedOn
    transports = $transportRows.Count
    alreadyHad = $plan.alreadyHad
    toAttach = $toWrite.Count
    counts = $counts
}
[IO.File]::WriteAllText($summaryPath, (($summary | ConvertTo-Json -Depth 6) + "`n"), [Text.UTF8Encoding]::new($false))
$report = @"
# recycle transport weigh photo $RunId

mode: apply
result: $result
createdOn: $CreatedOn
toAttach: $($toWrite.Count)
counts: $($counts | ConvertTo-Json -Compress)
"@
[IO.File]::WriteAllText($reportPath, $report.Trim() + "`n", [Text.UTF8Encoding]::new($false))
Write-Output ("result=" + $result + " run=" + $RunId)
if ($result -ne 'pass') { exit 2 }
