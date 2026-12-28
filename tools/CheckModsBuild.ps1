# Encoding: UTF-8 with BOM is required for Windows PowerShell 5.1 Korean text.
param(
    # Relative to this script by default: tools -> RimWorldModBase -> Mods.
    [string]$ModsRoot = "..\.."
)

$ErrorActionPreference = "Stop"
if (-not [System.IO.Path]::IsPathRooted($ModsRoot)) {
    $ModsRoot = Join-Path $PSScriptRoot $ModsRoot
}
$ModsRoot = [System.IO.Path]::GetFullPath($ModsRoot)

# Workshop/GitHub timing tolerance is user-configurable in the adjacent JSON file.
$workshopGitHubGracePeriodHours = 72.0
$workshopSettingsPath = Join-Path $PSScriptRoot "CheckModsBuild.settings.json"
if (Test-Path -LiteralPath $workshopSettingsPath -PathType Leaf) {
    try {
        $workshopSettings = Get-Content -LiteralPath $workshopSettingsPath -Raw | ConvertFrom-Json -ErrorAction Stop
        $graceSetting = $workshopSettings.PSObject.Properties["WorkshopGitHubGracePeriodHours"]
        if ($null -eq $graceSetting) {
            throw "WorkshopGitHubGracePeriodHours 설정이 없음"
        }
        $configuredGraceHours = [double]$graceSetting.Value
        if ([double]::IsNaN($configuredGraceHours) -or [double]::IsInfinity($configuredGraceHours) -or $configuredGraceHours -lt 0 -or $configuredGraceHours -gt 8760) {
            throw "유예 시간은 0~8760 사이의 숫자여야 함"
        }
        $workshopGitHubGracePeriodHours = $configuredGraceHours
    }
    catch {
        Write-Host ("설정 파일을 읽지 못함: {0}" -f $_.Exception.Message) -ForegroundColor Yellow
        Write-Host "기본 유예 시간 72시간을 사용합니다." -ForegroundColor Yellow
    }
}
else {
    Write-Host "설정 파일이 없어 기본 유예 시간 72시간을 사용합니다: $workshopSettingsPath" -ForegroundColor Yellow
}
$workshopGitHubGracePeriodSeconds = [long][Math]::Round($workshopGitHubGracePeriodHours * 3600)

if (-not (Test-Path -LiteralPath $ModsRoot -PathType Container)) {
    Write-Host "ERROR: Mods folder not found: $ModsRoot" -ForegroundColor Red
    exit 2
}

Write-Host "============================================================" -ForegroundColor Cyan
Write-Host " RimWorld 1.7 - Lilly template project checker" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "Mods folder: $ModsRoot"
Write-Host ""
Write-Host "Project settings, Git remotes, and Steam Workshop publication are inspected."
Write-Host "Steam Workshop checks are read-only; upload, download, and subscription actions are never executed."
Write-Host "Build.bat and dotnet build are never executed by this checker."
Write-Host "Git remote checks run for every immediate mod folder, regardless of project settings."
Write-Host ("GitHub-to-Workshop grace period: {0} hours (CheckModsBuild.settings.json)" -f $workshopGitHubGracePeriodHours)
Write-Host "Steam Workshop checks compare local Git commit timestamps with published item update times; no subscribed Workshop copy is required."
Write-Host ""

$eligible = New-Object System.Collections.Generic.List[object]
$skipped = New-Object System.Collections.Generic.List[object]
$checkPassed = 0
$gitCheckPassed = 0
$gitCheckFailed = 0
$pullAvailable = 0
$gitCheckedFolders = 0
$buildRequired = 0
$buildUpToDate = 0
$buildStatusUnknown = 0
$buildStatuses = New-Object System.Collections.Generic.List[object]

function Test-Contains([string]$Text, [string]$Pattern) {
    return [regex]::IsMatch($Text, $Pattern, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
}

$gitWorker = {
    param([string]$ModRoot)
    try {
        if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
            return [pscustomobject]@{ Success = $false; Behind = 0; Message = "Git이 설치되어 있지 않거나 PATH에 없음" }
        }
        & git -C $ModRoot rev-parse --is-inside-work-tree *> $null
        if ($LASTEXITCODE -ne 0) {
            return [pscustomobject]@{ Success = $false; Behind = 0; Message = "폴더가 Git 저장소가 아님 (ZIP/일반 폴더는 비교 불가)" }
        }
        $branch = (& git -C $ModRoot symbolic-ref --quiet --short HEAD 2>$null)
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace(($branch -join ""))) {
            return [pscustomobject]@{ Success = $false; Behind = 0; Message = "현재 브랜치를 확인할 수 없음 (detached HEAD)" }
        }
        $branch = ($branch | Select-Object -First 1).Trim()
        $remoteUrl = (& git -C $ModRoot remote get-url origin 2>$null)
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace(($remoteUrl -join ""))) {
            return [pscustomobject]@{ Success = $false; Behind = 0; Message = "origin 원격 저장소가 설정되지 않음" }
        }
        & git -C $ModRoot fetch --quiet origin
        if ($LASTEXITCODE -ne 0) {
            return [pscustomobject]@{ Success = $false; Behind = 0; Message = "git fetch 실패 (네트워크/인증/원격 저장소 확인 필요)" }
        }
        $upstream = (& git -C $ModRoot rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>$null)
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace(($upstream -join ""))) {
            $fallback = "origin/$branch"
            & git -C $ModRoot show-ref --verify --quiet "refs/remotes/$fallback"
            if ($LASTEXITCODE -ne 0) {
                return [pscustomobject]@{ Success = $false; Behind = 0; Message = "추적 브랜치가 없음. 로컬 브랜치의 upstream을 설정해야 함" }
            }
            $upstream = $fallback
        }
        else {
            $upstream = ($upstream | Select-Object -First 1).Trim()
        }

        $counts = (& git -C $ModRoot rev-list --left-right --count "HEAD...$upstream" 2>$null)
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace(($counts -join ""))) {
            return [pscustomobject]@{ Success = $false; Behind = 0; Message = "로컬/원격 커밋 차이를 계산할 수 없음" }
        }
        $parts = (($counts | Select-Object -First 1).Trim() -split '\s+')
        if ($parts.Count -lt 2) {
            return [pscustomobject]@{ Success = $false; Behind = 0; Message = "Git 커밋 비교 결과 형식이 올바르지 않음" }
        }
        $ahead = [int]$parts[0]
        $behind = [int]$parts[1]

        $localCommitText = (& git -C $ModRoot show -s --format=%ct HEAD 2>$null)
        $remoteCommitText = (& git -C $ModRoot show -s --format=%ct $upstream 2>$null)
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace(($localCommitText -join "")) -or [string]::IsNullOrWhiteSpace(($remoteCommitText -join ""))) {
            return [pscustomobject]@{ Success = $false; Behind = 0; Message = "로컬 또는 원격 최신 커밋 시각을 확인할 수 없음" }
        }
        $localCommitTime = [long](($localCommitText | Select-Object -First 1).Trim())
        $remoteCommitTime = [long](($remoteCommitText | Select-Object -First 1).Trim())

        # Detect uncommitted game-facing files, excluding repository-only/development files.
        $dirtyLines = @(& git -C $ModRoot status --porcelain=v1 --untracked-files=all 2>$null)
        $dirtyFiles = New-Object System.Collections.Generic.List[string]
        foreach ($dirtyLine in $dirtyLines) {
            if ([string]::IsNullOrWhiteSpace($dirtyLine) -or $dirtyLine.Length -lt 4) { continue }
            $dirtyPath = $dirtyLine.Substring(3).Trim()
            if ($dirtyPath -match ' -> ') { $dirtyPath = ($dirtyPath -split ' -> ', 2)[-1] }
            $dirtyPath = $dirtyPath.Trim('"').Replace('\', '/')
            if ($dirtyPath -match '^(?i)(?:\.gitattributes|\.gitignore|README(?:\.[^/]*)?|CHANGELOG(?:\.[^/]*)?|AI_WORK_GUIDE\.md|Build\.bat|CheckModsBuild\.(?:ps1|bat)|CheckModsBuild\.settings\.json|Source/|\.git/|\.vs/|bin/|obj/|packages/|node_modules/|About/PublishedFileId\.txt$)') {
                continue
            }
            $dirtyFiles.Add($dirtyPath)
        }

        $message = "GitHub와 로컬 커밋이 동일함"
        if ($behind -gt 0) { $message = "$upstream 기준 $behind개 커밋을 당겨올 수 있음 (로컬 전용 커밋: $ahead개)" }
        elseif ($ahead -gt 0) { $message = "당겨올 변경 없음 (로컬 전용 커밋: $ahead개)" }

        return [pscustomobject]@{
            Success = $true
            Behind = $behind
            Ahead = $ahead
            Upstream = $upstream
            LocalCommitTime = $localCommitTime
            RemoteCommitTime = $remoteCommitTime
            DirtyCount = $dirtyFiles.Count
            DirtyFiles = @($dirtyFiles)
            Message = $message
        }
    }
    catch {
        $detail = $_.Exception.Message
        if ($detail.Length -gt 220) { $detail = $detail.Substring(0, 220) }
        return [pscustomobject]@{ Success = $false; Behind = 0; Message = "Git 확인 실패: $detail" }
    }
}
$modFolders = Get-ChildItem -LiteralPath $ModsRoot -Directory | Sort-Object Name

# Run Git checks concurrently, independent of project/template validation.
# Results are emitted in folder-name order so console output remains deterministic.
Write-Host "====================== Git 원격 변경 확인 ======================" -ForegroundColor Cyan
$maxParallelGitChecks = [Math]::Min(8, $modFolders.Count)
$gitJobs = New-Object System.Collections.Generic.List[object]
$gitChecksByModName = @{}

if ($modFolders.Count -gt 0) {
    $runspacePool = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspacePool(1, $maxParallelGitChecks)
    $runspacePool.Open()

    try {
        foreach ($folder in $modFolders) {
            $powerShell = [System.Management.Automation.PowerShell]::Create()
            $powerShell.RunspacePool = $runspacePool
            [void]$powerShell.AddScript($gitWorker.ToString()).AddArgument($folder.FullName)
            $asyncResult = $powerShell.BeginInvoke()

            $gitJobs.Add([pscustomobject]@{
                Name = $folder.Name
                PowerShell = $powerShell
                AsyncResult = $asyncResult
            })
        }

        foreach ($job in $gitJobs) {
            $gitCheckedFolders++
            try {
                $workerResults = @($job.PowerShell.EndInvoke($job.AsyncResult))
                if ($workerResults.Count -gt 0) {
                    $gitCheck = $workerResults[0]
                }
                else {
                    $gitCheck = [pscustomobject]@{
                        Success = $false
                        Behind = 0
                        Message = "Git 검사 작업에서 결과를 반환하지 않음"
                    }
                }
            }
            catch {
                $gitCheck = [pscustomobject]@{
                    Success = $false
                    Behind = 0
                    Message = "병렬 Git 검사 실패: $($_.Exception.Message)"
                }
            }
            finally {
                $job.PowerShell.Dispose()
            }

            $gitChecksByModName[$job.Name] = $gitCheck

            if ($gitCheck.Success) {
                $gitCheckPassed++
                if ($gitCheck.Behind -gt 0) {
                    $pullAvailable++
                    Write-Host ("GIT PULL AVAILABLE: {0} - {1}" -f $job.Name, $gitCheck.Message) -ForegroundColor Yellow
                }
                else {
                    Write-Host ("GIT UP TO DATE: {0} - {1}" -f $job.Name, $gitCheck.Message) -ForegroundColor Green
                }
            }
            else {
                $gitCheckFailed++
                Write-Host ("GIT CHECK UNAVAILABLE: {0} - {1}" -f $job.Name, $gitCheck.Message) -ForegroundColor DarkYellow
            }
        }
    }
    finally {
        foreach ($job in $gitJobs) {
            if ($null -ne $job.PowerShell) {
                $job.PowerShell.Dispose()
            }
        }
        $runspacePool.Close()
        $runspacePool.Dispose()
    }
}
Write-Host ""

# Steam Workshop publication and local-content checks.
# This section inspects publication metadata and local files only.
# It never uploads, downloads, subscribes, or changes Workshop content.

# Steam Workshop freshness checks. No separate subscribed Workshop copy is required.
$workshopResults = New-Object System.Collections.Generic.List[object]
$workshopRecords = New-Object System.Collections.Generic.List[object]
$workshopModFolders = New-Object System.Collections.Generic.List[object]
$checkerRoot = [System.IO.Path]::GetFullPath($PSScriptRoot).TrimEnd([char[]]@('\', '/'))

foreach ($folder in $modFolders) {
    $candidateRoot = [System.IO.Path]::GetFullPath($folder.FullName).TrimEnd([char[]]@('\', '/'))
    if ([string]::Equals($candidateRoot, $checkerRoot, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
    $candidateAbout = Join-Path $folder.FullName "About\About.xml"
    if (Test-Path -LiteralPath $candidateAbout -PathType Leaf) { $workshopModFolders.Add($folder) }
}

Write-Host "====================== Steam 창작마당 검사 ======================" -ForegroundColor Cyan
Write-Host "로컬 Mods 폴더의 Git 커밋 시각과 창작마당 갱신 시각을 비교합니다."
Write-Host "별도 Workshop 구독 사본은 필요하지 않습니다. 업로드, 다운로드, 구독은 실행하지 않습니다."
Write-Host ""

foreach ($folder in $workshopModFolders) {
    $publishedIdPath = Join-Path $folder.FullName "About\PublishedFileId.txt"
    $record = [pscustomobject]@{ Name = $folder.Name; Root = $folder.FullName; Id = $null; Status = $null; Detail = $null }
    if (-not (Test-Path -LiteralPath $publishedIdPath -PathType Leaf)) {
        $record.Status = "PUBLISHED ID FILE MISSING"
        $record.Detail = "About\PublishedFileId.txt 없음 (미등록 또는 게시 ID 파일 미보유 - 확인 필요)"
    }
    else {
        try {
            $publishedIdText = Get-Content -LiteralPath $publishedIdPath -Raw
            if ($publishedIdText -match '(?m)^\s*(?<id>\d{5,})\s*$') {
                $record.Id = $Matches["id"]
            }
            else {
                $record.Status = "INVALID PUBLISHED ID"
                $record.Detail = "PublishedFileId.txt에서 숫자 형식의 Workshop ID를 찾을 수 없음"
            }
        }
        catch {
            $record.Status = "INVALID PUBLISHED ID"
            $record.Detail = "PublishedFileId.txt 읽기 실패: $($_.Exception.Message)"
        }
    }
    $workshopRecords.Add($record)
}

$workshopIdCounts = @{}
foreach ($record in $workshopRecords) {
    if ([string]::IsNullOrWhiteSpace($record.Id)) { continue }
    if (-not $workshopIdCounts.ContainsKey($record.Id)) { $workshopIdCounts[$record.Id] = 0 }
    $workshopIdCounts[$record.Id]++
}
$duplicateWorkshopIds = @{}
foreach ($id in $workshopIdCounts.Keys) {
    if ($workshopIdCounts[$id] -gt 1) { $duplicateWorkshopIds[$id] = $true }
}

$steamDetailsById = @{}
$steamApiError = $null
$uniqueWorkshopIds = @()
foreach ($record in $workshopRecords) {
    if ([string]::IsNullOrWhiteSpace($record.Id)) { continue }
    if (-not ($uniqueWorkshopIds -contains $record.Id)) { $uniqueWorkshopIds += $record.Id }
}

if ($uniqueWorkshopIds.Count -gt 0) {
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    }
    catch { }

    for ($batchStart = 0; $batchStart -lt $uniqueWorkshopIds.Count; $batchStart += 100) {
        $batchEnd = [Math]::Min($batchStart + 99, $uniqueWorkshopIds.Count - 1)
        $requestBody = @{ itemcount = ($batchEnd - $batchStart + 1) }
        for ($index = $batchStart; $index -le $batchEnd; $index++) {
            $requestBody["publishedfileids[$($index - $batchStart)]"] = $uniqueWorkshopIds[$index]
        }
        try {
            $apiResponse = Invoke-RestMethod -Uri "https://api.steampowered.com/ISteamRemoteStorage/GetPublishedFileDetails/v1/" -Method Post -Body $requestBody -ContentType "application/x-www-form-urlencoded" -TimeoutSec 20 -UseBasicParsing
            if ($null -eq $apiResponse.response -or $null -eq $apiResponse.response.publishedfiledetails) {
                throw "Steam API 응답에 게시물 상세 정보가 없음"
            }
            foreach ($detail in @($apiResponse.response.publishedfiledetails)) {
                if ($null -ne $detail -and -not [string]::IsNullOrWhiteSpace([string]$detail.publishedfileid)) {
                    $detailId = [string]$detail.publishedfileid
                    $steamDetailsById[$detailId] = $detail
                }
            }
        }
        catch {
            $steamApiError = $_.Exception.Message
            break
        }
    }
}

foreach ($record in $workshopRecords) {
    if (-not [string]::IsNullOrWhiteSpace($record.Status)) {
        $workshopResults.Add($record)
        continue
    }
    if ($duplicateWorkshopIds.ContainsKey($record.Id)) {
        $record.Status = "DUPLICATE PUBLISHED ID"
        $record.Detail = "같은 Workshop ID를 사용하는 로컬 모드 폴더가 여러 개 있음: $($record.Id)"
        $workshopResults.Add($record)
        continue
    }
    if ($null -ne $steamApiError -and -not $steamDetailsById.ContainsKey($record.Id)) {
        $record.Status = "STEAM API UNAVAILABLE"
        $record.Detail = "Steam 게시물 조회 실패: $steamApiError"
        $workshopResults.Add($record)
        continue
    }
    if (-not $steamDetailsById.ContainsKey($record.Id)) {
        $record.Status = "WORKSHOP ITEM NOT FOUND"
        $record.Detail = "Steam API 응답에서 ID $($record.Id)의 게시물을 찾지 못함"
        $workshopResults.Add($record)
        continue
    }

    $detail = $steamDetailsById[$record.Id]
    if ([int]$detail.result -ne 1) {
        $record.Status = "WORKSHOP ITEM NOT ACCESSIBLE"
        $record.Detail = "Steam API 조회 결과 코드: $($detail.result) (삭제, 비공개 또는 접근 제한 가능성)"
        $workshopResults.Add($record)
        continue
    }

    $remoteUpdated = 0L
    try { if ($null -ne $detail.time_updated) { $remoteUpdated = [long]$detail.time_updated } }
    catch { $remoteUpdated = 0L }
    if ($remoteUpdated -le 0) {
        $record.Status = "WORKSHOP UPDATE TIME UNKNOWN"
        $record.Detail = "게시물 확인됨: $($detail.title) / 창작마당 갱신 시각을 확인할 수 없음"
        $workshopResults.Add($record)
        continue
    }

    $workshopDateText = [DateTimeOffset]::FromUnixTimeSeconds($remoteUpdated).ToLocalTime().ToString("yyyy-MM-dd HH:mm")
    if (-not $gitChecksByModName.ContainsKey($record.Name)) {
        $record.Status = "GIT SOURCE CHECK UNAVAILABLE"
        $record.Detail = "게시물 확인됨: $($detail.title) / 창작마당 갱신: $workshopDateText / Git 검사 결과 없음"
        $workshopResults.Add($record)
        continue
    }

    $gitInfo = $gitChecksByModName[$record.Name]
    if ($null -eq $gitInfo -or -not $gitInfo.Success -or $null -eq $gitInfo.LocalCommitTime -or $null -eq $gitInfo.RemoteCommitTime) {
        $gitMessage = "Git 최신 커밋 시각을 확인할 수 없음"
        if ($null -ne $gitInfo -and -not [string]::IsNullOrWhiteSpace($gitInfo.Message)) { $gitMessage = $gitInfo.Message }
        $record.Status = "GIT SOURCE CHECK UNAVAILABLE"
        $record.Detail = "게시물 확인됨: $($detail.title) / 창작마당 갱신: $workshopDateText / $gitMessage"
        $workshopResults.Add($record)
        continue
    }

    $localCommitText = [DateTimeOffset]::FromUnixTimeSeconds([long]$gitInfo.LocalCommitTime).ToLocalTime().ToString("yyyy-MM-dd HH:mm")
    $remoteCommitText = [DateTimeOffset]::FromUnixTimeSeconds([long]$gitInfo.RemoteCommitTime).ToLocalTime().ToString("yyyy-MM-dd HH:mm")
    if ([int]$gitInfo.DirtyCount -gt 0) {
        $dirtyText = (@($gitInfo.DirtyFiles | Select-Object -First 4) -join ", ")
        $record.Status = "LOCAL CHANGES NEED UPLOAD CHECK"
        $record.Detail = "미커밋 배포 대상 변경 $($gitInfo.DirtyCount)개: $dirtyText / 로컬 커밋: $localCommitText / GitHub 커밋: $remoteCommitText / 창작마당 갱신: $workshopDateText"
        $workshopResults.Add($record)
        continue
    }

    if ([long]$gitInfo.RemoteCommitTime -gt $remoteUpdated) {
        $sourceLagSeconds = [long]$gitInfo.RemoteCommitTime - $remoteUpdated
        if ($workshopGitHubGracePeriodSeconds -gt 0 -and $sourceLagSeconds -le $workshopGitHubGracePeriodSeconds) {
            $sourceLagHours = [Math]::Round($sourceLagSeconds / 3600.0, 1)
            $remainingGraceHours = [Math]::Round(($workshopGitHubGracePeriodSeconds - $sourceLagSeconds) / 3600.0, 1)
            $record.Status = "GITHUB SYNC GRACE PERIOD"
            $record.Detail = "GitHub 커밋이 창작마당 갱신보다 $sourceLagHours시간 늦음. 설정된 유예 시간 $workshopGitHubGracePeriodHours시간 안이므로 업로드 누락 경고를 보류함 (남은 유예 약 $remainingGraceHours시간)"
        }
        else {
            $record.Status = "GITHUB SOURCE NEWER THAN WORKSHOP"
            $record.Detail = "GitHub 최신 커밋($remoteCommitText)이 창작마당 갱신($workshopDateText)보다 유예 시간 초과로 늦음. 업로드 누락 의심"
        }
    }
    elseif ([long]$gitInfo.LocalCommitTime -gt $remoteUpdated) {
        $record.Status = "LOCAL COMMIT NEWER THAN WORKSHOP"
        $record.Detail = "로컬 커밋($localCommitText)이 창작마당 갱신($workshopDateText)보다 늦음. 업로드 누락 의심"
    }
    elseif ([int]$gitInfo.Behind -gt 0) {
        $record.Status = "GITHUB PULL AND WORKSHOP CHECK"
        $record.Detail = "GitHub에 로컬보다 새 커밋 $($gitInfo.Behind)개 있음 / 로컬 커밋: $localCommitText / GitHub 커밋: $remoteCommitText / 창작마당 갱신: $workshopDateText"
    }
    else {
        $record.Status = "WORKSHOP UPDATED AFTER SOURCE COMMIT"
        $record.Detail = "GitHub 커밋: $remoteCommitText / 로컬 커밋: $localCommitText / 창작마당 갱신: $workshopDateText. 시간상 창작마당 갱신이 더 최근임 (파일 동일성 검증은 아님)"
    }
    $workshopResults.Add($record)
}

foreach ($record in $workshopResults) {
    $line = "{0}: {1} - {2}" -f $record.Status, $record.Name, $record.Detail
    if ($record.Status -eq "WORKSHOP UPDATED AFTER SOURCE COMMIT") {
        Write-Host $line -ForegroundColor Green
    }
    elseif ($record.Status -eq "GITHUB SYNC GRACE PERIOD") {
        Write-Host $line -ForegroundColor Cyan
    }
    elseif ($record.Status -match "NEWER THAN WORKSHOP|NEED UPLOAD CHECK|GITHUB PULL") {
        Write-Host $line -ForegroundColor Yellow
    }
    elseif ($record.Status -match "ID FILE MISSING|INVALID PUBLISHED ID|DUPLICATE") {
        Write-Host $line -ForegroundColor Red
    }
    else {
        Write-Host $line -ForegroundColor DarkYellow
    }
}

$workshopIdMissing = @($workshopResults | Where-Object { $_.Status -eq "PUBLISHED ID FILE MISSING" }).Count
$workshopUploadSuspected = @($workshopResults | Where-Object {
    $_.Status -in @("GITHUB SOURCE NEWER THAN WORKSHOP", "LOCAL COMMIT NEWER THAN WORKSHOP", "LOCAL CHANGES NEED UPLOAD CHECK")
}).Count
$workshopTimeNewer = @($workshopResults | Where-Object { $_.Status -eq "WORKSHOP UPDATED AFTER SOURCE COMMIT" }).Count
$workshopGracePeriod = @($workshopResults | Where-Object { $_.Status -eq "GITHUB SYNC GRACE PERIOD" }).Count
$workshopOther = $workshopResults.Count - $workshopIdMissing - $workshopUploadSuspected - $workshopTimeNewer - $workshopGracePeriod

Write-Host ""
Write-Host "====================== 창작마당 검사 요약 ======================" -ForegroundColor Cyan
Write-Host ("검사 대상 모드: {0}" -f $workshopResults.Count) -ForegroundColor Cyan
Write-Host ("게시 ID 파일 없음: {0}" -f $workshopIdMissing) -ForegroundColor $(if ($workshopIdMissing -gt 0) { "Red" } else { "Green" })
Write-Host ("업로드 누락/로컬 변경 의심: {0}" -f $workshopUploadSuspected) -ForegroundColor $(if ($workshopUploadSuspected -gt 0) { "Yellow" } else { "Green" })
Write-Host ("창작마당 갱신 시각이 더 최근: {0}" -f $workshopTimeNewer) -ForegroundColor Green
Write-Host ("GitHub 반영 유예 기간 내: {0} (설정: {1}시간)" -f $workshopGracePeriod, $workshopGitHubGracePeriodHours) -ForegroundColor Cyan
Write-Host ("기타/판정 불가: {0}" -f $workshopOther) -ForegroundColor $(if ($workshopOther -gt 0) { "Yellow" } else { "Green" })
Write-Host "미커밋 변경 검사에서 제외: .gitattributes, .gitignore, README, CHANGELOG, AI_WORK_GUIDE, Build/검사 스크립트, Source, bin/obj 등"
Write-Host "시간 비교는 업로드 가능성을 표시하는 참고 정보이며, 실제 Workshop 파일 바이트의 동일성을 증명하지 않습니다."
Write-Host ""
# Project/template validation runs separately and does not control whether Git was checked.
# Build.bat and dotnet build are never executed. Only static text/XML inspection is performed.

function Test-PathInsideRoot([string]$Path, [string]$Root) {
    $fullPath = [System.IO.Path]::GetFullPath($Path).TrimEnd('\') + '\'
    $fullRoot = [System.IO.Path]::GetFullPath($Root).TrimEnd('\') + '\'
    return $fullPath.StartsWith($fullRoot, [System.StringComparison]::OrdinalIgnoreCase)
}

function Expand-BatchVariables([string]$Value, [hashtable]$Variables, [string]$BatchDirectory) {
    $result = $Value
    $directoryWithSlash = $BatchDirectory.TrimEnd('\') + '\'
    for ($pass = 0; $pass -lt 10; $pass++) {
        $before = $result
        $result = [regex]::Replace($result, '%~dp0', [System.Text.RegularExpressions.MatchEvaluator]{
            param($match)
            return $directoryWithSlash
        }, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        $evaluator = [System.Text.RegularExpressions.MatchEvaluator]{
            param($match)
            $name = $match.Groups[1].Value
            if ($Variables.ContainsKey($name)) { return [string]$Variables[$name] }
            $environmentValue = [Environment]::GetEnvironmentVariable($name)
            if (-not [string]::IsNullOrWhiteSpace($environmentValue)) { return $environmentValue }
            return $match.Value
        }
        $result = [regex]::Replace($result, '%([A-Za-z_][A-Za-z0-9_]*)%', $evaluator)
        if ($result -eq $before) { break }
    }
    return $result
}

function Resolve-BatchPath([string]$PathText, [string]$BatchDirectory, [string]$ModRoot) {
    $candidate = $PathText.Trim().Trim('"')
    if ([string]::IsNullOrWhiteSpace($candidate) -or $candidate.Contains('%')) { return $null }
    try {
        if ([System.IO.Path]::IsPathRooted($candidate)) {
            return [System.IO.Path]::GetFullPath($candidate)
        }
        $fromScript = [System.IO.Path]::GetFullPath((Join-Path $BatchDirectory $candidate))
        if (Test-Path -LiteralPath $fromScript -PathType Leaf) { return $fromScript }
        $fromRoot = [System.IO.Path]::GetFullPath((Join-Path $ModRoot $candidate))
        if (Test-Path -LiteralPath $fromRoot -PathType Leaf) { return $fromRoot }
        return $fromScript
    }
    catch { return $null }
}

function Read-BuildScript([string]$BatchPath, [string]$ModRoot, [hashtable]$InheritedVariables, [int]$Depth) {
    if ($Depth -gt 8) {
        $script:BuildScriptDiagnostics.Add("하위 Build.bat 호출 깊이가 8단계를 초과함: $BatchPath")
        return
    }
    try { $fullBatchPath = [System.IO.Path]::GetFullPath($BatchPath) }
    catch {
        $script:BuildScriptDiagnostics.Add("Build.bat 경로를 해석할 수 없음: $BatchPath")
        return
    }
    if ($script:VisitedBuildScripts.ContainsKey($fullBatchPath)) { return }
    $script:VisitedBuildScripts[$fullBatchPath] = $true
    if (-not (Test-Path -LiteralPath $fullBatchPath -PathType Leaf)) {
        $script:BuildScriptDiagnostics.Add("호출된 하위 Build.bat 파일이 없음: $fullBatchPath")
        return
    }

    $batchDirectory = Split-Path -Parent $fullBatchPath
    $variables = @{}
    if ($null -ne $InheritedVariables) {
        foreach ($key in $InheritedVariables.Keys) { $variables[$key] = $InheritedVariables[$key] }
    }

    $rawText = Get-Content -LiteralPath $fullBatchPath -Raw
    $sourceLines = [regex]::Split($rawText, "\r?\n")
    $logicalLines = New-Object System.Collections.Generic.List[string]
    $pendingLine = ""
    foreach ($sourceLine in $sourceLines) {
        $trimmedLine = $sourceLine.TrimEnd()
        if ($trimmedLine.EndsWith('^')) {
            $pendingLine += $trimmedLine.Substring(0, $trimmedLine.Length - 1) + " "
        }
        else {
            $logicalLines.Add($pendingLine + $sourceLine)
            $pendingLine = ""
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($pendingLine)) { $logicalLines.Add($pendingLine) }

    foreach ($line in $logicalLines) {
        $trimmed = $line.Trim()
        if ($trimmed -match '^(?i:rem)(?:\s|$)' -or $trimmed.StartsWith('::')) { continue }

        $setMatch = [regex]::Match($line, '^\s*@?set\s+"(?<name>[^=]+)=(?<value>.*)"\s*$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        if (-not $setMatch.Success) {
            $setMatch = [regex]::Match($line, '^\s*@?set\s+(?<name>[^=]+)=(?<value>.*)$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        }
        if ($setMatch.Success) {
            $name = $setMatch.Groups["name"].Value.Trim()
            $variables[$name] = Expand-BatchVariables $setMatch.Groups["value"].Value $variables $batchDirectory
            continue
        }

        $expandedLine = Expand-BatchVariables $line $variables $batchDirectory
        $callMatches = [regex]::Matches($expandedLine, '(?i)\bcall\s+(?:"(?<quoted>[^"]+\.bat)"|(?<plain>[^&\s]+\.bat))')
        foreach ($callMatch in $callMatches) {
            $childText = if ($callMatch.Groups["quoted"].Success) { $callMatch.Groups["quoted"].Value } else { $callMatch.Groups["plain"].Value }
            $childPath = Resolve-BatchPath $childText $batchDirectory $ModRoot
            if ($null -eq $childPath -or -not (Test-Path -LiteralPath $childPath -PathType Leaf)) {
                $script:BuildScriptDiagnostics.Add("호출된 하위 Build.bat 경로를 확인할 수 없음: $childText")
            }
            else {
                Read-BuildScript $childPath $ModRoot $variables ($Depth + 1)
            }
        }

        $buildMatch = [regex]::Match($expandedLine, '(?i)\bdotnet\s+build\s+(?<rest>.+)$')
        if (-not $buildMatch.Success) { continue }
        $rest = $buildMatch.Groups["rest"].Value.Trim()
        $projectMatch = [regex]::Match(
            $rest,
            '^(?:"(?<quoted>[^"]+\.csproj)"|(?<plain>[^\s"]+\.csproj))(?<arguments>.*)$',
            [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
        )
        if (-not $projectMatch.Success) {
            $script:BuildScriptDiagnostics.Add("dotnet build 명령에 명시적인 .csproj 경로가 없음: $fullBatchPath")
            continue
        }

        $projectText = if ($projectMatch.Groups["quoted"].Success) { $projectMatch.Groups["quoted"].Value } else { $projectMatch.Groups["plain"].Value }
        $arguments = $projectMatch.Groups["arguments"].Value
        $projectPath = Resolve-BatchPath $projectText $batchDirectory $ModRoot
        $isRelease = Test-Contains $arguments '(^|\s)(--configuration\s+|-c\s+)(?:"?Release"?)(?=\s|$)'

        $script:BuildCommands.Add([pscustomobject]@{
            ScriptPath = $fullBatchPath
            ProjectText = $projectText
            ProjectPath = $projectPath
            Arguments = $arguments
            IsRelease = $isRelease
        })
    }
}

function Expand-MSBuildValue([string]$Value, [hashtable]$Properties, [string]$ProjectDirectory) {
    $result = $Value.Trim().Trim('"')
    $projectDirectoryWithSlash = $ProjectDirectory.TrimEnd('\') + '\'
    $result = [regex]::Replace($result, '\$\((?i:MSBuildProjectDirectory)\)', [System.Text.RegularExpressions.MatchEvaluator]{ param($match) return $ProjectDirectory })
    $result = [regex]::Replace($result, '\$\((?i:MSBuildThisFileDirectory)\)', [System.Text.RegularExpressions.MatchEvaluator]{ param($match) return $projectDirectoryWithSlash })

    for ($pass = 0; $pass -lt 10; $pass++) {
        $before = $result
        $evaluator = [System.Text.RegularExpressions.MatchEvaluator]{
            param($match)
            $name = $match.Groups[1].Value
            if ($Properties.ContainsKey($name)) { return [string]$Properties[$name] }
            return $match.Value
        }
        $result = [regex]::Replace($result, '\$\(([A-Za-z_][A-Za-z0-9_]*)\)', $evaluator)
        if ($result -eq $before) { break }
    }
    return $result
}

function Test-ProjectConfiguration([string]$ProjectPath, [string]$BuildArguments, [string]$AllBuildText, [System.Collections.Generic.List[string]]$Reasons) {
    $projectText = Get-Content -LiteralPath $ProjectPath -Raw
    $projectDirectory = Split-Path -Parent $ProjectPath
    $xml = New-Object System.Xml.XmlDocument
    try { $xml.Load($ProjectPath) }
    catch {
        $Reasons.Add("프로젝트 XML을 읽을 수 없음: $ProjectPath")
        return
    }

    $properties = @{}
    $properties["MSBuildProjectDirectory"] = $projectDirectory
    $properties["MSBuildThisFileDirectory"] = $projectDirectory.TrimEnd('\') + '\'
    foreach ($propertyNode in $xml.SelectNodes("//*[local-name()='PropertyGroup']/*")) {
        $properties[$propertyNode.LocalName] = $propertyNode.InnerText.Trim()
    }

    $overrideMatches = [regex]::Matches($BuildArguments, '(?i)(?:/p:|-p:)(?<name>[A-Za-z_][A-Za-z0-9_]*)=(?:"(?<quoted>[^"]+)"|(?<plain>[^\s]+))')
    foreach ($overrideMatch in $overrideMatches) {
        $value = if ($overrideMatch.Groups["quoted"].Success) { $overrideMatch.Groups["quoted"].Value } else { $overrideMatch.Groups["plain"].Value }
        $properties[$overrideMatch.Groups["name"].Value] = $value
    }
    $configurationMatch = [regex]::Match($BuildArguments, '(?i)(?:--configuration\s+|-c\s+)(?:"(?<quoted>[^"]+)"|(?<plain>[^\s]+))')
    if ($configurationMatch.Success) {
        $properties["Configuration"] = if ($configurationMatch.Groups["quoted"].Success) { $configurationMatch.Groups["quoted"].Value } else { $configurationMatch.Groups["plain"].Value }
    }

    $targetFrameworks = New-Object System.Collections.Generic.List[string]
    foreach ($node in $xml.SelectNodes("//*[local-name()='TargetFramework' or local-name()='TargetFrameworks']")) {
        foreach ($framework in ($node.InnerText -split ';')) {
            if (-not [string]::IsNullOrWhiteSpace($framework)) { $targetFrameworks.Add($framework.Trim()) }
        }
    }
    if ($targetFrameworks.Count -eq 0) {
        $legacyFramework = $xml.SelectSingleNode("//*[local-name()='TargetFrameworkVersion']")
        if ($null -ne $legacyFramework) { $targetFrameworks.Add($legacyFramework.InnerText.Trim()) }
    }
    if ($targetFrameworks.Count -eq 0) {
        $Reasons.Add("TargetFramework 또는 TargetFrameworkVersion이 없음")
    }
    elseif (-not ($targetFrameworks | Where-Object { $_ -match '^net10\.0(?:[-;]|$)' })) {
        $Reasons.Add("대상 프레임워크가 net10.0이 아님: $($targetFrameworks -join ', ')")
    }

    $outputNodes = @($xml.SelectNodes("//*[local-name()='OutputPath' or local-name()='OutDir']"))
    $hasAssembliesOutput = $false
    foreach ($outputNode in $outputNodes) {
        $expandedOutput = Expand-MSBuildValue $outputNode.InnerText $properties $projectDirectory
        $normalizedOutput = $expandedOutput.Replace('/', '\').TrimEnd('\')
        if ($normalizedOutput -match '(?i)(^|\\)Assemblies$') {
            $hasAssembliesOutput = $true
            break
        }
    }
    if (-not $hasAssembliesOutput) {
        $Reasons.Add("출력 경로가 Assemblies 또는 버전별 Assemblies 폴더를 가리키지 않음")
    }

    if (($targetFrameworks | Where-Object { $_ -match '^net10\.0(?:[-;]|$)' }) -and
        -not (Test-Contains $projectText '<AppendTargetFrameworkToOutputPath>\s*false\s*</AppendTargetFrameworkToOutputPath>')) {
        $Reasons.Add("net10.0 프로젝트의 AppendTargetFrameworkToOutputPath=false 누락")
    }

    $gameAssemblyHintFound = $false
    foreach ($referenceNode in $xml.SelectNodes("//*[local-name()='Reference']")) {
        foreach ($hintNode in $referenceNode.SelectNodes("./*[local-name()='HintPath']")) {
            $hintValue = Expand-MSBuildValue $hintNode.InnerText $properties $projectDirectory
            if ($hintValue -match '(?i)(^|[\\/])Assembly-CSharp\.dll$') { $gameAssemblyHintFound = $true }
        }
    }
    if (-not $gameAssemblyHintFound) { $Reasons.Add("Assembly-CSharp.dll 참조의 HintPath를 찾을 수 없음") }

    $harmonyReferenceFound = $false
    foreach ($referenceNode in $xml.SelectNodes("//*[local-name()='Reference']")) {
        if ($referenceNode.GetAttribute("Include") -match '(?i)0Harmony|Harmony') {
            $harmonyReferenceFound = $true
            break
        }
    }
    if ($harmonyReferenceFound -and
        -not (Test-Contains ($projectText + [Environment]::NewLine + $AllBuildText) '2009463077[\\/]+1\.7[\\/]+Assemblies[\\/]+0Harmony\.dll')) {
        $Reasons.Add("Harmony 참조가 Harmony 3.0 / RimWorld 1.7의 0Harmony.dll 경로를 지정하지 않음")
    }

    if (Test-Contains ($projectText + [Environment]::NewLine + $AllBuildText) 'RimWorldWin64_Data[\\/]+Managed|UnityEngine\.CoreModule\.dll') {
        $Reasons.Add("금지된 Managed 경로 또는 UnityEngine.CoreModule.dll 참조 발견")
    }
    if (Test-Contains ($projectText + [Environment]::NewLine + $AllBuildText) '(?<![A-Za-z0-9_%])[A-Za-z]:\\') {
        $Reasons.Add("프로젝트 또는 Build.bat에 드라이브 문자 절대경로 하드코딩 의심")
    }
}

function Get-ProjectBuildStatus([string]$ProjectPath, [string]$BuildArguments, [string]$ModRoot) {
    try {
        $projectDirectory = Split-Path -Parent $ProjectPath
        $xml = New-Object System.Xml.XmlDocument
        $xml.Load($ProjectPath)
        $properties = @{
            MSBuildProjectDirectory = $projectDirectory
            MSBuildThisFileDirectory = ($projectDirectory.TrimEnd('\') + '\')
            Configuration = "Release"
            Platform = "AnyCPU"
        }

        $tfm = $xml.SelectSingleNode("//*[local-name()='TargetFramework']")
        if ($null -eq $tfm) { $tfm = $xml.SelectSingleNode("//*[local-name()='TargetFrameworks']") }
        if ($null -ne $tfm) { $properties["TargetFramework"] = ($tfm.InnerText -split ';')[0].Trim() }
        $properties["ProjectDir"] = $projectDirectory.TrimEnd('\') + '\'
        $properties["MSBuildProjectName"] = [System.IO.Path]::GetFileNameWithoutExtension($ProjectPath)

        foreach ($group in $xml.SelectNodes("/*[local-name()='Project']/*[local-name()='PropertyGroup']")) {
            $condition = $group.GetAttribute("Condition")
            if ($condition -match '(?i)Debug') { continue }
            foreach ($node in $group.ChildNodes) {
                if ($node.NodeType -ne [System.Xml.XmlNodeType]::Element) { continue }
                if ($node.GetAttribute("Condition") -match '(?i)Debug') { continue }
                $properties[$node.LocalName] = $node.InnerText.Trim()
            }
        }

        $propertyMatches = [regex]::Matches($BuildArguments, '(?i)(?:/p:|-p:)(?<name>[A-Za-z_][A-Za-z0-9_]*)=(?:"(?<q>[^"]+)"|(?<v>[^\s]+))')
        $commandLineOutDir = $null
        foreach ($match in $propertyMatches) {
            $value = if ($match.Groups["q"].Success) { $match.Groups["q"].Value } else { $match.Groups["v"].Value }
            $properties[$match.Groups["name"].Value] = $value
            if ($match.Groups["name"].Value -ieq "OutDir") { $commandLineOutDir = $value }
        }

        $configMatch = [regex]::Match($BuildArguments, '(?i)(?:--configuration\s+|-c\s+)(?:"(?<q>[^"]+)"|(?<v>[^\s]+))')
        if ($configMatch.Success) {
            $properties["Configuration"] = if ($configMatch.Groups["q"].Success) { $configMatch.Groups["q"].Value } else { $configMatch.Groups["v"].Value }
        }

        $assemblyName = [System.IO.Path]::GetFileNameWithoutExtension($ProjectPath)
        if ($properties.ContainsKey("AssemblyName") -and $properties["AssemblyName"]) {
            $assemblyName = Expand-MSBuildValue ([string]$properties["AssemblyName"]) $properties $projectDirectory
        }
        if ($assemblyName.Contains('$(')) {
            return [pscustomobject]@{ Status = "BUILD STATUS UNKNOWN"; Detail = "AssemblyName 변수를 해석할 수 없음" }
        }

        $outputValue = $null
        $outputBase = $projectDirectory
        if ($commandLineOutDir) {
            $outputValue = $commandLineOutDir
            $outputBase = $ModRoot
        }
        elseif ($properties.ContainsKey("OutDir") -and $properties["OutDir"]) {
            $outputValue = [string]$properties["OutDir"]
        }
        elseif ($properties.ContainsKey("OutputPath")) {
            $outputValue = [string]$properties["OutputPath"]
        }
        elseif ($properties.ContainsKey("BaseOutputPath")) {
            $outputValue = Join-Path ([string]$properties["BaseOutputPath"]) ([string]$properties["Configuration"])
        }
        if ([string]::IsNullOrWhiteSpace($outputValue)) {
            return [pscustomobject]@{ Status = "BUILD STATUS UNKNOWN"; Detail = "Release OutputPath를 찾을 수 없음" }
        }

        $outputValue = Expand-MSBuildValue $outputValue $properties $projectDirectory
        if ($outputValue.Contains('$(') -or $outputValue.Contains('%')) {
            return [pscustomobject]@{ Status = "BUILD STATUS UNKNOWN"; Detail = "출력 경로 변수를 해석할 수 없음: $outputValue" }
        }
        if ([System.IO.Path]::IsPathRooted($outputValue)) {
            $outputDirectory = [System.IO.Path]::GetFullPath($outputValue)
        }
        else {
            $outputDirectory = [System.IO.Path]::GetFullPath((Join-Path $outputBase $outputValue))
        }

        if ($properties.ContainsKey("TargetFramework") -and
            -not (Test-Contains (Get-Content -LiteralPath $ProjectPath -Raw) '<AppendTargetFrameworkToOutputPath>\s*false\s*</AppendTargetFrameworkToOutputPath>')) {
            $frameworkSuffix = [string]$properties["TargetFramework"]
            if (-not $outputDirectory.TrimEnd('\').EndsWith('\' + $frameworkSuffix, [System.StringComparison]::OrdinalIgnoreCase)) {
                $outputDirectory = Join-Path $outputDirectory $frameworkSuffix
            }
        }

        $dllPath = Join-Path $outputDirectory ($assemblyName + ".dll")
        if (-not (Test-Path -LiteralPath $dllPath -PathType Leaf)) {
            $displayPath = $dllPath
            if (Test-PathInsideRoot $dllPath $ModRoot) {
                $displayPath = $dllPath.Substring($ModRoot.TrimEnd('\').Length).TrimStart('\')
            }
            return [pscustomobject]@{ Status = "BUILD REQUIRED"; Detail = "빌드 DLL이 없음: $displayPath" }
        }

        $inputFiles = @{}
        $files = Get-ChildItem -LiteralPath $projectDirectory -File -Recurse -ErrorAction SilentlyContinue |
            Where-Object {
                $_.FullName -notmatch '[\\/](\.git|bin|obj|packages|node_modules)[\\/]' -and
                $_.Extension -match '^(?i:\.cs|\.csproj|\.props|\.targets|\.resx)$'
            }
        foreach ($file in $files) { $inputFiles[$file.FullName.ToLowerInvariant()] = $file }

        foreach ($compileNode in $xml.SelectNodes("//*[local-name()='Compile'][@Include]")) {
            $linkedInclude = Expand-MSBuildValue $compileNode.GetAttribute("Include") $properties $projectDirectory
            if ($linkedInclude.Contains('$(') -or $linkedInclude.IndexOfAny([char[]]@('*', '?')) -ge 0) { continue }
            $linkedPath = [System.IO.Path]::GetFullPath((Join-Path $projectDirectory $linkedInclude))
            if (Test-Path -LiteralPath $linkedPath -PathType Leaf) {
                $linkedFile = Get-Item -LiteralPath $linkedPath
                $inputFiles[$linkedFile.FullName.ToLowerInvariant()] = $linkedFile
            }
        }

        $ancestor = Get-Item -LiteralPath $projectDirectory
        while ($null -ne $ancestor) {
            foreach ($name in @("Directory.Build.props", "Directory.Build.targets")) {
                $sharedPath = Join-Path $ancestor.FullName $name
                if (Test-Path -LiteralPath $sharedPath -PathType Leaf) {
                    $sharedFile = Get-Item -LiteralPath $sharedPath
                    $inputFiles[$sharedFile.FullName.ToLowerInvariant()] = $sharedFile
                }
            }
            if ([string]::Equals($ancestor.FullName.TrimEnd('\'), $ModRoot.TrimEnd('\'), [System.StringComparison]::OrdinalIgnoreCase)) { break }
            $ancestor = $ancestor.Parent
        }

        $newestInput = $null
        foreach ($file in $inputFiles.Values) {
            if ($null -eq $newestInput -or $file.LastWriteTimeUtc -gt $newestInput.LastWriteTimeUtc) {
                $newestInput = $file
            }
        }
        if ($null -eq $newestInput) {
            return [pscustomobject]@{ Status = "BUILD STATUS UNKNOWN"; Detail = "비교할 프로젝트 입력 파일이 없음" }
        }

        $dllFile = Get-Item -LiteralPath $dllPath
        if ($newestInput.LastWriteTimeUtc -gt $dllFile.LastWriteTimeUtc) {
            $newestPath = $newestInput.FullName
            if (Test-PathInsideRoot $newestPath $ModRoot) {
                $newestPath = $newestPath.Substring($ModRoot.TrimEnd('\').Length).TrimStart('\')
            }
            return [pscustomobject]@{ Status = "BUILD REQUIRED"; Detail = "DLL보다 최근에 수정된 파일: $newestPath" }
        }
        return [pscustomobject]@{ Status = "BUILD UP TO DATE"; Detail = "DLL이 확인 대상 소스보다 최신임" }
    }
    catch {
        $message = $_.Exception.Message
        if ($message.Length -gt 160) { $message = $message.Substring(0, 160) }
        return [pscustomobject]@{ Status = "BUILD STATUS UNKNOWN"; Detail = "상태 확인 오류: $message" }
    }
}

$notApplicable = 0
$checkFailed = 0

foreach ($folder in $modFolders) {
    $root = $folder.FullName
    $buildBat = Join-Path $root "Build.bat"
    $aboutXml = Join-Path $root "About\About.xml"
    $aboutFolder = Join-Path $root "About"

    $projectFiles = @(
        Get-ChildItem -LiteralPath $root -Filter "*.csproj" -File -Recurse -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch '[\\/](\.git|bin|obj|packages|node_modules)[\\/]' } |
        Sort-Object FullName
    )

    # XML-only mods, tools, and code-only libraries are not C# mod build targets.
    if ($projectFiles.Count -eq 0) {
        $notApplicable++
        continue
    }

    $hasVersionedAssemblies = (Test-Path -LiteralPath (Join-Path $root "1.7\Assemblies") -PathType Container) -or
                              (Test-Path -LiteralPath (Join-Path $root "1.6\Assemblies") -PathType Container)
    $looksLikeModPackage = (Test-Path -LiteralPath $aboutFolder -PathType Container) -or
                           (Test-Path -LiteralPath (Join-Path $root "Assemblies") -PathType Container) -or
                           $hasVersionedAssemblies
    if (-not $looksLikeModPackage) {
        $notApplicable++
        continue
    }

    $reasons = New-Object System.Collections.Generic.List[string]
    if (-not (Test-Path -LiteralPath $aboutXml -PathType Leaf)) { $reasons.Add("About\About.xml 없음") }
    if (-not (Test-Path -LiteralPath $buildBat -PathType Leaf)) { $reasons.Add("루트 Build.bat 없음") }

    $script:BuildCommands = New-Object System.Collections.Generic.List[object]
    $script:BuildScriptDiagnostics = New-Object System.Collections.Generic.List[string]
    $script:VisitedBuildScripts = @{}
    if (Test-Path -LiteralPath $buildBat -PathType Leaf) { Read-BuildScript $buildBat $root @{} 0 }

    foreach ($diagnostic in $script:BuildScriptDiagnostics) { $reasons.Add($diagnostic) }
    if ($script:BuildCommands.Count -eq 0) {
        $reasons.Add("루트 Build.bat 또는 호출된 하위 스크립트에서 dotnet build .csproj 명령을 찾을 수 없음")
    }

    $allBuildText = ""
    if (Test-Path -LiteralPath $buildBat -PathType Leaf) { $allBuildText = Get-Content -LiteralPath $buildBat -Raw }

    $projectRecords = New-Object System.Collections.Generic.List[object]
    $seenProjects = @{}
    foreach ($command in $script:BuildCommands) {
        $allBuildText += [Environment]::NewLine + (Get-Content -LiteralPath $command.ScriptPath -Raw)
        if (-not $command.IsRelease) { $reasons.Add("dotnet build 명령에 Release 구성이 없음: $($command.ScriptPath)") }
        if ($null -eq $command.ProjectPath) {
            $reasons.Add("프로젝트 경로를 변수에서 해석할 수 없음: $($command.ProjectText)")
            continue
        }
        if (-not (Test-PathInsideRoot $command.ProjectPath $root)) {
            $reasons.Add("프로젝트 경로가 모드 폴더 바깥을 가리킴: $($command.ProjectText)")
            continue
        }
        if (-not (Test-Path -LiteralPath $command.ProjectPath -PathType Leaf)) {
            $relativeMissing = $command.ProjectPath.Substring($root.TrimEnd('\').Length).TrimStart('\')
            $reasons.Add("Build.bat에 지정된 프로젝트 파일이 없음: $relativeMissing")
            continue
        }
        if (-not $seenProjects.ContainsKey($command.ProjectPath)) {
            $seenProjects[$command.ProjectPath] = $true
            $projectRecords.Add([pscustomobject]@{ Path = $command.ProjectPath; Arguments = $command.Arguments })
        }
    }

    if ($projectRecords.Count -eq 0 -and $projectFiles.Count -gt 0) {
        $reasons.Add("저장소 안에 C# 프로젝트는 있지만 Build.bat에서 유효한 프로젝트를 지정하지 않음")
    }
    foreach ($projectRecord in $projectRecords) {
        Test-ProjectConfiguration $projectRecord.Path $projectRecord.Arguments $allBuildText $reasons
        $status = Get-ProjectBuildStatus $projectRecord.Path $projectRecord.Arguments $root
        $buildStatuses.Add([pscustomobject]@{
            ModName = $folder.Name
            ProjectName = Split-Path -Leaf $projectRecord.Path
            Status = $status.Status
            Detail = $status.Detail
        })
        switch ($status.Status) {
            "BUILD REQUIRED" { $buildRequired++ }
            "BUILD UP TO DATE" { $buildUpToDate++ }
            default { $buildStatusUnknown++ }
        }
    }

    if ($reasons.Count -eq 0) {
        $eligible.Add([pscustomobject]@{ Name = $folder.Name; Root = $root; Projects = $projectRecords })
    }
    else {
        $checkFailed++
        $skipped.Add([pscustomobject]@{ Name = $folder.Name; Reason = (($reasons | Select-Object -Unique) -join "; ") })
    }
}

Write-Host ("검사 통과: {0}개 / 확인 필요: {1}개 / 비대상: {2}개" -f $eligible.Count, $checkFailed, $notApplicable) -ForegroundColor Cyan
Write-Host ""
foreach ($item in $eligible) {
    $projectNames = @($item.Projects | ForEach-Object { Split-Path -Leaf $_.Path })
    Write-Host ("PROJECT PASS: {0} - {1}" -f $item.Name, ($projectNames -join ", ")) -ForegroundColor Green
    $checkPassed++
}

Write-Host ""
Write-Host "====================== 결과 요약 ======================" -ForegroundColor Cyan
Write-Host ("프로젝트 설정 확인 통과: {0}" -f $checkPassed) -ForegroundColor Green
Write-Host ("프로젝트 확인 필요: {0}" -f $checkFailed) -ForegroundColor $(if ($checkFailed -gt 0) { "Yellow" } else { "Green" })
Write-Host ("프로젝트 검사 비대상: {0}" -f $notApplicable) -ForegroundColor DarkGray
Write-Host ""
Write-Host ("BUILD REQUIRED (빌드 필요): {0}" -f $buildRequired) -ForegroundColor $(if ($buildRequired -gt 0) { "Yellow" } else { "Green" })
Write-Host ("BUILD UP TO DATE (최신 빌드): {0}" -f $buildUpToDate) -ForegroundColor Green
Write-Host ("BUILD STATUS UNKNOWN (판별 불가): {0}" -f $buildStatusUnknown) -ForegroundColor $(if ($buildStatusUnknown -gt 0) { "Yellow" } else { "Green" })

if ($buildStatuses.Count -gt 0) {
    Write-Host ""
    Write-Host "====================== 빌드 상태 확인 ======================" -ForegroundColor Cyan
    foreach ($status in $buildStatuses) {
        $statusLine = "{0}: {1} / {2} - {3}" -f $status.Status, $status.ModName, $status.ProjectName, $status.Detail
        if ($status.Status -eq "BUILD REQUIRED") {
            Write-Host $statusLine -ForegroundColor Yellow
        }
        elseif ($status.Status -eq "BUILD UP TO DATE") {
            Write-Host $statusLine -ForegroundColor Green
        }
        else {
            Write-Host $statusLine -ForegroundColor DarkYellow
        }
    }
}
Write-Host ("Git 검사 폴더: {0}" -f $gitCheckedFolders) -ForegroundColor Cyan
Write-Host ("Git 원격 비교 성공: {0}" -f $gitCheckPassed) -ForegroundColor Green
Write-Host ("당겨올 커밋 있음: {0}" -f $pullAvailable) -ForegroundColor $(if ($pullAvailable -gt 0) { "Yellow" } else { "Green" })
Write-Host ("Git 확인 불가: {0}" -f $gitCheckFailed) -ForegroundColor $(if ($gitCheckFailed -gt 0) { "Yellow" } else { "Green" })

if ($skipped.Count -gt 0) {
    Write-Host ""
    Write-Host "프로젝트 확인 필요 목록:" -ForegroundColor Yellow
    foreach ($item in $skipped) {
        Write-Host (" - {0}: {1}" -f $item.Name, $item.Reason) -ForegroundColor DarkYellow
    }
}
Write-Host ""
exit 0
