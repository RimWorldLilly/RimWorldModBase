@echo off
chcp 65001 >nul
rem This script may live in the Mods folder, Mods\RimWorldModBase, or
rem Mods\RimWorldModBase\tools. Relative paths only (%~dp0 based).
rem Either way, the Mods folder is used as the root: repos are its subfolders
rem and log files are written there, not inside RimWorldModBase.
for %%I in ("%~dp0.") do set "SCRIPT_LEAF=%%~nxI"
if /I "%SCRIPT_LEAF%"=="tools" (cd /d "%~dp0..\..") else if /I "%SCRIPT_LEAF%"=="RimWorldModBase" (cd /d "%~dp0..") else (cd /d "%~dp0")
echo Mods root: %CD%

rem Bulk push for every git repo in the Mods folder that is ahead of its upstream
rem (parallel, max 8). Usage: push_all_mods.bat [/y]
rem   /y: skip the YES confirmation (the push list is still printed).
rem Repos that are up to date are skipped. Detached HEAD is skipped.
rem A repo with no upstream but an origin remote is pushed with -u origin <branch>.
rem A repo that has diverged from its upstream is skipped (pull first).
rem Uncommitted changes are not pushed; they are only noted in the list.
rem This never force-pushes. Results are shown PUSH, SKIP, then FAILED last.

set "PUSH_YES="
if /I "%~1"=="/y" set "PUSH_YES=1"

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference='Continue';" ^
  "$root=(Get-Location).Path;" ^
  "$log=Join-Path $root 'push_log.txt';" ^
  "$repos=@(Get-ChildItem -Directory | Where-Object { Test-Path (Join-Path $_.FullName '.git') });" ^
  "Write-Host ('Repos: '+$repos.Count+' (bulk push, parallel, max 8 at a time)');" ^
  "$targets=@(); $results=@(); $uptodate=0;" ^
  "foreach($r in $repos){" ^
  "  $branch=(git -C $r.FullName symbolic-ref --short -q HEAD 2>$null);" ^
  "  if($LASTEXITCODE -ne 0 -or -not $branch){ $results+='[SKIP] '+$r.Name+' (detached HEAD)'; continue };" ^
  "  $dirty=@(git -C $r.FullName status --porcelain 2>$null).Count;" ^
  "  $upstream=(git -C $r.FullName rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>$null);" ^
  "  if($LASTEXITCODE -ne 0 -or -not $upstream){" ^
  "    git -C $r.FullName remote get-url origin >$null 2>&1;" ^
  "    if($LASTEXITCODE -ne 0){ $results+='[SKIP] '+$r.Name+' (no upstream, no origin)'; continue };" ^
  "    $targets+=[pscustomobject]@{ Path=$r.FullName; Name=$r.Name; Branch=$branch; Upstream=('origin/'+$branch); Ahead=-1; Dirty=$dirty; HasUpstream=$false };" ^
  "    continue" ^
  "  };" ^
  "  $counts=((git -C $r.FullName rev-list --left-right --count '@{u}...HEAD' 2>$null) -split '\s+');" ^
  "  $behind=[int]$counts[0]; $ahead=[int]$counts[1];" ^
  "  if($ahead -eq 0){ $uptodate++; continue };" ^
  "  if($behind -gt 0){ $results+='[SKIP] '+$r.Name+' (diverged: ahead '+$ahead+', behind '+$behind+' - pull first)'; continue };" ^
  "  $targets+=[pscustomobject]@{ Path=$r.FullName; Name=$r.Name; Branch=$branch; Upstream=$upstream; Ahead=$ahead; Dirty=$dirty; HasUpstream=$true }" ^
  "};" ^
  "if($targets.Count -eq 0){" ^
  "  Write-Host 'Nothing to push.';" ^
  "  $results | Sort-Object | ForEach-Object { Write-Host $_ };" ^
  "  Write-Host ('Up to date: '+$uptodate);" ^
  "  return" ^
  "};" ^
  "Write-Host ('Repos to push: '+$targets.Count);" ^
  "$targets | ForEach-Object { $note=''; if($_.Ahead -lt 0){ $note=' (new upstream)' } else { $note=' ('+$_.Ahead+' commits)' }; if($_.Dirty -gt 0){ $note+=' [uncommitted changes: '+$_.Dirty+' - not pushed]' }; Write-Host ('  '+$_.Name+' '+$_.Branch+' -> '+$_.Upstream+$note) };" ^
  "Write-Host ('Up to date skipped: '+$uptodate);" ^
  "if($env:PUSH_YES -ne '1'){" ^
  "  $confirm=Read-Host 'Type YES to push'; if($confirm -ne 'YES'){ Write-Host 'Cancelled.'; return }" ^
  "};" ^
  "$jobs=@();" ^
  "foreach($r in $targets){" ^
  "  while((Get-Job -State Running).Count -ge 8){ Start-Sleep -Milliseconds 200 };" ^
  "  $jobs+=Start-Job -ArgumentList $r.Path,$r.Name,$r.Branch,$r.Upstream,$r.Ahead,$r.HasUpstream -ScriptBlock {" ^
  "    param($path,$name,$branch,$upstream,$ahead,$hasUpstream);" ^
  "    if($hasUpstream){ $out=git -C $path push 2>&1 | Out-String }" ^
  "    else { $out=git -C $path push -u origin $branch 2>&1 | Out-String };" ^
  "    if($LASTEXITCODE -ne 0){ return '[FAILED] '+$name+' push :: '+(($out -split \"`n\" | Where-Object {$_ -match '\S'} | Select-Object -Last 1)) };" ^
  "    $hash=(git -C $path rev-parse --short HEAD 2>$null);" ^
  "    $left=[int](git -C $path rev-list --count '@{u}..HEAD' 2>$null);" ^
  "    if($left -ne 0){ return '[FAILED] '+$name+' push :: still ahead by '+$left };" ^
  "    if($ahead -lt 0){ return '[PUSH] '+$name+' '+$branch+' -> '+$upstream+' (new upstream, '+$hash+')' }" ^
  "    else { return '[PUSH] '+$name+' '+$branch+' -> '+$upstream+' ('+$ahead+' commits, '+$hash+')' }" ^
  "  }" ^
  "};" ^
  "if($jobs.Count -gt 0){ $results+=@($jobs | Wait-Job | Receive-Job); $jobs | Remove-Job };" ^
  "$results=@($results | Sort-Object @{Expression={ if($_ -like '[[]FAILED]*'){2} elseif($_ -like '[[]SKIP]*'){1} else {0} }}, @{Expression={$_}});" ^
  "$results | ForEach-Object { Write-Host $_ };" ^
  "$pu=($results | Where-Object {$_ -like '[[]PUSH]*'}).Count;" ^
  "$fl=($results | Where-Object {$_ -like '[[]FAILED]*'}).Count;" ^
  "$sk=($results | Where-Object {$_ -like '[[]SKIP]*'}).Count;" ^
  "$summary='Done. PUSH='+$pu+' FAILED='+$fl+' SKIP='+$sk+' UPTODATE='+$uptodate;" ^
  "Write-Host $summary;" ^
  "@('Push log '+(Get-Date)) + $results + $summary | Set-Content -Encoding UTF8 $log"
pause
