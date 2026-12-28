@echo off
chcp 65001 >nul
rem This script may live in the Mods folder, Mods\RimWorldModBase, or
rem Mods\RimWorldModBase\tools. Either way, the Mods folder is used as
rem the root: repos are its subfolders and log files are written there.
rem (The tools case was missing here, so running it from tools found
rem  0 repos: no subfolder of tools contains a .git folder.)
rem Relative paths only, based on this script's own folder (%~dp0).
for %%I in ("%~dp0.") do set "SCRIPT_LEAF=%%~nxI"
if /I "%SCRIPT_LEAF%"=="tools" (cd /d "%~dp0..\..") else if /I "%SCRIPT_LEAF%"=="RimWorldModBase" (cd /d "%~dp0..") else (cd /d "%~dp0")
echo Script: %~f0
echo Mods root: %CD%
echo.

echo WARNING: FORCE PULL
echo Every git repo in the Mods folder will be fetched and reset --hard to its upstream branch.
echo Local commits that are not on the upstream, and changes to tracked files, will be DISCARDED.
echo Untracked files are kept, except an untracked file at a path that exists upstream will be overwritten.
echo Repos with no upstream or a detached HEAD are skipped.
echo.
if /I "%~1"=="/y" goto :run
set /p "CONFIRM=Type YES to continue: "
if /I "%CONFIRM%"=="YES" goto :run
echo Cancelled.
pause
exit /b 1

:run
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference='Continue';" ^
  "$root=(Get-Location).Path;" ^
  "$log=Join-Path $root 'force_pull_log.txt';" ^
  "$repos=@(Get-ChildItem -Directory | Where-Object { Test-Path (Join-Path $_.FullName '.git') });" ^
  "Write-Host ('Repos: '+$repos.Count+' (force pull, parallel, max 8 at a time)');" ^
  "$jobs=@(); $results=@();" ^
  "foreach($r in $repos){" ^
  "  while((Get-Job -State Running).Count -ge 8){ Start-Sleep -Milliseconds 200 };" ^
  "  $jobs+=Start-Job -ArgumentList $r.FullName,$r.Name -ScriptBlock {" ^
  "    param($path,$name);" ^
  "    $before=(git -C $path rev-parse --short HEAD 2>$null);" ^
  "    $branch=(git -C $path symbolic-ref --short -q HEAD 2>$null);" ^
  "    if($LASTEXITCODE -ne 0 -or -not $branch){ return '[SKIP] '+$name+' (detached HEAD)' };" ^
  "    $upstream=(git -C $path rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>$null);" ^
  "    if($LASTEXITCODE -ne 0 -or -not $upstream){ return '[SKIP] '+$name+' (no upstream)' };" ^
  "    $remote=(git -C $path config --get ('branch.'+$branch+'.remote') 2>$null);" ^
  "    if(-not $remote){ $remote=($upstream -split '/')[0] };" ^
  "    $out=git -C $path fetch --prune $remote 2>&1 | Out-String;" ^
  "    if($LASTEXITCODE -ne 0){ return '[FAILED] '+$name+' fetch :: '+(($out -split \"`n\" | Where-Object {$_ -match '\S'} | Select-Object -Last 1)) };" ^
  "    $ahead=[int](git -C $path rev-list --count '@{u}..HEAD' 2>$null);" ^
  "    $dirty=@(git -C $path status --porcelain --untracked-files=no 2>$null).Count;" ^
  "    $gitDir=(git -C $path rev-parse --git-dir 2>$null);" ^
  "    if($gitDir -and -not [IO.Path]::IsPathRooted($gitDir)){ $gitDir=Join-Path $path $gitDir };" ^
  "    if($gitDir -and (Test-Path (Join-Path $gitDir 'MERGE_HEAD'))){ git -C $path merge --abort 2>$null };" ^
  "    if($gitDir -and ((Test-Path (Join-Path $gitDir 'rebase-merge')) -or (Test-Path (Join-Path $gitDir 'rebase-apply')))){ git -C $path rebase --abort 2>$null };" ^
  "    if($gitDir -and (Test-Path (Join-Path $gitDir 'CHERRY_PICK_HEAD'))){ git -C $path cherry-pick --abort 2>$null };" ^
  "    $out=git -C $path reset --hard '@{u}' 2>&1 | Out-String;" ^
  "    if($LASTEXITCODE -ne 0){ return '[FAILED] '+$name+' reset :: '+(($out -split \"`n\" | Where-Object {$_ -match '\S'} | Select-Object -Last 1)) };" ^
  "    $after=(git -C $path rev-parse --short HEAD 2>$null);" ^
  "    if($before -eq $after -and $ahead -eq 0 -and $dirty -eq 0){ return '[OK] '+$name+' (up to date '+$after+')' }" ^
  "    else { return '[FORCE] '+$name+' ('+$before+' -> '+$after+', discarded local commits: '+$ahead+', tracked changes: '+$dirty+')' }" ^
  "  }" ^
  "};" ^
  "$results=$jobs | Wait-Job | Receive-Job;" ^
  "$jobs | Remove-Job;" ^
  "$results=@($results | Sort-Object);" ^
  "$results | ForEach-Object { Write-Host $_ };" ^
  "$ok=($results | Where-Object {$_ -like '[[]OK]*'}).Count;" ^
  "$fo=($results | Where-Object {$_ -like '[[]FORCE]*'}).Count;" ^
  "$fl=($results | Where-Object {$_ -like '[[]FAILED]*'}).Count;" ^
  "$sk=($results | Where-Object {$_ -like '[[]SKIP]*'}).Count;" ^
  "$summary='Done. OK='+$ok+' FORCE='+$fo+' FAILED='+$fl+' SKIP='+$sk;" ^
  "Write-Host $summary;" ^
  "@('Force pull log '+(Get-Date)) + $results + $summary | Set-Content -Encoding UTF8 $log"
pause
