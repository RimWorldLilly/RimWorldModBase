@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion
title Find unrestored stash / staged changes

rem --- Resolve Mods root relative to this script ---
rem Works when placed in: Mods, RimWorldModBase, or RimWorldModBase\tools
set "MODS="
if exist "%~dp0RimWorldModBase\tools" set "MODS=%~dp0."
if not defined MODS if exist "%~dp0tools\pull_all_mods.bat" set "MODS=%~dp0.."
if not defined MODS if exist "%~dp0..\..\RimWorldModBase\tools" set "MODS=%~dp0..\.."
if not defined MODS (
  echo Could not find the Mods folder relative to this script.
  echo Put this .bat in the Mods folder or in RimWorldModBase\tools and run it again.
  pause
  exit /b 1
)
for %%I in ("%MODS%") do set "MODS=%%~fI"
set "REPORT=%~dp0stash_report.txt"

echo Mods root: %MODS%
echo Scanning every mod repo for stash entries and staged files...
echo.

> "%REPORT%" echo Unrestored stash / staged scan
>>"%REPORT%" echo Mods root: %MODS%
>>"%REPORT%" echo Date: %DATE% %TIME%
>>"%REPORT%" echo.

set /a FOUND=0
for /d %%D in ("%MODS%\*") do (
  if exist "%%D\.git" call :scan "%%D"
)

>>"%REPORT%" echo.
>>"%REPORT%" echo Repos with stash or staged files: %FOUND%
echo.
echo Done. Repos with stash or staged files: %FOUND%
echo Report saved next to this script: stash_report.txt
echo Upload stash_report.txt here and I will pinpoint what to restore.
pause
exit /b 0

:scan
set "REPO=%~1"
for %%I in ("%REPO%") do set "NAME=%%~nxI"

set /a STASHCOUNT=0
for /f %%C in ('git -C "%REPO%" stash list 2^>nul ^| find /c /v ""') do set /a STASHCOUNT=%%C

set /a STAGEDCOUNT=0
for /f %%C in ('git -C "%REPO%" diff --cached --name-only 2^>nul ^| find /c /v ""') do set /a STAGEDCOUNT=%%C

if %STASHCOUNT%==0 if %STAGEDCOUNT%==0 goto :eof

set /a FOUND+=1
echo [%NAME%] stash=%STASHCOUNT% staged=%STAGEDCOUNT%
>>"%REPORT%" echo ============================================================
>>"%REPORT%" echo [%NAME%]
>>"%REPORT%" echo Path: %REPO%
for /f "delims=" %%B in ('git -C "%REPO%" branch --show-current 2^>nul') do >>"%REPORT%" echo Branch: %%B

if %STASHCOUNT% GTR 0 (
  >>"%REPORT%" echo.
  >>"%REPORT%" echo -- Stash entries ^(not restored yet^) --
  git -C "%REPO%" stash list --format="%%gd  %%ci  %%gs" >>"%REPORT%" 2>nul
  for /f "tokens=1 delims=:" %%S in ('git -C "%REPO%" stash list 2^>nul') do (
    >>"%REPORT%" echo.
    >>"%REPORT%" echo   Files in %%S :
    git -C "%REPO%" stash show --name-status "%%S" >>"%REPORT%" 2>nul
    git -C "%REPO%" stash show --include-untracked --name-status "%%S" >>"%REPORT%" 2>nul
  )
)

if %STAGEDCOUNT% GTR 0 (
  >>"%REPORT%" echo.
  >>"%REPORT%" echo -- Currently staged files ^(index, not committed^) --
  git -C "%REPO%" diff --cached --name-status >>"%REPORT%" 2>nul
)

>>"%REPORT%" echo.
goto :eof
