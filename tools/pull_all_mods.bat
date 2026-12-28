@echo off
chcp 65001 >nul
rem This script may live in the Mods folder, Mods\RimWorldModBase, or
rem Mods\RimWorldModBase\tools. Either way, the Mods folder is used as
rem the root: repos are its subfolders and log files are written there.
for %%I in ("%~dp0.") do set "SCRIPT_LEAF=%%~nxI"
if /I "%SCRIPT_LEAF%"=="tools" (cd /d "%~dp0..\..") else if /I "%SCRIPT_LEAF%"=="RimWorldModBase" (cd /d "%~dp0..") else (cd /d "%~dp0")
echo Mods root: %CD%
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference='Continue';" ^
  "$root=(Get-Location).Path;" ^
  "$log=Join-Path $root 'pull_log.txt';" ^
  "$repos=@(Get-ChildItem -Directory | Where-Object { Test-Path (Join-Path $_.FullName '.git') });" ^
  "Write-Host ('Repos: '+$repos.Count+' (parallel, max 8 at a time)');" ^
  "$jobs=@(); $results=@();" ^
  "foreach($r in $repos){" ^
  "  while((Get-Job -State Running).Count -ge 8){ Start-Sleep -Milliseconds 200 };" ^
  "  $jobs+=Start-Job -ArgumentList $r.FullName,$r.Name -ScriptBlock {" ^
  "    param($path,$name);" ^
  "    $before=(git -C $path rev-parse --short HEAD 2>$null);" ^
  "    git -C $path rev-parse --abbrev-ref --symbolic-full-name '@{u}' >$null 2>&1;" ^
  "    if($LASTEXITCODE -ne 0){ return '[SKIP] '+$name+' (no upstream)' };" ^
  "    $out=cmd /c ('git -C \"'+$path+'\" pull --no-rebase --no-edit 2>&1') | Out-String;" ^
  "    if($LASTEXITCODE -ne 0){" ^
  "      if(Test-Path (Join-Path $path '.git\MERGE_HEAD')){" ^
  "        $conf=git -C $path diff --name-only --diff-filter=U;" ^
  "        git -C $path merge --abort;" ^
  "        $detail=(($out.Trim() -split \"`n\") | ForEach-Object { '    ['+$name+'] '+$_ }) -join \"`n\";" ^
  "        return ('[CONFLICT] '+$name+' :: '+($conf -join ', ')+\"`n\"+$detail)" ^
  "      } else { $detail=(($out.Trim() -split \"`n\") | ForEach-Object { '    ['+$name+'] '+$_ }) -join \"`n\"; return ('[FAILED] '+$name+' :: '+(($out -split \"`n\" | Where-Object {$_ -match '\S'} | Select-Object -Last 1))+\"`n\"+$detail) }" ^
  "    };" ^
  "    $after=(git -C $path rev-parse --short HEAD 2>$null);" ^
  "    if($before -eq $after){ return '[UP-TO-DATE] '+$name+' ('+$after+')' }" ^
  "    else {" ^
  "      $n=(git -C $path rev-list --count ($before+'..'+$after) 2>$null);" ^
  "      $commits=git -C $path log --oneline --no-decorate ($before+'..'+$after) 2>$null;" ^
  "      $stat=git -C $path diff --stat ($before+'..'+$after) 2>$null;" ^
  "      $detail=@('    ['+$name+'] commits:')+@($commits | ForEach-Object { '    ['+$name+'] '+$_ })+@('    ['+$name+'] files:')+@($stat | ForEach-Object { '    ['+$name+'] '+$_ });" ^
  "      return ('[UPDATED] '+$name+' (+'+$n+' commits, '+$before+' -> '+$after+')'+\"`n\"+($detail -join \"`n\"))" ^
  "    }" ^
  "  }" ^
  "};" ^
  "$results=$jobs | Wait-Job | Receive-Job;" ^
  "$jobs | Remove-Job;" ^
  "$results=@($results | Sort-Object);" ^
  "$upd=@($results | Where-Object {$_ -like '[[]UPDATED]*'});" ^
  "$same=@($results | Where-Object {$_ -like '[[]UP-TO-DATE]*'});" ^
  "$prob=@($results | Where-Object {$_ -notlike '[[]UPDATED]*' -and $_ -notlike '[[]UP-TO-DATE]*'});" ^
  "$lines=@();" ^
  "$lines+='--- UP-TO-DATE (nothing pulled): '+$same.Count+' ---';" ^
  "if($same.Count -gt 0){ $lines+=$same } else { $lines+='(none)' };" ^
  "$lines+='--- UPDATED (pulled new commits): '+$upd.Count+' ---';" ^
  "if($upd.Count -gt 0){ $lines+=$upd } else { $lines+='(none)' };" ^
  "$lines+='--- PROBLEMS (conflict/failed/skip): '+$prob.Count+' ---';" ^
  "if($prob.Count -gt 0){ $lines+=$prob } else { $lines+='(none)' };" ^
  "$summary='Done. UPDATED='+$upd.Count+' UP-TO-DATE='+$same.Count+' PROBLEMS='+$prob.Count;" ^
  "$lines+=$summary;" ^
  "$lines | ForEach-Object { Write-Host (($_ -split \"`n\")[0]) };" ^
  "@('Pull log '+(Get-Date)) + $lines | Set-Content -Encoding UTF8 $log"
pause
