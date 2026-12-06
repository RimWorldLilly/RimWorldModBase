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
Write-Host "Git remote checks run for every immediate mod folder, regardless of project settings."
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

    # Fetch updates remote-tracking metadata only. Never pull, merge, rebase, or reset.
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

        if ($behind -gt 0) {
            return [pscustomobject]@{ Success = $true; Behind = $behind; Message = "$upstream 기준 $behind개 커밋을 당겨올 수 있음 (로컬 전용 커밋: $ahead개)" }
        }
        if ($ahead -gt 0) {
            return [pscustomobject]@{ Success = $true; Behind = 0; Message = "당겨올 변경 없음 (로컬 전용 커밋: $ahead개)" }
        }

        return [pscustomobject]@{ Success = $true; Behind = 0; Message = "최신 상태: 당겨올 변경 없음" }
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

function Test-ReleaseBuildCondition([string]$Condition, [hashtable]$Properties, [string]$ProjectDirectory) {
    if ([string]::IsNullOrWhiteSpace($Condition)) { return $true }

    $expanded = Expand-MSBuildValue $Condition $Properties $ProjectDirectory
    $operator = if ($expanded.Contains("==")) { "==" } elseif ($expanded.Contains("!=")) { "!=" } else { return $false }
    $parts = $expanded.Split(@($operator), 2, [System.StringSplitOptions]::None)
    if ($parts.Count -ne 2) { return $false }

    $trimChars = [char[]]@([char]39, [char]34, [char]32)
    $left = $parts[0].Trim().Trim($trimChars)
    $right = $parts[1].Trim().Trim($trimChars)
    $equal = [string]::Equals($left, $right, [System.StringComparison]::OrdinalIgnoreCase)

    if ($operator -eq "==") { return $equal }
    return (-not $equal)
}

function Get-ProjectBuildStatus([string]$ProjectPath, [string]$BuildArguments, [string]$ModRoot) {
    try {
        $projectDirectory = Split-Path -Parent $ProjectPath
        $xml = New-Object System.Xml.XmlDocument
        $xml.Load($ProjectPath)

        $properties = @{}
        $properties["MSBuildProjectDirectory"] = $projectDirectory
        $properties["MSBuildThisFileDirectory"] = $projectDirectory.TrimEnd('\') + '\'
        $properties["Configuration"] = "Release"
        $properties["Platform"] = "AnyCPU"

        $frameworkNode = $xml.SelectSingleNode("//*[local-name()='TargetFramework']")
        if ($null -eq $frameworkNode) {
            $frameworkNode = $xml.SelectSingleNode("//*[local-name()='TargetFrameworks']")
        }
        if ($null -ne $frameworkNode) {
            $properties["TargetFramework"] = ($frameworkNode.InnerText -split ';')[0].Trim()
        }

        foreach ($propertyGroup in $xml.SelectNodes("/*[local-name()='Project']/*[local-name()='PropertyGroup']")) {
            if (-not (Test-ReleaseBuildCondition $propertyGroup.GetAttribute("Condition") $properties $projectDirectory)) {
                continue
            }

            foreach ($propertyNode in $propertyGroup.ChildNodes) {
                if ($propertyNode.NodeType -ne [System.Xml.XmlNodeType]::Element) { continue }
                if (-not (Test-ReleaseBuildCondition $propertyNode.GetAttribute("Condition") $properties $projectDirectory)) {
                    continue
                }
                $properties[$propertyNode.LocalName] = $propertyNode.InnerText.Trim()
            }
        }

        $overrideMatches = [regex]::Matches($BuildArguments, '(?i)(?:/p:|-p:)(?<name>[A-Za-z_][A-Za-z0-9_]*)=(?:"(?<quoted>[^"]+)"|(?<plain>[^\s]+))')
        foreach ($overrideMatch in $overrideMatches) {
            $overrideValue = if ($overrideMatch.Groups["quoted"].Success) { $overrideMatch.Groups["quoted"].Value } else { $overrideMatch.Groups["plain"].Value }
            $properties[$overrideMatch.Groups["name"].Value] = $overrideValue
        }

        $configurationMatch = [regex]::Match($BuildArguments, '(?i)(?:--configuration\s+|-c\s+)(?:"(?<quoted>[^"]+)"|(?<plain>[^\s]+))')
        if ($configurationMatch.Success) {
            $properties["Configuration"] = if ($configurationMatch.Groups["quoted"].Success) { $configurationMatch.Groups["quoted"].Value } else { $configurationMatch.Groups["plain"].Value }
        }

        $outputValue = ""
        if ($properties.ContainsKey("OutDir") -and -not [string]::IsNullOrWhiteSpace([string]$properties["OutDir"])) {
            $outputValue = [string]$properties["OutDir"]
        }
        elseif ($properties.ContainsKey("OutputPath")) {
            $outputValue = [string]$properties["OutputPath"]
        }
        elseif ($properties.ContainsKey("BaseOutputPath")) {
            $outputValue = [string]$properties["BaseOutputPath"]
        }

        if ([string]::IsNullOrWhiteSpace($outputValue)) {
            return [pscustomobject]@{
                Status = "BUILD STATUS UNKNOWN"
                Detail = "Release 출력 폴더를 프로젝트 설정에서 확인할 수 없음"
                Project = $ProjectPath
                Dll = $null
            }
        }

        $outputValue = Expand-MSBuildValue $outputValue $properties $projectDirectory
        if ($outputValue.Contains('$(') -or $outputValue.Contains('%')) {
            return [pscustomobject]@{
                Status = "BUILD STATUS UNKNOWN"
                Detail = "출력 폴더에 해석할 수 없는 MSBuild 변수 또는 환경 변수가 남아 있음: $outputValue"
                Project = $ProjectPath
                Dll = $null
            }
        }

        if (-not [System.IO.Path]::IsPathRooted($outputValue)) {
            $outputDirectory = [System.IO.Path]::GetFullPath((Join-Path $projectDirectory $outputValue))
        }
        else {
            $outputDirectory = [System.IO.Path]::GetFullPath($outputValue)
        }

        $appendFramework = $true
        if ($properties.ContainsKey("AppendTargetFrameworkToOutputPath") -and
            [string]::Equals([string]$properties["AppendTargetFrameworkToOutputPath"], "false", [System.StringComparison]::OrdinalIgnoreCase)) {
            $appendFramework = $false
        }
        if ($appendFramework -and $properties.ContainsKey("TargetFramework") -and
            -not [string]::IsNullOrWhiteSpace([string]$properties["TargetFramework"])) {
            $frameworkSuffix = [string]$properties["TargetFramework"]
            if (-not $outputDirectory.TrimEnd('\').EndsWith('\' + $frameworkSuffix, [System.StringComparison]::OrdinalIgnoreCase)) {
                $outputDirectory = Join-Path $outputDirectory $frameworkSuffix
            }
        }

        $assemblyName = [System.IO.Path]::GetFileNameWithoutExtension($ProjectPath)
        if ($properties.ContainsKey("AssemblyName") -and -not [string]::IsNullOrWhiteSpace([string]$properties["AssemblyName"])) {
            $assemblyName = [string]$properties["AssemblyName"]
        }
        $assemblyName = Expand-MSBuildValue $assemblyName $properties $projectDirectory
        if ($assemblyName.Contains('$(')) {
            return [pscustomobject]@{
                Status = "BUILD STATUS UNKNOWN"
                Detail = "AssemblyName 속성을 해석할 수 없음: $assemblyName"
                Project = $ProjectPath
                Dll = $null
            }
        }

        $dllPath = Join-Path $outputDirectory ($assemblyName + ".dll")
        if (-not (Test-Path -LiteralPath $dllPath -PathType Leaf)) {
            $relativeDll = $dllPath
            if (Test-PathInsideRoot $dllPath $ModRoot) {
                $relativeDll = $dllPath.Substring($ModRoot.TrimEnd('\').Length).TrimStart('\')
            }
            return [pscustomobject]@{
                Status = "BUILD REQUIRED"
                Detail = "빌드 DLL이 없음: $relativeDll"
                Project = $ProjectPath
                Dll = $dllPath
            }
        }

        $inputFileMap = @{}
        $projectFile = Get-Item -LiteralPath $ProjectPath
        $inputFileMap[$projectFile.FullName.ToLowerInvariant()] = $projectFile

        $projectInputs = Get-ChildItem -LiteralPath $projectDirectory -File -Recurse -ErrorAction SilentlyContinue |
            Where-Object {
                $_.FullName -notmatch '[\\/](\.git|bin|obj|packages|node_modules)[\\/]' -and
                $_.Extension -match '^(?i:\.cs|\.csproj|\.props|\.targets|\.resx)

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

        $buildStatus = Get-ProjectBuildStatus $projectRecord.Path $projectRecord.Arguments $root
        $buildStatuses.Add([pscustomobject]@{
            ModName = $folder.Name
            ProjectName = Split-Path -Leaf $projectRecord.Path
            Status = $buildStatus.Status
            Detail = $buildStatus.Detail
        })

        switch ($buildStatus.Status) {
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
        $message = "{0}: {1} / {2} - {3}" -f $status.Status, $status.ModName, $status.ProjectName, $status.Detail
        if ($status.Status -eq "BUILD REQUIRED") {
            Write-Host $message -ForegroundColor Yellow
        }
        elseif ($status.Status -eq "BUILD UP TO DATE") {
            Write-Host $message -ForegroundColor Green
        }
        else {
            Write-Host $message -ForegroundColor DarkYellow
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
) {
            $appendFramework = $false
        }
        if ($appendFramework -and $properties.ContainsKey("TargetFramework") -and
            -not [string]::IsNullOrWhiteSpace([string]$properties["TargetFramework"])) {
            $outputDirectory = Join-Path $outputDirectory ([string]$properties["TargetFramework"])
        }

        $assemblyName = [System.IO.Path]::GetFileNameWithoutExtension($ProjectPath)
        if ($properties.ContainsKey("AssemblyName") -and -not [string]::IsNullOrWhiteSpace([string]$properties["AssemblyName"])) {
            $assemblyName = [string]$properties["AssemblyName"]
        }
        $assemblyName = Expand-MSBuildValue $assemblyName $properties $projectDirectory
        if ($assemblyName.Contains('$(')) {
            return [pscustomobject]@{
                Status = "BUILD STATUS UNKNOWN"
                Detail = "AssemblyName 속성을 해석할 수 없음: $assemblyName"
                Project = $ProjectPath
                Dll = $null
            }
        }

        $dllPath = Join-Path $outputDirectory ($assemblyName + ".dll")
        if (-not (Test-Path -LiteralPath $dllPath -PathType Leaf)) {
            $relativeDll = $dllPath
            if (Test-PathInsideRoot $dllPath $ModRoot) {
                $relativeDll = $dllPath.Substring($ModRoot.TrimEnd('\').Length).TrimStart('\')
            }
            return [pscustomobject]@{
                Status = "BUILD REQUIRED"
                Detail = "빌드 DLL이 없음: $relativeDll"
                Project = $ProjectPath
                Dll = $dllPath
            }
        }

        $inputFileMap = @{}
        $projectFile = Get-Item -LiteralPath $ProjectPath
        $inputFileMap[$projectFile.FullName.ToLowerInvariant()] = $projectFile

        $projectInputs = Get-ChildItem -LiteralPath $projectDirectory -File -Recurse -ErrorAction SilentlyContinue |
            Where-Object {
                $_.FullName -notmatch '[\\/](\.git|bin|obj|packages|node_modules)[\\/]' -and
                $_.Extension -match '^(?i:\.cs|\.csproj|\.props|\.targets|\.resx)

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

            }

        foreach ($inputFile in $projectInputs) {
            $inputFileMap[$inputFile.FullName.ToLowerInvariant()] = $inputFile
        }

        # Include explicitly linked source files that live outside the project directory.
        foreach ($compileNode in $xml.SelectNodes("//*[local-name()='Compile'][@Include]")) {
            $includeValue = Expand-MSBuildValue $compileNode.GetAttribute("Include") $properties $projectDirectory
            if ($includeValue.Contains('$(')) { continue }
            $includeValue = $includeValue.Replace('/', '\')
            $wildcardIndex = $includeValue.IndexOfAny([char[]]@('*', '?'))

            if ($wildcardIndex -ge 0) {
                $prefix = $includeValue.Substring(0, $wildcardIndex)
                $lastSeparator = $prefix.LastIndexOf('\')
                if ($lastSeparator -ge 0) {
                    $basePart = $prefix.Substring(0, $lastSeparator)
                    if ([string]::IsNullOrWhiteSpace($basePart)) { $basePart = '.' }
                    $baseDirectory = [System.IO.Path]::GetFullPath((Join-Path $projectDirectory $basePart))
                    if (Test-Path -LiteralPath $baseDirectory -PathType Container) {
                        $linkedFiles = Get-ChildItem -LiteralPath $baseDirectory -File -Recurse -Filter "*.cs" -ErrorAction SilentlyContinue
                        foreach ($linkedFile in $linkedFiles) {
                            $inputFileMap[$linkedFile.FullName.ToLowerInvariant()] = $linkedFile
                        }
                    }
                }
            }
            else {
                $linkedPath = [System.IO.Path]::GetFullPath((Join-Path $projectDirectory $includeValue))
                if (Test-Path -LiteralPath $linkedPath -PathType Leaf) {
                    $linkedFile = Get-Item -LiteralPath $linkedPath
                    $inputFileMap[$linkedFile.FullName.ToLowerInvariant()] = $linkedFile
                }
            }
        }

        # Directory.Build.props/targets can change compilation even when stored above the project folder.
        $ancestor = Get-Item -LiteralPath $projectDirectory
        while ($null -ne $ancestor) {
            foreach ($sharedName in @("Directory.Build.props", "Directory.Build.targets")) {
                $sharedPath = Join-Path $ancestor.FullName $sharedName
                if (Test-Path -LiteralPath $sharedPath -PathType Leaf) {
                    $sharedFile = Get-Item -LiteralPath $sharedPath
                    $inputFileMap[$sharedFile.FullName.ToLowerInvariant()] = $sharedFile
                }
            }
            if ([string]::Equals($ancestor.FullName.TrimEnd('\'), $ModRoot.TrimEnd('\'), [System.StringComparison]::OrdinalIgnoreCase)) {
                break
            }
            $ancestor = $ancestor.Parent
        }

        $newestInput = $null
        foreach ($inputFile in $inputFileMap.Values) {
            if ($null -eq $newestInput -or $inputFile.LastWriteTimeUtc -gt $newestInput.LastWriteTimeUtc) {
                $newestInput = $inputFile
            }
        }

        $dllFile = Get-Item -LiteralPath $dllPath
        if ($null -eq $newestInput) {
            return [pscustomobject]@{
                Status = "BUILD STATUS UNKNOWN"
                Detail = "비교할 프로젝트 입력 파일을 찾을 수 없음"
                Project = $ProjectPath
                Dll = $dllPath
            }
        }

        if ($newestInput.LastWriteTimeUtc -gt $dllFile.LastWriteTimeUtc) {
            $newestRelative = $newestInput.FullName
            if (Test-PathInsideRoot $newestInput.FullName $ModRoot) {
                $newestRelative = $newestInput.FullName.Substring($ModRoot.TrimEnd('\').Length).TrimStart('\')
            }
            return [pscustomobject]@{
                Status = "BUILD REQUIRED"
                Detail = "DLL보다 최근에 수정된 입력 파일: $newestRelative"
                Project = $ProjectPath
                Dll = $dllPath
            }
        }

        return [pscustomobject]@{
            Status = "BUILD UP TO DATE"
            Detail = "DLL이 모든 확인 대상 입력 파일보다 최신임"
            Project = $ProjectPath
            Dll = $dllPath
        }
    }
    catch {
        $detail = $_.Exception.Message
        if ($detail.Length -gt 220) { $detail = $detail.Substring(0, 220) }
        return [pscustomobject]@{
            Status = "BUILD STATUS UNKNOWN"
            Detail = "빌드 상태 확인 중 오류: $detail"
            Project = $ProjectPath
            Dll = $null
        }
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

            }
        foreach ($inputFile in $projectInputs) {
            $inputFileMap[$inputFile.FullName.ToLowerInvariant()] = $inputFile
        }

        # Include explicitly linked source files that live outside the project directory.
        foreach ($compileNode in $xml.SelectNodes("//*[local-name()='Compile'][@Include]")) {
            $includeValue = Expand-MSBuildValue $compileNode.GetAttribute("Include") $properties $projectDirectory
            if ($includeValue.Contains('$(')) { continue }
            $includeValue = $includeValue.Replace('/', '\')
            $wildcardIndex = $includeValue.IndexOfAny([char[]]@('*', '?'))

            if ($wildcardIndex -ge 0) {
                $prefix = $includeValue.Substring(0, $wildcardIndex)
                $lastSeparator = $prefix.LastIndexOf('\')
                if ($lastSeparator -ge 0) {
                    $basePart = $prefix.Substring(0, $lastSeparator)
                    if ([string]::IsNullOrWhiteSpace($basePart)) { $basePart = '.' }
                    $baseDirectory = [System.IO.Path]::GetFullPath((Join-Path $projectDirectory $basePart))
                    if (Test-Path -LiteralPath $baseDirectory -PathType Container) {
                        $linkedFiles = Get-ChildItem -LiteralPath $baseDirectory -File -Recurse -Filter "*.cs" -ErrorAction SilentlyContinue
                        foreach ($linkedFile in $linkedFiles) {
                            $inputFileMap[$linkedFile.FullName.ToLowerInvariant()] = $linkedFile
                        }
                    }
                }
            }
            else {
                $linkedPath = [System.IO.Path]::GetFullPath((Join-Path $projectDirectory $includeValue))
                if (Test-Path -LiteralPath $linkedPath -PathType Leaf) {
                    $linkedFile = Get-Item -LiteralPath $linkedPath
                    $inputFileMap[$linkedFile.FullName.ToLowerInvariant()] = $linkedFile
                }
            }
        }

        # Directory.Build.props/targets can change compilation even when stored above the project folder.
        $ancestor = Get-Item -LiteralPath $projectDirectory
        while ($null -ne $ancestor) {
            foreach ($sharedName in @("Directory.Build.props", "Directory.Build.targets")) {
                $sharedPath = Join-Path $ancestor.FullName $sharedName
                if (Test-Path -LiteralPath $sharedPath -PathType Leaf) {
                    $sharedFile = Get-Item -LiteralPath $sharedPath
                    $inputFileMap[$sharedFile.FullName.ToLowerInvariant()] = $sharedFile
                }
            }
            if ([string]::Equals($ancestor.FullName.TrimEnd('\'), $ModRoot.TrimEnd('\'), [System.StringComparison]::OrdinalIgnoreCase)) {
                break
            }
            $ancestor = $ancestor.Parent
        }

        $newestInput = $null
        foreach ($inputFile in $inputFileMap.Values) {
            if ($null -eq $newestInput -or $inputFile.LastWriteTimeUtc -gt $newestInput.LastWriteTimeUtc) {
                $newestInput = $inputFile
            }
        }

        $dllFile = Get-Item -LiteralPath $dllPath
        if ($null -eq $newestInput) {
            return [pscustomobject]@{
                Status = "BUILD STATUS UNKNOWN"
                Detail = "비교할 프로젝트 입력 파일을 찾을 수 없음"
                Project = $ProjectPath
                Dll = $dllPath
            }
        }

        if ($newestInput.LastWriteTimeUtc -gt $dllFile.LastWriteTimeUtc) {
            $newestRelative = $newestInput.FullName
            if (Test-PathInsideRoot $newestInput.FullName $ModRoot) {
                $newestRelative = $newestInput.FullName.Substring($ModRoot.TrimEnd('\').Length).TrimStart('\')
            }
            return [pscustomobject]@{
                Status = "BUILD REQUIRED"
                Detail = "DLL보다 최근에 수정된 입력 파일: $newestRelative"
                Project = $ProjectPath
                Dll = $dllPath
            }
        }

        return [pscustomobject]@{
            Status = "BUILD UP TO DATE"
            Detail = "DLL이 모든 확인 대상 입력 파일보다 최신임"
            Project = $ProjectPath
            Dll = $dllPath
        }
    }
    catch {
        $detail = $_.Exception.Message
        if ($detail.Length -gt 220) { $detail = $detail.Substring(0, 220) }
        return [pscustomobject]@{
            Status = "BUILD STATUS UNKNOWN"
            Detail = "빌드 상태 확인 중 오류: $detail"
            Project = $ProjectPath
            Dll = $null
        }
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

        $buildStatus = Get-ProjectBuildStatus $projectRecord.Path $projectRecord.Arguments $root
        $buildStatuses.Add([pscustomobject]@{
            ModName = $folder.Name
            ProjectName = Split-Path -Leaf $projectRecord.Path
            Status = $buildStatus.Status
            Detail = $buildStatus.Detail
        })

        switch ($buildStatus.Status) {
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
        $message = "{0}: {1} / {2} - {3}" -f $status.Status, $status.ModName, $status.ProjectName, $status.Detail
        if ($status.Status -eq "BUILD REQUIRED") {
            Write-Host $message -ForegroundColor Yellow
        }
        elseif ($status.Status -eq "BUILD UP TO DATE") {
            Write-Host $message -ForegroundColor Green
        }
        else {
            Write-Host $message -ForegroundColor DarkYellow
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
) {
            $appendFramework = $false
        }
        if ($appendFramework -and $properties.ContainsKey("TargetFramework") -and
            -not [string]::IsNullOrWhiteSpace([string]$properties["TargetFramework"])) {
            $outputDirectory = Join-Path $outputDirectory ([string]$properties["TargetFramework"])
        }

        $assemblyName = [System.IO.Path]::GetFileNameWithoutExtension($ProjectPath)
        if ($properties.ContainsKey("AssemblyName") -and -not [string]::IsNullOrWhiteSpace([string]$properties["AssemblyName"])) {
            $assemblyName = [string]$properties["AssemblyName"]
        }
        $assemblyName = Expand-MSBuildValue $assemblyName $properties $projectDirectory
        if ($assemblyName.Contains('$(')) {
            return [pscustomobject]@{
                Status = "BUILD STATUS UNKNOWN"
                Detail = "AssemblyName 속성을 해석할 수 없음: $assemblyName"
                Project = $ProjectPath
                Dll = $null
            }
        }

        $dllPath = Join-Path $outputDirectory ($assemblyName + ".dll")
        if (-not (Test-Path -LiteralPath $dllPath -PathType Leaf)) {
            $relativeDll = $dllPath
            if (Test-PathInsideRoot $dllPath $ModRoot) {
                $relativeDll = $dllPath.Substring($ModRoot.TrimEnd('\').Length).TrimStart('\')
            }
            return [pscustomobject]@{
                Status = "BUILD REQUIRED"
                Detail = "빌드 DLL이 없음: $relativeDll"
                Project = $ProjectPath
                Dll = $dllPath
            }
        }

        $inputFileMap = @{}
        $projectFile = Get-Item -LiteralPath $ProjectPath
        $inputFileMap[$projectFile.FullName.ToLowerInvariant()] = $projectFile

        $projectInputs = Get-ChildItem -LiteralPath $projectDirectory -File -Recurse -ErrorAction SilentlyContinue |
            Where-Object {
                $_.FullName -notmatch '[\\/](\.git|bin|obj|packages|node_modules)[\\/]' -and
                $_.Extension -match '^(?i:\.cs|\.csproj|\.props|\.targets|\.resx)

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

            }

        foreach ($inputFile in $projectInputs) {
            $inputFileMap[$inputFile.FullName.ToLowerInvariant()] = $inputFile
        }

        # Include explicitly linked source files that live outside the project directory.
        foreach ($compileNode in $xml.SelectNodes("//*[local-name()='Compile'][@Include]")) {
            $includeValue = Expand-MSBuildValue $compileNode.GetAttribute("Include") $properties $projectDirectory
            if ($includeValue.Contains('$(')) { continue }
            $includeValue = $includeValue.Replace('/', '\')
            $wildcardIndex = $includeValue.IndexOfAny([char[]]@('*', '?'))

            if ($wildcardIndex -ge 0) {
                $prefix = $includeValue.Substring(0, $wildcardIndex)
                $lastSeparator = $prefix.LastIndexOf('\')
                if ($lastSeparator -ge 0) {
                    $basePart = $prefix.Substring(0, $lastSeparator)
                    if ([string]::IsNullOrWhiteSpace($basePart)) { $basePart = '.' }
                    $baseDirectory = [System.IO.Path]::GetFullPath((Join-Path $projectDirectory $basePart))
                    if (Test-Path -LiteralPath $baseDirectory -PathType Container) {
                        $linkedFiles = Get-ChildItem -LiteralPath $baseDirectory -File -Recurse -Filter "*.cs" -ErrorAction SilentlyContinue
                        foreach ($linkedFile in $linkedFiles) {
                            $inputFileMap[$linkedFile.FullName.ToLowerInvariant()] = $linkedFile
                        }
                    }
                }
            }
            else {
                $linkedPath = [System.IO.Path]::GetFullPath((Join-Path $projectDirectory $includeValue))
                if (Test-Path -LiteralPath $linkedPath -PathType Leaf) {
                    $linkedFile = Get-Item -LiteralPath $linkedPath
                    $inputFileMap[$linkedFile.FullName.ToLowerInvariant()] = $linkedFile
                }
            }
        }

        # Directory.Build.props/targets can change compilation even when stored above the project folder.
        $ancestor = Get-Item -LiteralPath $projectDirectory
        while ($null -ne $ancestor) {
            foreach ($sharedName in @("Directory.Build.props", "Directory.Build.targets")) {
                $sharedPath = Join-Path $ancestor.FullName $sharedName
                if (Test-Path -LiteralPath $sharedPath -PathType Leaf) {
                    $sharedFile = Get-Item -LiteralPath $sharedPath
                    $inputFileMap[$sharedFile.FullName.ToLowerInvariant()] = $sharedFile
                }
            }
            if ([string]::Equals($ancestor.FullName.TrimEnd('\'), $ModRoot.TrimEnd('\'), [System.StringComparison]::OrdinalIgnoreCase)) {
                break
            }
            $ancestor = $ancestor.Parent
        }

        $newestInput = $null
        foreach ($inputFile in $inputFileMap.Values) {
            if ($null -eq $newestInput -or $inputFile.LastWriteTimeUtc -gt $newestInput.LastWriteTimeUtc) {
                $newestInput = $inputFile
            }
        }

        $dllFile = Get-Item -LiteralPath $dllPath
        if ($null -eq $newestInput) {
            return [pscustomobject]@{
                Status = "BUILD STATUS UNKNOWN"
                Detail = "비교할 프로젝트 입력 파일을 찾을 수 없음"
                Project = $ProjectPath
                Dll = $dllPath
            }
        }

        if ($newestInput.LastWriteTimeUtc -gt $dllFile.LastWriteTimeUtc) {
            $newestRelative = $newestInput.FullName
            if (Test-PathInsideRoot $newestInput.FullName $ModRoot) {
                $newestRelative = $newestInput.FullName.Substring($ModRoot.TrimEnd('\').Length).TrimStart('\')
            }
            return [pscustomobject]@{
                Status = "BUILD REQUIRED"
                Detail = "DLL보다 최근에 수정된 입력 파일: $newestRelative"
                Project = $ProjectPath
                Dll = $dllPath
            }
        }

        return [pscustomobject]@{
            Status = "BUILD UP TO DATE"
            Detail = "DLL이 모든 확인 대상 입력 파일보다 최신임"
            Project = $ProjectPath
            Dll = $dllPath
        }
    }
    catch {
        $detail = $_.Exception.Message
        if ($detail.Length -gt 220) { $detail = $detail.Substring(0, 220) }
        return [pscustomobject]@{
            Status = "BUILD STATUS UNKNOWN"
            Detail = "빌드 상태 확인 중 오류: $detail"
            Project = $ProjectPath
            Dll = $null
        }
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
