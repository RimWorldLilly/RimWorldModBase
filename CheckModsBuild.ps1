# Encoding: UTF-8 with BOM is required for Windows PowerShell 5.1 Korean text.
param(
    [Parameter(Mandatory = $true)]
    [string]$ModsRoot
)

$ErrorActionPreference = "Stop"
$ModsRoot = [System.IO.Path]::GetFullPath($ModsRoot)

if (-not (Test-Path -LiteralPath $ModsRoot -PathType Container)) {
    Write-Host "ERROR: Mods folder not found: $ModsRoot" -ForegroundColor Red
    exit 2
}

Write-Host "============================================================" -ForegroundColor Cyan
Write-Host " RimWorld 1.7 - Lilly template project checker" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "Mods folder: $ModsRoot"
Write-Host ""
Write-Host "Only project files and Build.bat settings are inspected."
Write-Host "Build.bat and dotnet build are never executed by this checker."
Write-Host ""

$eligible = New-Object System.Collections.Generic.List[object]
$skipped = New-Object System.Collections.Generic.List[object]
$checkPassed = 0
$gitCheckPassed = 0
$gitCheckFailed = 0
$pullAvailable = 0

function Test-Contains([string]$Text, [string]$Pattern) {
    return [regex]::IsMatch($Text, $Pattern, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
}

function Test-GitPullStatus([string]$ModRoot) {
    # Fetch updates remote-tracking metadata only. Never pull, merge, rebase, or reset.
    try {
        if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
            return [pscustomobject]@{ Success = $false; Behind = 0; Message = "Git이 설치되어 있지 않거나 PATH에 없음" }
        }
        & git -C $ModRoot rev-parse --is-inside-work-tree *> $null
        if ($LASTEXITCODE -ne 0) { return [pscustomobject]@{ Success = $false; Behind = 0; Message = "폴더가 Git 저장소가 아님 (ZIP/일반 폴더는 비교 불가)" } }
        $branch = (& git -C $ModRoot symbolic-ref --quiet --short HEAD 2>$null)
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace(($branch -join ""))) { return [pscustomobject]@{ Success = $false; Behind = 0; Message = "현재 브랜치를 확인할 수 없음 (detached HEAD)" } }
        $branch = ($branch | Select-Object -First 1).Trim()
        $remoteUrl = (& git -C $ModRoot remote get-url origin 2>$null)
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace(($remoteUrl -join ""))) { return [pscustomobject]@{ Success = $false; Behind = 0; Message = "origin 원격 저장소가 설정되지 않음" } }
        & git -C $ModRoot fetch --quiet origin
        if ($LASTEXITCODE -ne 0) { return [pscustomobject]@{ Success = $false; Behind = 0; Message = "git fetch 실패 (네트워크/인증/원격 저장소 확인 필요)" } }
        $upstream = (& git -C $ModRoot rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>$null)
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace(($upstream -join ""))) {
            $fallback = "origin/$branch"
            & git -C $ModRoot show-ref --verify --quiet "refs/remotes/$fallback"
            if ($LASTEXITCODE -ne 0) { return [pscustomobject]@{ Success = $false; Behind = 0; Message = "추적 브랜치가 없음. 로컬 브랜치의 upstream을 설정해야 함" } }
            $upstream = $fallback
        } else { $upstream = ($upstream | Select-Object -First 1).Trim() }
        $counts = (& git -C $ModRoot rev-list --left-right --count "HEAD...$upstream" 2>$null)
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace(($counts -join ""))) { return [pscustomobject]@{ Success = $false; Behind = 0; Message = "로컬/원격 커밋 차이를 계산할 수 없음" } }
        $parts = (($counts | Select-Object -First 1).Trim() -split '\s+')
        if ($parts.Count -lt 2) { return [pscustomobject]@{ Success = $false; Behind = 0; Message = "Git 커밋 비교 결과 형식이 올바르지 않음" } }
        $ahead = [int]$parts[0]; $behind = [int]$parts[1]
        if ($behind -gt 0) { return [pscustomobject]@{ Success = $true; Behind = $behind; Message = "$upstream 기준 $behind개 커밋을 당겨올 수 있음 (로컬 전용 커밋: $ahead개)" } }
        if ($ahead -gt 0) { return [pscustomobject]@{ Success = $true; Behind = 0; Message = "당겨올 변경 없음 (로컬 전용 커밋: $ahead개)" } }
        return [pscustomobject]@{ Success = $true; Behind = 0; Message = "최신 상태: 당겨올 변경 없음" }
    } catch {
        $detail = $_.Exception.Message
        if ($detail.Length -gt 220) { $detail = $detail.Substring(0, 220) }
        return [pscustomobject]@{ Success = $false; Behind = 0; Message = "Git 확인 실패: $detail" }
    }
}

$modFolders = Get-ChildItem -LiteralPath $ModsRoot -Directory | Sort-Object Name

foreach ($folder in $modFolders) {
    $root = $folder.FullName
    $project = $null
    $buildBat = Join-Path $root "Build.bat"
    $aboutXml = Join-Path $root "About\About.xml"
    $assemblies = Join-Path $root "Assemblies"
    $reasons = New-Object System.Collections.Generic.List[string]
    $batText = $null

    # Required layout. Resolve the project filename from the explicit dotnet build target in Build.bat.
    if (-not (Test-Path -LiteralPath $buildBat -PathType Leaf)) { $reasons.Add("루트 Build.bat 없음") }
    if (-not (Test-Path -LiteralPath $aboutXml -PathType Leaf)) { $reasons.Add("About\About.xml 없음") }
    if (-not (Test-Path -LiteralPath $assemblies -PathType Container)) { $reasons.Add("Assemblies 폴더 없음") }

    if (Test-Path -LiteralPath $buildBat -PathType Leaf) {
        $batText = Get-Content -LiteralPath $buildBat -Raw
        $buildCommand = [regex]::Match(
            $batText,
            '(?im)^\s*(?:call\s+)?dotnet\s+build\s+(?<project>"[^"]+\.csproj"|[^\s]+\.csproj)(?<arguments>[^\r\n]*)'
        )

        if (-not $buildCommand.Success) {
            $reasons.Add("Build.bat의 dotnet build 명령에서 .csproj 경로를 찾을 수 없음")
        }
        else {
            $projectRelativePath = $buildCommand.Groups["project"].Value.Trim('"').Replace('/', '\')
            # %~dp0 expands to the directory containing Build.bat and is a valid mod-root-relative reference.
            # Convert it to a mod-root-relative path for file existence/layout checks.
            $modRootPrefix = [regex]::Match($projectRelativePath, '^(?i)%~dp0\\?(?<relative>.+)
            else {
                $project = Join-Path $root $projectRelativePath
                if (-not (Test-Path -LiteralPath $project -PathType Leaf)) {
                    $reasons.Add("Build.bat에 지정된 프로젝트 파일이 없음: $projectRelativePath")
                }
            }

            if (-not (Test-Contains $buildCommand.Groups["arguments"].Value '(--configuration\s+Release|-c\s+Release)')) {
                $reasons.Add("Build.bat의 dotnet build 명령에 Release 구성이 지정되지 않음")
            }
        }
    }

    if ($reasons.Count -eq 0) {
        $projectText = Get-Content -LiteralPath $project -Raw

        # Required RimWorld 1.7 / .NET 10 project settings from README.MD.
        if (-not (Test-Contains $projectText '<TargetFramework>\s*net10\.0\s*</TargetFramework>')) {
            $reasons.Add("TargetFramework가 net10.0이 아님")
        }
        if (-not (Test-Contains $projectText '<OutputPath>\s*\.\.\\Assemblies\\?\s*</OutputPath>')) {
            $reasons.Add("출력 경로가 ..\Assemblies가 아님")
        }
        if (-not (Test-Contains $projectText '<AppendTargetFrameworkToOutputPath>\s*false\s*</AppendTargetFrameworkToOutputPath>')) {
            $reasons.Add("AppendTargetFrameworkToOutputPath=false 누락")
        }
        if (-not (Test-Contains $projectText '<GameRoot[^>]*>[^<]*MSBuildProjectDirectory[^<]*')) {
            $reasons.Add("MSBuildProjectDirectory 기준 GameRoot 설정 없음")
        }
        if (-not (Test-Contains $projectText '<HintPath>\s*\$\(GameRoot\)\\Assembly-CSharp\.dll\s*</HintPath>')) {
            $reasons.Add("게임 루트 Assembly-CSharp.dll 참조 규칙 불일치")
        }
        if (-not (Test-Contains $projectText '<HintPath>\s*\$\(GameRoot\)\\UnityStubs\.dll\s*</HintPath>')) {
            $reasons.Add("게임 루트 UnityStubs.dll 참조 규칙 불일치")
        }
        if (-not (Test-Contains $projectText '<HintPath>\s*\$\(HarmonyPath\)\s*</HintPath>') -or
            -not (Test-Contains $projectText '2009463077\\1\.7\\Assemblies\\0Harmony\.dll')) {
            $reasons.Add("Harmony 3.0 / RimWorld 1.7 참조 규칙 불일치")
        }
        if (Test-Contains $projectText 'RimWorldWin64_Data\\Managed|UnityEngine\.CoreModule\.dll') {
            $reasons.Add("금지된 Managed 경로 또는 UnityEngine.CoreModule 참조 발견")
        }

        $batText = Get-Content -LiteralPath $buildBat -Raw
        if (-not (Test-Contains $batText 'dotnet\s+--list-sdks') -or
            -not (Test-Contains $batText 'findstr\s+/R\s+"\^10\\\."')) {
            $reasons.Add("Build.bat의 .NET SDK 10 확인 누락")
        }
        if (Test-Contains $batText '[A-Za-z]:\\|Users\\[^\\]+\\') {
            $reasons.Add("Build.bat에 개인 PC 절대경로 하드코딩 의심")
        }
        if (Test-Contains $batText '/p:GameRoot\s*=\s*"\.\.|/p:HarmonyPath\s*=\s*"\.\.') {
            $reasons.Add("상대경로 MSBuild 속성 전달 발견")
        }

        if ($reasons.Count -eq 0) {
            $eligible.Add([pscustomobject]@{
                Name = $folder.Name
                Root = $root
                Project = $project
                BuildBat = $buildBat
                AboutXml = $aboutXml
            })
            continue
        }
    }

    $skipped.Add([pscustomobject]@{
        Name = $folder.Name
        Reason = ($reasons -join "; ")
    })
}

Write-Host ("검사 대상: {0}개 / 규칙 불일치 또는 비대상: {1}개" -f $eligible.Count, $skipped.Count) -ForegroundColor Cyan
Write-Host ""

if ($eligible.Count -eq 0) {
    Write-Host "규칙에 맞는 RimWorld 1.7 프로젝트가 없습니다." -ForegroundColor Yellow
}

foreach ($item in $eligible) {
    Write-Host "------------------------------------------------------------" -ForegroundColor DarkGray
    Write-Host ("CHECK: {0}" -f $item.Name) -ForegroundColor Cyan

    $gitCheck = Test-GitPullStatus -ModRoot $item.Root
    if ($gitCheck.Success) {
        if ($gitCheck.Behind -gt 0) {
            Write-Host ("GIT PULL AVAILABLE: {0} - {1}" -f $item.Name, $gitCheck.Message) -ForegroundColor Yellow
            $pullAvailable++
        } else {
            Write-Host ("GIT UP TO DATE: {0} - {1}" -f $item.Name, $gitCheck.Message) -ForegroundColor Green
        }
        $gitCheckPassed++
    } else {
        Write-Host ("GIT CHECK UNAVAILABLE: {0} - {1}" -f $item.Name, $gitCheck.Message) -ForegroundColor Yellow
        $gitCheckFailed++
    }

    Write-Host ("PASS: 프로젝트 파일 및 빌드 설정 확인 - {0}" -f $item.Project) -ForegroundColor Green
    $checkPassed++
}

Write-Host ""
Write-Host "====================== 결과 요약 ======================" -ForegroundColor Cyan
Write-Host ("프로젝트 설정 확인 통과: {0}" -f $checkPassed) -ForegroundColor Green
Write-Host ("Git 원격 비교 성공: {0}" -f $gitCheckPassed) -ForegroundColor Green
Write-Host ("당겨올 커밋 있음: {0}" -f $pullAvailable) -ForegroundColor $(if ($pullAvailable -gt 0) { "Yellow" } else { "Green" })
Write-Host ("Git 확인 불가: {0}" -f $gitCheckFailed) -ForegroundColor $(if ($gitCheckFailed -gt 0) { "Yellow" } else { "Green" })
Write-Host ("검사 제외: {0}" -f $skipped.Count) -ForegroundColor Yellow

if ($skipped.Count -gt 0) {
    Write-Host ""
    Write-Host "검사 제외된 폴더 (템플릿 규칙과 일치하지 않음):" -ForegroundColor Yellow
    foreach ($item in $skipped) {
        Write-Host (" - {0}: {1}" -f $item.Name, $item.Reason) -ForegroundColor DarkYellow
    }
}

Write-Host ""
exit 0)
            if ($modRootPrefix.Success) {
                $projectRelativePath = $modRootPrefix.Groups["relative"].Value.TrimStart('\')
            }
            elseif ($projectRelativePath -match '%|^[A-Za-z]:\\|^\\\\') {
                $reasons.Add("Build.bat의 프로젝트 경로는 모드 루트 또는 %~dp0 기준 경로여야 함: $projectRelativePath")
            }
            if ($reasons.Count -eq 0 -and $projectRelativePath -notmatch '^Source\\[^\\]+\.csproj
            else {
                $project = Join-Path $root $projectRelativePath
                if (-not (Test-Path -LiteralPath $project -PathType Leaf)) {
                    $reasons.Add("Build.bat에 지정된 프로젝트 파일이 없음: $projectRelativePath")
                }
            }

            if (-not (Test-Contains $buildCommand.Groups["arguments"].Value '(--configuration\s+Release|-c\s+Release)')) {
                $reasons.Add("Build.bat의 dotnet build 명령에 Release 구성이 지정되지 않음")
            }
        }
    }

    if ($reasons.Count -eq 0) {
        $projectText = Get-Content -LiteralPath $project -Raw

        # Required RimWorld 1.7 / .NET 10 project settings from README.MD.
        if (-not (Test-Contains $projectText '<TargetFramework>\s*net10\.0\s*</TargetFramework>')) {
            $reasons.Add("TargetFramework가 net10.0이 아님")
        }
        if (-not (Test-Contains $projectText '<OutputPath>\s*\.\.\\Assemblies\\?\s*</OutputPath>')) {
            $reasons.Add("출력 경로가 ..\Assemblies가 아님")
        }
        if (-not (Test-Contains $projectText '<AppendTargetFrameworkToOutputPath>\s*false\s*</AppendTargetFrameworkToOutputPath>')) {
            $reasons.Add("AppendTargetFrameworkToOutputPath=false 누락")
        }
        if (-not (Test-Contains $projectText '<GameRoot[^>]*>[^<]*MSBuildProjectDirectory[^<]*')) {
            $reasons.Add("MSBuildProjectDirectory 기준 GameRoot 설정 없음")
        }
        if (-not (Test-Contains $projectText '<HintPath>\s*\$\(GameRoot\)\\Assembly-CSharp\.dll\s*</HintPath>')) {
            $reasons.Add("게임 루트 Assembly-CSharp.dll 참조 규칙 불일치")
        }
        if (-not (Test-Contains $projectText '<HintPath>\s*\$\(GameRoot\)\\UnityStubs\.dll\s*</HintPath>')) {
            $reasons.Add("게임 루트 UnityStubs.dll 참조 규칙 불일치")
        }
        if (-not (Test-Contains $projectText '<HintPath>\s*\$\(HarmonyPath\)\s*</HintPath>') -or
            -not (Test-Contains $projectText '2009463077\\1\.7\\Assemblies\\0Harmony\.dll')) {
            $reasons.Add("Harmony 3.0 / RimWorld 1.7 참조 규칙 불일치")
        }
        if (Test-Contains $projectText 'RimWorldWin64_Data\\Managed|UnityEngine\.CoreModule\.dll') {
            $reasons.Add("금지된 Managed 경로 또는 UnityEngine.CoreModule 참조 발견")
        }

        $batText = Get-Content -LiteralPath $buildBat -Raw
        if (-not (Test-Contains $batText 'dotnet\s+--list-sdks') -or
            -not (Test-Contains $batText 'findstr\s+/R\s+"\^10\\\."')) {
            $reasons.Add("Build.bat의 .NET SDK 10 확인 누락")
        }
        if (Test-Contains $batText '[A-Za-z]:\\|Users\\[^\\]+\\') {
            $reasons.Add("Build.bat에 개인 PC 절대경로 하드코딩 의심")
        }
        if (Test-Contains $batText '/p:GameRoot\s*=\s*"\.\.|/p:HarmonyPath\s*=\s*"\.\.') {
            $reasons.Add("상대경로 MSBuild 속성 전달 발견")
        }

        if ($reasons.Count -eq 0) {
            $eligible.Add([pscustomobject]@{
                Name = $folder.Name
                Root = $root
                Project = $project
                BuildBat = $buildBat
                AboutXml = $aboutXml
            })
            continue
        }
    }

    $skipped.Add([pscustomobject]@{
        Name = $folder.Name
        Reason = ($reasons -join "; ")
    })
}

Write-Host ("검사 대상: {0}개 / 규칙 불일치 또는 비대상: {1}개" -f $eligible.Count, $skipped.Count) -ForegroundColor Cyan
Write-Host ""

if ($eligible.Count -eq 0) {
    Write-Host "규칙에 맞는 RimWorld 1.7 프로젝트가 없습니다." -ForegroundColor Yellow
}

foreach ($item in $eligible) {
    Write-Host "------------------------------------------------------------" -ForegroundColor DarkGray
    Write-Host ("CHECK: {0}" -f $item.Name) -ForegroundColor Cyan

    $gitCheck = Test-GitPullStatus -ModRoot $item.Root
    if ($gitCheck.Success) {
        if ($gitCheck.Behind -gt 0) {
            Write-Host ("GIT PULL AVAILABLE: {0} - {1}" -f $item.Name, $gitCheck.Message) -ForegroundColor Yellow
            $pullAvailable++
        } else {
            Write-Host ("GIT UP TO DATE: {0} - {1}" -f $item.Name, $gitCheck.Message) -ForegroundColor Green
        }
        $gitCheckPassed++
    } else {
        Write-Host ("GIT CHECK UNAVAILABLE: {0} - {1}" -f $item.Name, $gitCheck.Message) -ForegroundColor Yellow
        $gitCheckFailed++
    }

    Write-Host ("PASS: 프로젝트 파일 및 빌드 설정 확인 - {0}" -f $item.Project) -ForegroundColor Green
    $checkPassed++
}

Write-Host ""
Write-Host "====================== 결과 요약 ======================" -ForegroundColor Cyan
Write-Host ("프로젝트 설정 확인 통과: {0}" -f $checkPassed) -ForegroundColor Green
Write-Host ("Git 원격 비교 성공: {0}" -f $gitCheckPassed) -ForegroundColor Green
Write-Host ("당겨올 커밋 있음: {0}" -f $pullAvailable) -ForegroundColor $(if ($pullAvailable -gt 0) { "Yellow" } else { "Green" })
Write-Host ("Git 확인 불가: {0}" -f $gitCheckFailed) -ForegroundColor $(if ($gitCheckFailed -gt 0) { "Yellow" } else { "Green" })
Write-Host ("검사 제외: {0}" -f $skipped.Count) -ForegroundColor Yellow

if ($skipped.Count -gt 0) {
    Write-Host ""
    Write-Host "검사 제외된 폴더 (템플릿 규칙과 일치하지 않음):" -ForegroundColor Yellow
    foreach ($item in $skipped) {
        Write-Host (" - {0}: {1}" -f $item.Name, $item.Reason) -ForegroundColor DarkYellow
    }
}

Write-Host ""
exit 0) {
                $reasons.Add("프로젝트 파일은 Source 폴더 바로 아래에 있어야 함: $projectRelativePath")
            }
            else {
                $project = Join-Path $root $projectRelativePath
                if (-not (Test-Path -LiteralPath $project -PathType Leaf)) {
                    $reasons.Add("Build.bat에 지정된 프로젝트 파일이 없음: $projectRelativePath")
                }
            }

            if (-not (Test-Contains $buildCommand.Groups["arguments"].Value '(--configuration\s+Release|-c\s+Release)')) {
                $reasons.Add("Build.bat의 dotnet build 명령에 Release 구성이 지정되지 않음")
            }
        }
    }

    if ($reasons.Count -eq 0) {
        $projectText = Get-Content -LiteralPath $project -Raw

        # Required RimWorld 1.7 / .NET 10 project settings from README.MD.
        if (-not (Test-Contains $projectText '<TargetFramework>\s*net10\.0\s*</TargetFramework>')) {
            $reasons.Add("TargetFramework가 net10.0이 아님")
        }
        if (-not (Test-Contains $projectText '<OutputPath>\s*\.\.\\Assemblies\\?\s*</OutputPath>')) {
            $reasons.Add("출력 경로가 ..\Assemblies가 아님")
        }
        if (-not (Test-Contains $projectText '<AppendTargetFrameworkToOutputPath>\s*false\s*</AppendTargetFrameworkToOutputPath>')) {
            $reasons.Add("AppendTargetFrameworkToOutputPath=false 누락")
        }
        if (-not (Test-Contains $projectText '<GameRoot[^>]*>[^<]*MSBuildProjectDirectory[^<]*')) {
            $reasons.Add("MSBuildProjectDirectory 기준 GameRoot 설정 없음")
        }
        if (-not (Test-Contains $projectText '<HintPath>\s*\$\(GameRoot\)\\Assembly-CSharp\.dll\s*</HintPath>')) {
            $reasons.Add("게임 루트 Assembly-CSharp.dll 참조 규칙 불일치")
        }
        if (-not (Test-Contains $projectText '<HintPath>\s*\$\(GameRoot\)\\UnityStubs\.dll\s*</HintPath>')) {
            $reasons.Add("게임 루트 UnityStubs.dll 참조 규칙 불일치")
        }
        if (-not (Test-Contains $projectText '<HintPath>\s*\$\(HarmonyPath\)\s*</HintPath>') -or
            -not (Test-Contains $projectText '2009463077\\1\.7\\Assemblies\\0Harmony\.dll')) {
            $reasons.Add("Harmony 3.0 / RimWorld 1.7 참조 규칙 불일치")
        }
        if (Test-Contains $projectText 'RimWorldWin64_Data\\Managed|UnityEngine\.CoreModule\.dll') {
            $reasons.Add("금지된 Managed 경로 또는 UnityEngine.CoreModule 참조 발견")
        }

        $batText = Get-Content -LiteralPath $buildBat -Raw
        if (-not (Test-Contains $batText 'dotnet\s+--list-sdks') -or
            -not (Test-Contains $batText 'findstr\s+/R\s+"\^10\\\."')) {
            $reasons.Add("Build.bat의 .NET SDK 10 확인 누락")
        }
        if (Test-Contains $batText '[A-Za-z]:\\|Users\\[^\\]+\\') {
            $reasons.Add("Build.bat에 개인 PC 절대경로 하드코딩 의심")
        }
        if (Test-Contains $batText '/p:GameRoot\s*=\s*"\.\.|/p:HarmonyPath\s*=\s*"\.\.') {
            $reasons.Add("상대경로 MSBuild 속성 전달 발견")
        }

        if ($reasons.Count -eq 0) {
            $eligible.Add([pscustomobject]@{
                Name = $folder.Name
                Root = $root
                Project = $project
                BuildBat = $buildBat
                AboutXml = $aboutXml
            })
            continue
        }
    }

    $skipped.Add([pscustomobject]@{
        Name = $folder.Name
        Reason = ($reasons -join "; ")
    })
}

Write-Host ("검사 대상: {0}개 / 규칙 불일치 또는 비대상: {1}개" -f $eligible.Count, $skipped.Count) -ForegroundColor Cyan
Write-Host ""

if ($eligible.Count -eq 0) {
    Write-Host "규칙에 맞는 RimWorld 1.7 프로젝트가 없습니다." -ForegroundColor Yellow
}

foreach ($item in $eligible) {
    Write-Host "------------------------------------------------------------" -ForegroundColor DarkGray
    Write-Host ("CHECK: {0}" -f $item.Name) -ForegroundColor Cyan

    $gitCheck = Test-GitPullStatus -ModRoot $item.Root
    if ($gitCheck.Success) {
        if ($gitCheck.Behind -gt 0) {
            Write-Host ("GIT PULL AVAILABLE: {0} - {1}" -f $item.Name, $gitCheck.Message) -ForegroundColor Yellow
            $pullAvailable++
        } else {
            Write-Host ("GIT UP TO DATE: {0} - {1}" -f $item.Name, $gitCheck.Message) -ForegroundColor Green
        }
        $gitCheckPassed++
    } else {
        Write-Host ("GIT CHECK UNAVAILABLE: {0} - {1}" -f $item.Name, $gitCheck.Message) -ForegroundColor Yellow
        $gitCheckFailed++
    }

    Write-Host ("PASS: 프로젝트 파일 및 빌드 설정 확인 - {0}" -f $item.Project) -ForegroundColor Green
    $checkPassed++
}

Write-Host ""
Write-Host "====================== 결과 요약 ======================" -ForegroundColor Cyan
Write-Host ("프로젝트 설정 확인 통과: {0}" -f $checkPassed) -ForegroundColor Green
Write-Host ("Git 원격 비교 성공: {0}" -f $gitCheckPassed) -ForegroundColor Green
Write-Host ("당겨올 커밋 있음: {0}" -f $pullAvailable) -ForegroundColor $(if ($pullAvailable -gt 0) { "Yellow" } else { "Green" })
Write-Host ("Git 확인 불가: {0}" -f $gitCheckFailed) -ForegroundColor $(if ($gitCheckFailed -gt 0) { "Yellow" } else { "Green" })
Write-Host ("검사 제외: {0}" -f $skipped.Count) -ForegroundColor Yellow

if ($skipped.Count -gt 0) {
    Write-Host ""
    Write-Host "검사 제외된 폴더 (템플릿 규칙과 일치하지 않음):" -ForegroundColor Yellow
    foreach ($item in $skipped) {
        Write-Host (" - {0}: {1}" -f $item.Name, $item.Reason) -ForegroundColor DarkYellow
    }
}

Write-Host ""
exit 0