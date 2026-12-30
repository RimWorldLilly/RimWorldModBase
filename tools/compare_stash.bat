@echo off
chcp 65001 >nul
cd /d "%~dp0.."
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$files=@('tools/check_workshop_versions.py','tools/upload_workshop_diff.bat','tools/workshop_upload_log.txt','tools/workshop_version_report.csv','tools/workshop_version_report.txt');" ^
  "$out=@();" ^
  "foreach($f in $files){ " ^
  "  $stash=(git rev-parse ('stash@{0}:'+$f) 2>$null);" ^
  "  $head=(git rev-parse ('HEAD:'+$f) 2>$null); if($LASTEXITCODE -ne 0){ $head='(none)' };" ^
  "  if(Test-Path $f){ $cur=(git hash-object $f) } else { $cur='(missing)' };" ^
  "  $same=($stash -eq $cur);" ^
  "  $out+=($f+' | stash=current: '+$same+' | stash='+$stash+' current='+$cur+' head='+$head)" ^
  "};" ^
  "$out | ForEach-Object { Write-Host $_ };" ^
  "$out | Set-Content -Encoding UTF8 '..\stash_compare.txt'"
pause
