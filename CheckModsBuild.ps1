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
Write-Host "No Build.bat, dotnet build, or compilation command is executed."
Write-Host ""

$eligible = New-Object System.Collections.Generic.List[object]
$skipped = New-Object System.Collections.Generic.List[object]
$checkPassed = 0
$githubPassed = 0
$githubFailed = 0

function Test-Contains([string]$Text, [string]$Pattern) {
    return [regex]::IsMatch($Text, $Pattern, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
}

function Test-GitHubDownload([string]$AboutPath) {
    # About.xml의 <url>에서 GitHub 저장소를 찾아 API 접근과 소스 아카이브 다운로드 가능 여부를 확인한다.
    # 이 검사는 빌드 성공/실패와 별도로 집계하며, 실제 파일을 Mods 폴더에 내려받지는 않는다.
    try {
        [xml]$about = Get-Content -LiteralPath $AboutPath -Raw
        $urlNode = $about.SelectSingleNode("//*[local-name()='url']")
        if ($null -eq $urlNode -or [string]::IsNullOrWhiteSpace($urlNode.InnerText)) {
            return [pscustomobject]@{ Success = $false; Message = "About.xml에 <url>이 없거나 비어 있음" }
        }

        $repoUri = $null
        if (-not [System.Uri]::TryCreate($urlNode.InnerText.Trim(), [System.UriKind]::Absolute, [ref]$repoUri) -or
            $repoUri.Host -notin @("github.com", "www.github.com")) {
            return [pscustomobject]@{ Success = $false; Message = "About.xml의 URL이 GitHub 저장소 주소가 아님: $($urlNode.InnerText.Trim())" }
        }

        $segments = @($repoUri.AbsolutePath.Trim('/').Split('/') | Where-Object { $_ })
        if ($segments.Count -lt 2) {
            return [pscustomobject]@{ Success = $false; Message = "GitHub 주소에서 소유자/저장소를 판별할 수 없음" }
        }

        $owner = $segments[0]
        $repo = $segments[1] -replace '\.git$', ''
        $apiUrl = "https://api.github.com/repos/$owner/$repo"
        $headers = @{
            "User-Agent" = "RimWorldModBuildChecker"
            "Accept" = "application/vnd.github+json"
        }

        $repoInfo = Invoke-RestMethod -Uri $apiUrl -Headers $headers -Method Get -TimeoutSec 15
        if ([string]::IsNullOrWhiteSpace($repoInfo.default_branch)) {
            return [pscustomobject]@{ Success = $false; Message = "GitHub 저장소 응답에 기본 브랜치 정보가 없음" }
        }

        $archiveUrl = "https://codeload.github.com/$owner/$repo/zip/refs/heads/$([System.Uri]::EscapeDataString($repoInfo.default_branch))"
        $null = Invoke-WebRequest -Uri $archiveUrl -Headers @{ "User-Agent" = "RimWorldModBuildChecker" } -Method Head -UseBasicParsing -MaximumRedirection 5 -TimeoutSec 20

        return [pscustomobject]@{
            Success = $true
            Message = "저장소 접근 및 소스 ZIP 다운로드 가능 (기본 브랜치: $($repoInfo.default_branch))"
        }
    }
    catch {
        $detail = $_.Exception.Message
        if ($detail.Length -gt 220) { $detail = $detail.Substring(0, 220) }
        return [pscustomobject]@{ Success = $false; Message = "GitHub 접근/다운로드 확인 실패: $detail" }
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

    # Required template layout. The .csproj filename is read from Build.bat, not hard-coded.
    if (-not (Test-Path -LiteralPath $buildBat -PathType Leaf)) { $reasons.Add("루트 Build.bat 없음") }
    if (-not (Test-Path -LiteralPath $aboutXml -PathType Leaf)) { $reasons.Add("About\About.xml 없음") }
    if (-not (Test-Path -LiteralPath $assemblies -PathType Container)) { $reasons.Add("Assemblies 폴더 없음") }

    if (Test-Path -LiteralPath $buildBat -PathType Leaf) {
        $batText = Get-Content -LiteralPath $buildBat -Raw
        $buildCommand = [regex]::Match(
            $batText,
            '(?im)^\s*(?:call\s+)?dotnet\s+build\s+(?<argument>"[^"]+"|[^\s]+)(?<tail>[^\r\n]*)'
        )

        if (-not $buildCommand.Success) {
            $reasons.Add("Build.bat에서 dotnet build 프로젝트 경로를 찾을 수 없음")
        }
        else {
            $projectArgument = $buildCommand.Groups["argument"].Value.Trim('"')

            # Also support a simple environment variable, e.g. set "PROJECT_FILE=Source\MyMod.csproj"
            # followed by: dotnet build "%PROJECT_FILE%" --configuration Release
            if ($projectArgument -match '^%([^%]+)%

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

    $githubCheck = Test-GitHubDownload -AboutPath $item.AboutXml
    if ($githubCheck.Success) {
        Write-Host ("GITHUB PASS: {0} - {1}" -f $item.Name, $githubCheck.Message) -ForegroundColor Green
        $githubPassed++
    }
    else {
        Write-Host ("GITHUB FAIL: {0} - {1}" -f $item.Name, $githubCheck.Message) -ForegroundColor Yellow
        $githubFailed++
    }

    Write-Host ("PASS: 프로젝트 파일 및 빌드 설정 확인 - {0}" -f $item.Project) -ForegroundColor Green
    $checkPassed++
}

Write-Host ""
Write-Host "====================== 결과 요약 ======================" -ForegroundColor Cyan
Write-Host ("프로젝트 설정 확인 통과: {0}" -f $checkPassed) -ForegroundColor Green
Write-Host ("GitHub 접근/다운로드 확인 성공: {0}" -f $githubPassed) -ForegroundColor Green
Write-Host ("GitHub 접근/다운로드 확인 실패: {0}" -f $githubFailed) -ForegroundColor $(if ($githubFailed -gt 0) { "Yellow" } else { "Green" })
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
) {
                $variableName = $matches[1]
                $setPattern = '(?im)^\s*set\s+"?' + [regex]::Escape($variableName) + '=(?<value>[^"\r\n]+)"?\s*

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
        if (-not (Test-Contains $batText 'dotnet\s+build\s+"Source\\Mod\.csproj"\s+--configuration\s+Release')) {
            $reasons.Add("Build.bat의 Source\Mod.csproj Release 빌드 명령 불일치")
        }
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
            $assemblyName = "Mod"
            if (Test-Contains $projectText '<AssemblyName>\s*([^<]+)\s*</AssemblyName>') {
                $match = [regex]::Match($projectText, '<AssemblyName>\s*([^<]+)\s*</AssemblyName>', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                $assemblyName = $match.Groups[1].Value.Trim()
            }
            $eligible.Add([pscustomobject]@{
                Name = $folder.Name
                Root = $root
                Project = $project
                BuildBat = $buildBat
                AboutXml = $aboutXml
                Dll = (Join-Path $assemblies ($assemblyName + ".dll"))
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
    Write-Host ("BUILD: {0}" -f $item.Name) -ForegroundColor Cyan

    $githubCheck = Test-GitHubDownload -AboutPath $item.AboutXml
    if ($githubCheck.Success) {
        Write-Host ("GITHUB PASS: {0} - {1}" -f $item.Name, $githubCheck.Message) -ForegroundColor Green
        $githubPassed++
    }
    else {
        Write-Host ("GITHUB FAIL: {0} - {1}" -f $item.Name, $githubCheck.Message) -ForegroundColor Yellow
        $githubFailed++
    }

    try {
        Push-Location -LiteralPath $item.Root
        try {
            & cmd.exe /d /c 'Build.bat'
            $exitCode = $LASTEXITCODE
        }
        finally {
            Pop-Location
        }

        if ($exitCode -eq 0 -and (Test-Path -LiteralPath $item.Dll -PathType Leaf)) {
            Write-Host ("PASS: {0}" -f $item.Dll) -ForegroundColor Green
            $succeeded++
        }
        elseif ($exitCode -eq 0) {
            Write-Host ("FAIL: 빌드 명령은 성공했지만 예상 DLL이 없습니다: {0}" -f $item.Dll) -ForegroundColor Red
            $failed++
        }
        else {
            Write-Host ("FAIL: Build.bat 종료 코드 {0}" -f $exitCode) -ForegroundColor Red
            $failed++
        }
    }
    catch {
        Write-Host ("FAIL: {0}" -f $_.Exception.Message) -ForegroundColor Red
        $failed++
    }
}

Write-Host ""
Write-Host "====================== 결과 요약 ======================" -ForegroundColor Cyan
Write-Host ("빌드 성공: {0}" -f $succeeded) -ForegroundColor Green
Write-Host ("빌드 실패: {0}" -f $failed) -ForegroundColor $(if ($failed -gt 0) { "Red" } else { "Green" })
Write-Host ("GitHub 접근/다운로드 확인 성공: {0}" -f $githubPassed) -ForegroundColor Green
Write-Host ("GitHub 접근/다운로드 확인 실패: {0}" -f $githubFailed) -ForegroundColor $(if ($githubFailed -gt 0) { "Yellow" } else { "Green" })
Write-Host ("검사 제외: {0}" -f $skipped.Count) -ForegroundColor Yellow

if ($skipped.Count -gt 0) {
    Write-Host ""
    Write-Host "검사 제외된 폴더 (템플릿 규칙과 일치하지 않음):" -ForegroundColor Yellow
    foreach ($item in $skipped) {
        Write-Host (" - {0}: {1}" -f $item.Name, $item.Reason) -ForegroundColor DarkYellow
    }
}

Write-Host ""
if ($failed -gt 0) {
    exit 1
}
exit 0

                $setMatch = [regex]::Match($batText, $setPattern)
                if ($setMatch.Success) {
                    $projectArgument = $setMatch.Groups["value"].Value.Trim()
                }
                else {
                    $reasons.Add("Build.bat의 프로젝트 경로 변수 값을 찾을 수 없음: %$variableName%")
                }
            }

            if ($projectArgument -and $projectArgument -notmatch '(?i)\.csproj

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
        if (-not (Test-Contains $batText 'dotnet\s+build\s+"Source\\Mod\.csproj"\s+--configuration\s+Release')) {
            $reasons.Add("Build.bat의 Source\Mod.csproj Release 빌드 명령 불일치")
        }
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
            $assemblyName = "Mod"
            if (Test-Contains $projectText '<AssemblyName>\s*([^<]+)\s*</AssemblyName>') {
                $match = [regex]::Match($projectText, '<AssemblyName>\s*([^<]+)\s*</AssemblyName>', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                $assemblyName = $match.Groups[1].Value.Trim()
            }
            $eligible.Add([pscustomobject]@{
                Name = $folder.Name
                Root = $root
                Project = $project
                BuildBat = $buildBat
                AboutXml = $aboutXml
                Dll = (Join-Path $assemblies ($assemblyName + ".dll"))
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
    Write-Host ("BUILD: {0}" -f $item.Name) -ForegroundColor Cyan

    $githubCheck = Test-GitHubDownload -AboutPath $item.AboutXml
    if ($githubCheck.Success) {
        Write-Host ("GITHUB PASS: {0} - {1}" -f $item.Name, $githubCheck.Message) -ForegroundColor Green
        $githubPassed++
    }
    else {
        Write-Host ("GITHUB FAIL: {0} - {1}" -f $item.Name, $githubCheck.Message) -ForegroundColor Yellow
        $githubFailed++
    }

    try {
        Push-Location -LiteralPath $item.Root
        try {
            & cmd.exe /d /c 'Build.bat'
            $exitCode = $LASTEXITCODE
        }
        finally {
            Pop-Location
        }

        if ($exitCode -eq 0 -and (Test-Path -LiteralPath $item.Dll -PathType Leaf)) {
            Write-Host ("PASS: {0}" -f $item.Dll) -ForegroundColor Green
            $succeeded++
        }
        elseif ($exitCode -eq 0) {
            Write-Host ("FAIL: 빌드 명령은 성공했지만 예상 DLL이 없습니다: {0}" -f $item.Dll) -ForegroundColor Red
            $failed++
        }
        else {
            Write-Host ("FAIL: Build.bat 종료 코드 {0}" -f $exitCode) -ForegroundColor Red
            $failed++
        }
    }
    catch {
        Write-Host ("FAIL: {0}" -f $_.Exception.Message) -ForegroundColor Red
        $failed++
    }
}

Write-Host ""
Write-Host "====================== 결과 요약 ======================" -ForegroundColor Cyan
Write-Host ("빌드 성공: {0}" -f $succeeded) -ForegroundColor Green
Write-Host ("빌드 실패: {0}" -f $failed) -ForegroundColor $(if ($failed -gt 0) { "Red" } else { "Green" })
Write-Host ("GitHub 접근/다운로드 확인 성공: {0}" -f $githubPassed) -ForegroundColor Green
Write-Host ("GitHub 접근/다운로드 확인 실패: {0}" -f $githubFailed) -ForegroundColor $(if ($githubFailed -gt 0) { "Yellow" } else { "Green" })
Write-Host ("검사 제외: {0}" -f $skipped.Count) -ForegroundColor Yellow

if ($skipped.Count -gt 0) {
    Write-Host ""
    Write-Host "검사 제외된 폴더 (템플릿 규칙과 일치하지 않음):" -ForegroundColor Yellow
    foreach ($item in $skipped) {
        Write-Host (" - {0}: {1}" -f $item.Name, $item.Reason) -ForegroundColor DarkYellow
    }
}

Write-Host ""
if ($failed -gt 0) {
    exit 1
}
exit 0
) {
                $reasons.Add("Build.bat의 dotnet build 대상이 .csproj 파일이 아님")
            }
            elseif ($projectArgument) {
                $projectArgument = $projectArgument -replace '/', '\'
                $projectArgument = $projectArgument -replace '(?i)%~dp0', (($root.TrimEnd('\')) + '\')

                if ($projectArgument -match '%[^%]+%') {
                    $reasons.Add("Build.bat의 프로젝트 경로에 해석할 수 없는 환경 변수가 있음: $projectArgument")
                }
                else {
                    try {
                        if ([System.IO.Path]::IsPathRooted($projectArgument)) {
                            $resolvedProject = [System.IO.Path]::GetFullPath($projectArgument)
                        }
                        else {
                            $resolvedProject = [System.IO.Path]::GetFullPath((Join-Path $root $projectArgument))
                        }

                        $rootPrefix = [System.IO.Path]::GetFullPath($root).TrimEnd('\') + '\'
                        if (-not $resolvedProject.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                            $reasons.Add("Build.bat의 프로젝트 파일이 모드 폴더 바깥을 가리킴")
                        }
                        else {
                            $relativeProject = $resolvedProject.Substring($rootPrefix.Length)
                            if ($relativeProject -notmatch '^Source\\') {
                                $reasons.Add("프로젝트 파일이 Source 폴더 안에 있지 않음: $relativeProject")
                            }
                            elseif (-not (Test-Path -LiteralPath $resolvedProject -PathType Leaf)) {
                                $reasons.Add("Build.bat에 지정된 프로젝트 파일이 없음: $relativeProject")
                            }
                            else {
                                $project = $resolvedProject
                            }
                        }
                    }
                    catch {
                        $reasons.Add("Build.bat의 프로젝트 경로를 해석할 수 없음: $projectArgument")
                    }
                }
            }

            if (-not (Test-Contains $buildCommand.Groups["tail"].Value '(--configuration\s+Release|-c\s+Release)')) {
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
        if (-not (Test-Contains $batText 'dotnet\s+build\s+"Source\\Mod\.csproj"\s+--configuration\s+Release')) {
            $reasons.Add("Build.bat의 Source\Mod.csproj Release 빌드 명령 불일치")
        }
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
            $assemblyName = "Mod"
            if (Test-Contains $projectText '<AssemblyName>\s*([^<]+)\s*</AssemblyName>') {
                $match = [regex]::Match($projectText, '<AssemblyName>\s*([^<]+)\s*</AssemblyName>', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                $assemblyName = $match.Groups[1].Value.Trim()
            }
            $eligible.Add([pscustomobject]@{
                Name = $folder.Name
                Root = $root
                Project = $project
                BuildBat = $buildBat
                AboutXml = $aboutXml
                Dll = (Join-Path $assemblies ($assemblyName + ".dll"))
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
    Write-Host ("BUILD: {0}" -f $item.Name) -ForegroundColor Cyan

    $githubCheck = Test-GitHubDownload -AboutPath $item.AboutXml
    if ($githubCheck.Success) {
        Write-Host ("GITHUB PASS: {0} - {1}" -f $item.Name, $githubCheck.Message) -ForegroundColor Green
        $githubPassed++
    }
    else {
        Write-Host ("GITHUB FAIL: {0} - {1}" -f $item.Name, $githubCheck.Message) -ForegroundColor Yellow
        $githubFailed++
    }

    try {
        Push-Location -LiteralPath $item.Root
        try {
            & cmd.exe /d /c 'Build.bat'
            $exitCode = $LASTEXITCODE
        }
        finally {
            Pop-Location
        }

        if ($exitCode -eq 0 -and (Test-Path -LiteralPath $item.Dll -PathType Leaf)) {
            Write-Host ("PASS: {0}" -f $item.Dll) -ForegroundColor Green
            $succeeded++
        }
        elseif ($exitCode -eq 0) {
            Write-Host ("FAIL: 빌드 명령은 성공했지만 예상 DLL이 없습니다: {0}" -f $item.Dll) -ForegroundColor Red
            $failed++
        }
        else {
            Write-Host ("FAIL: Build.bat 종료 코드 {0}" -f $exitCode) -ForegroundColor Red
            $failed++
        }
    }
    catch {
        Write-Host ("FAIL: {0}" -f $_.Exception.Message) -ForegroundColor Red
        $failed++
    }
}

Write-Host ""
Write-Host "====================== 결과 요약 ======================" -ForegroundColor Cyan
Write-Host ("빌드 성공: {0}" -f $succeeded) -ForegroundColor Green
Write-Host ("빌드 실패: {0}" -f $failed) -ForegroundColor $(if ($failed -gt 0) { "Red" } else { "Green" })
Write-Host ("GitHub 접근/다운로드 확인 성공: {0}" -f $githubPassed) -ForegroundColor Green
Write-Host ("GitHub 접근/다운로드 확인 실패: {0}" -f $githubFailed) -ForegroundColor $(if ($githubFailed -gt 0) { "Yellow" } else { "Green" })
Write-Host ("검사 제외: {0}" -f $skipped.Count) -ForegroundColor Yellow

if ($skipped.Count -gt 0) {
    Write-Host ""
    Write-Host "검사 제외된 폴더 (템플릿 규칙과 일치하지 않음):" -ForegroundColor Yellow
    foreach ($item in $skipped) {
        Write-Host (" - {0}: {1}" -f $item.Name, $item.Reason) -ForegroundColor DarkYellow
    }
}

Write-Host ""
if ($failed -gt 0) {
    exit 1
}
exit 0
