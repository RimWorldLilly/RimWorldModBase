@echo off
chcp 65001 >nul
rem Scan every repo in the Mods folder for git stashes.
rem Works from Mods, RimWorldModBase, or RimWorldModBase\tools.
for %%I in ("%~dp0.") do set "SCRIPT_LEAF=%%~nxI"
if /I "%SCRIPT_LEAF%"=="tools" (cd /d "%~dp0..\..") else if /I "%SCRIPT_LEAF%"=="RimWorldModBase" (cd /d "%~dp0..") else (cd /d "%~dp0")
echo Mods root: %CD%
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$root=(Get-Location).Path;" ^
  "$log=Join-Path $root 'stash_report.txt';" ^
  "$repos=@(Get-ChildItem -Directory | Where-Object { Test-Path (Join-Path $_.FullName '.git') });" ^
  "$out=@(); $found=0;" ^
  "foreach($r in $repos){ " ^
  "  $list=@(git -C $r.FullName stash list 2>$null);" ^
  "  if($list.Count -eq 0){ continue };" ^
  "  $found++;" ^
  "  $out+=''; $out+=('=== '+$r.Name+' ('+$list.Count+' stash) ===');" ^
  "  $out+=$list;" ^
  "  for($i=0;$i -lt $list.Count;$i++){ " ^
  "    $out+=('--- stash@{'+$i+'} changed files ---');" ^
  "    $out+=@(git -C $r.FullName stash show --name-status ('stash@{'+$i+'}') 2>$null);" ^
  "    $untracked=@(git -C $r.FullName ls-tree -r --name-only ('stash@{'+$i+'}^3') 2>$null);" ^
  "    if($untracked.Count -gt 0){ $out+='--- untracked files ---'; $out+=$untracked }" ^
  "  }" ^
  "};" ^
  "$summary='Repos scanned: '+$repos.Count+', with stash: '+$found;" ^
  "Write-Host $summary;" ^
  "$out | ForEach-Object { Write-Host $_ };" ^
  "@($summary)+$out | Set-Content -Encoding UTF8 $log;" ^
  "Write-Host ''; Write-Host ('Report: '+$log)"
pause
