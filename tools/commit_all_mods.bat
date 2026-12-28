@echo off
chcp 65001 >nul
rem This script may live in the Mods folder, Mods\RimWorldModBase, or
rem Mods\RimWorldModBase\tools. Relative paths only (%~dp0 based).
rem Either way, the Mods folder is used as the root: repos are its subfolders
rem and log files are written there, not inside RimWorldModBase.
for %%I in ("%~dp0.") do set "SCRIPT_LEAF=%%~nxI"
if /I "%SCRIPT_LEAF%"=="tools" (cd /d "%~dp0..\..") else if /I "%SCRIPT_LEAF%"=="RimWorldModBase" (cd /d "%~dp0..") else (cd /d "%~dp0")
echo Mods root: %CD%

rem Bulk commit for every changed git repo in the Mods folder (parallel, max 8).
rem Usage: commit_all_mods.bat "commit message" [/y]
rem   No message argument: you are asked for one message used for all repos.
rem   Blank message: Update
rem   /y: skip the YES confirmation (the changed-repo list is still printed).
rem Only repos with changes are committed. Clean repos are skipped.
rem For a repo with About\About.xml <modVersion>X.Y.Z</modVersion>, the version
rem becomes X.Y.(commit count + 1) and CHANGELOG.txt gets a new top entry
rem "vX.Y.Z" followed by "- <message>", unless that version is already on top.
rem Repos without modVersion are committed as-is, with no version bump.
rem Repos with merge conflicts or a detached HEAD are skipped.
rem This commits only. It does not push.

set "COMMIT_MSG="
set "COMMIT_YES="
if /I "%~1"=="/y" set "COMMIT_YES=1"
if /I "%~2"=="/y" set "COMMIT_YES=1"
if not "%~1"=="" if /I not "%~1"=="/y" set "COMMIT_MSG=%~1"
if not defined COMMIT_MSG set /p "COMMIT_MSG=Commit message (blank = Update): "

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference='Continue';" ^
  "$root=(Get-Location).Path;" ^
  "$log=Join-Path $root 'commit_log.txt';" ^
  "$msg=$env:COMMIT_MSG; if(-not $msg){ $msg='Update' };" ^
  "$repos=@(Get-ChildItem -Directory | Where-Object { Test-Path (Join-Path $_.FullName '.git') });" ^
  "Write-Host ('Repos: '+$repos.Count+' (bulk commit, parallel, max 8 at a time)');" ^
  "$changed=@(); $clean=0; $results=@();" ^
  "foreach($r in $repos){" ^
  "  $status=@(git -C $r.FullName status --porcelain 2>$null);" ^
  "  if($LASTEXITCODE -ne 0){ $results+='[FAILED] '+$r.Name+' status'; continue };" ^
  "  if($status.Count -eq 0){ $clean++; continue };" ^
  "  $conflict=(@($status | Where-Object { $_ -match '^(DD|AU|UD|UA|DU|AA|UU) ' }).Count -gt 0);" ^
  "  $changed+=[pscustomobject]@{ Path=$r.FullName; Name=$r.Name; Files=$status.Count; Conflict=$conflict }" ^
  "};" ^
  "if($changed.Count -eq 0){ Write-Host 'No changed repos. Nothing to commit.'; Write-Host ('Clean repos skipped: '+$clean); return };" ^
  "Write-Host ('Changed repos: '+$changed.Count);" ^
  "$changed | ForEach-Object { $note=''; if($_.Conflict){ $note=' [CONFLICT - will skip]' }; Write-Host ('  '+$_.Name+' ('+$_.Files+' files)'+$note) };" ^
  "Write-Host ('Clean repos skipped: '+$clean);" ^
  "Write-Host ('Commit message: '+$msg);" ^
  "Write-Host 'modVersion PATCH will be set to commit count + 1 and CHANGELOG.txt updated, where About.xml has modVersion.';" ^
  "if($env:COMMIT_YES -ne '1'){" ^
  "  $confirm=Read-Host 'Type YES to commit'; if($confirm -ne 'YES'){ Write-Host 'Cancelled.'; return }" ^
  "};" ^
  "$jobs=@();" ^
  "foreach($r in $changed){" ^
  "  if($r.Conflict){ $results+='[SKIP] '+$r.Name+' (merge conflict)'; continue };" ^
  "  while((Get-Job -State Running).Count -ge 8){ Start-Sleep -Milliseconds 200 };" ^
  "  $jobs+=Start-Job -ArgumentList $r.Path,$r.Name,$msg -ScriptBlock {" ^
  "    param($path,$name,$msg);" ^
  "    $branch=(git -C $path symbolic-ref --short -q HEAD 2>$null);" ^
  "    if($LASTEXITCODE -ne 0 -or -not $branch){ return '[SKIP] '+$name+' (detached HEAD)' };" ^
  "    $versionNote='no version bump';" ^
  "    $about=Join-Path $path 'About\About.xml';" ^
  "    if(Test-Path $about){" ^
  "      $text=[IO.File]::ReadAllText($about);" ^
  "      $m=[regex]::Match($text,'<modVersion[^>]*>\s*(\d+)\.(\d+)\.(\d+)\s*</modVersion>');" ^
  "      if($m.Success){" ^
  "        $major=[int]$m.Groups[1].Value; $minor=[int]$m.Groups[2].Value;" ^
  "        $oldVersion=$m.Groups[1].Value+'.'+$m.Groups[2].Value+'.'+$m.Groups[3].Value;" ^
  "        $changelog=Join-Path $path 'CHANGELOG.txt';" ^
  "        $oldLog=''; if(Test-Path $changelog){ $oldLog=[IO.File]::ReadAllText($changelog) };" ^
  "        $cm=[regex]::Match($oldLog,'^\s*v(\d+)\.(\d+)\.');" ^
  "        if($cm.Success){" ^
  "          $cMajor=[int]$cm.Groups[1].Value; $cMinor=[int]$cm.Groups[2].Value;" ^
  "          if($cMajor -gt $major -or ($cMajor -eq $major -and $cMinor -gt $minor)){ $major=$cMajor; $minor=$cMinor }" ^
  "        };" ^
  "        $count=[int](git -C $path rev-list --count HEAD 2>$null);" ^
  "        $newVersion=[string]$major+'.'+[string]$minor+'.'+[string]($count+1);" ^
  "        $rx=New-Object regex '(<modVersion[^>]*>)\s*\d+\.\d+\.\d+\s*(</modVersion>)';" ^
  "        $newText=$rx.Replace($text,'${1}'+$newVersion+'${2}',1);" ^
  "        [IO.File]::WriteAllText($about,$newText,(New-Object System.Text.UTF8Encoding($false)));" ^
  "        if($oldLog -notmatch ('(?m)^v'+[regex]::Escape($newVersion)+'\s*$')){" ^
  "          $nl=\"`n\"; if($oldLog.Contains(\"`r`n\")){ $nl=\"`r`n\" };" ^
  "          $entry='v'+$newVersion+$nl+'- '+$msg+$nl+$nl;" ^
  "          [IO.File]::WriteAllText($changelog,$entry+$oldLog,(New-Object System.Text.UTF8Encoding($false)))" ^
  "        };" ^
  "        $versionNote=$oldVersion+' -> '+$newVersion" ^
  "      }" ^
  "    };" ^
  "    $out=git -C $path add -A 2>&1 | Out-String;" ^
  "    if($LASTEXITCODE -ne 0){ return '[FAILED] '+$name+' add :: '+(($out -split \"`n\" | Where-Object {$_ -match '\S'} | Select-Object -Last 1)) };" ^
  "    git -C $path diff --cached --quiet;" ^
  "    if($LASTEXITCODE -eq 0){ return '[SKIP] '+$name+' (nothing staged)' };" ^
  "    $files=@(git -C $path diff --cached --name-only).Count;" ^
  "    $out=git -C $path commit -m $msg 2>&1 | Out-String;" ^
  "    if($LASTEXITCODE -ne 0){ return '[FAILED] '+$name+' commit :: '+(($out -split \"`n\" | Where-Object {$_ -match '\S'} | Select-Object -Last 1)) };" ^
  "    $hash=(git -C $path rev-parse --short HEAD 2>$null);" ^
  "    return '[COMMIT] '+$name+' '+$versionNote+' ('+$hash+', '+$files+' files)'" ^
  "  }" ^
  "};" ^
  "if($jobs.Count -gt 0){ $results+=@($jobs | Wait-Job | Receive-Job); $jobs | Remove-Job };" ^
  "$results=@($results | Sort-Object);" ^
  "$results | ForEach-Object { Write-Host $_ };" ^
  "$co=($results | Where-Object {$_ -like '[[]COMMIT]*'}).Count;" ^
  "$fl=($results | Where-Object {$_ -like '[[]FAILED]*'}).Count;" ^
  "$sk=($results | Where-Object {$_ -like '[[]SKIP]*'}).Count;" ^
  "$summary='Done. COMMIT='+$co+' FAILED='+$fl+' SKIP='+$sk+' CLEAN='+$clean+' (not pushed)';" ^
  "Write-Host $summary;" ^
  "@('Commit log '+(Get-Date)+' message: '+$msg) + $results + $summary | Set-Content -Encoding UTF8 $log"
pause
