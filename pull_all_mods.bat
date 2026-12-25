@echo off
chcp 65001 >nul
rem This script may live in the Mods folder or in Mods\RimWorldModBase.
rem Either way, the Mods folder is used as the root: repos are its subfolders
rem and log files are written there, not inside RimWorldModBase.
for %%I in ("%~dp0.") do set "SCRIPT_LEAF=%%~nxI"
if /I "%SCRIPT_LEAF%"=="RimWorldModBase" (cd /d "%~dp0..") else (cd /d "%~dp0")
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference='Continue';" ^
  "$root=(Get-Location).Path;" ^
  "$log=Join-Path $root 'pull_log.txt';" ^
  "$repos=Get-ChildItem -Directory | Where-Object { Test-Path (Join-Path $_.FullName '.git') };" ^
  "Write-Host ('Repos: '+$repos.Count+' (parallel, max 8 at a time)');" ^
  "$jobs=@(); $results=@();" ^
  "foreach($r in $repos){" ^
  "  while((Get-Job -State Running).Count -ge 8){ Start-Sleep -Milliseconds 200 };" ^
  "  $jobs+=Start-Job -ArgumentList $r.FullName,$r.Name -ScriptBlock {" ^
  "    param($path,$name);" ^
  "    $before=(git -C $path rev-parse --short HEAD 2>$null);" ^
  "    git -C $path rev-parse --abbrev-ref --symbolic-full-name '@{u}' >$null 2>&1;" ^
  "    if($LASTEXITCODE -ne 0){ return '[SKIP] '+$name+' (no upstream)' };" ^
  "    $out=git -C $path pull --no-rebase --no-edit 2>&1 | Out-String;" ^
  "    if($LASTEXITCODE -ne 0){" ^
  "      if(Test-Path (Join-Path $path '.git\MERGE_HEAD')){" ^
  "        $conf=git -C $path diff --name-only --diff-filter=U;" ^
  "        git -C $path merge --abort;" ^
  "        return '[CONFLICT] '+$name+' :: '+($conf -join ', ')" ^
  "      } else { return '[FAILED] '+$name+' :: '+(($out -split \"`n\" | Where-Object {$_ -match '\S'} | Select-Object -Last 1)) }" ^
  "    };" ^
  "    $after=(git -C $path rev-parse --short HEAD 2>$null);" ^
  "    if($before -eq $after){ return '[OK] '+$name+' (up to date '+$after+')' }" ^
  "    else { return '[OK] '+$name+' (pulled '+$before+' -> '+$after+')' }" ^
  "  }" ^
  "};" ^
  "$results=$jobs | Wait-Job | Receive-Job;" ^
  "$jobs | Remove-Job;" ^
  "$results=$results | Sort-Object;" ^
  "$results | ForEach-Object { Write-Host $_ };" ^
  "$ok=($results | Where-Object {$_ -like '[[]OK]*'}).Count;" ^
  "$cf=($results | Where-Object {$_ -like '[[]CONFLICT]*'}).Count;" ^
  "$fl=($results | Where-Object {$_ -like '[[]FAILED]*'}).Count;" ^
  "$sk=($results | Where-Object {$_ -like '[[]SKIP]*'}).Count;" ^
  "$summary='Done. OK='+$ok+' CONFLICT='+$cf+' FAILED='+$fl+' SKIP='+$sk;" ^
  "Write-Host $summary;" ^
  "@('Pull log '+(Get-Date)) + $results + $summary | Set-Content -Encoding UTF8 $log"
pause
