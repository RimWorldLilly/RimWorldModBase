@echo off
chcp 65001 >nul
rem Fix write access for a drive/folder brought from another PC:
rem take ownership, grant the current user full control, clear read-only.
rem Default target is the whole drive this script is on (%~d0\).
rem A relative target argument is resolved from this script's folder.
rem System folders on the drive
rem (System Volume Information, $RECYCLE.BIN, Recovery, Config.msi,
rem MSOCache) are skipped so restore points and the recycle bin keep
rem their own permissions; everything else is processed.
rem Usage: fix_mods_permissions.bat [target-folder-or-drive]
rem It asks for administrator rights and for a YES confirmation.

set "TARGET=%~d0\"
if "%~1"=="" goto :target_done
set "ARG=%~1"
if "%ARG:~1,1%"==":" goto :target_arg
if "%ARG:~0,1%"=="\" goto :target_arg
set "TARGET=%~dp0%ARG%"
goto :target_done
:target_arg
set "TARGET=%ARG%"
:target_done
for %%I in ("%TARGET%") do set "TARGET=%%~fI"

net session >nul 2>&1
if %errorlevel% neq 0 (
  echo Requesting administrator rights...
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -ArgumentList '\"%TARGET%\"' -Verb RunAs"
  exit /b
)

echo Target: %TARGET%
echo This will, recursively:
echo   1. take ownership of every file and folder
echo   2. grant %USERNAME% full control
echo   3. clear the read-only attribute
echo System folders ^(System Volume Information, $RECYCLE.BIN, Recovery,
echo Config.msi, MSOCache^) are skipped.
echo.
for %%I in ("%TARGET%") do set "DRIVE=%%~dI"
fsutil dirty query %DRIVE%
set /p "CONFIRM=Type YES to continue: "
if /I not "%CONFIRM%"=="YES" (
  echo Cancelled.
  pause
  exit /b 1
)

rem Is the target a drive root?
set "ISROOT="
for %%I in ("%TARGET%") do if /I "%%~fI"=="%%~dI\" set "ISROOT=1"

if defined ISROOT (
  echo Processing files in the drive root...
  takeown /F "%TARGET%*" >nul 2>&1
  icacls "%TARGET%*" /grant "%USERNAME%:F" /C /Q >nul 2>&1
  attrib -R "%TARGET%*" >nul 2>&1
  for /d %%D in ("%TARGET%*") do call :fixdir "%%D"
) else (
  call :fixdir "%TARGET%"
)

echo.
echo Done. If files are still not writable, the drive or filesystem itself
echo may be the problem: run chkdsk on the drive and check its health.
pause
exit /b 0

:fixdir
set "LEAF=%~nx1"
if /I "%LEAF%"=="System Volume Information" goto :eof
if /I "%LEAF%"=="$RECYCLE.BIN" goto :eof
if /I "%LEAF%"=="Recovery" goto :eof
if /I "%LEAF%"=="Config.msi" goto :eof
if /I "%LEAF%"=="MSOCache" goto :eof
echo Processing %~1 ...
takeown /F "%~1" /R /D Y >nul
icacls "%~1" /grant "%USERNAME%:(OI)(CI)F" /T /C /Q >nul
attrib -R "%~1" >nul 2>&1
attrib -R "%~1\*" /S /D >nul 2>&1
goto :eof
