@echo off
setlocal
chcp 65001 >nul
title RimWorld 1.7 Mod Project Checker

rem Relative paths only, based on this script's own folder (%~dp0):
rem   Mods\CheckModsBuild.bat        -> Mods root is .
rem   Mods\RimWorldModBase\CheckModsBuild.bat -> Mods root is ..
rem   Mods\RimWorldModBase\tools\CheckModsBuild.bat -> Mods root is ..\..
for %%I in ("%~dp0.") do set "SCRIPT_LEAF=%%~nxI"
if /I "%SCRIPT_LEAF%"=="tools" (set "MODS_ROOT=%~dp0..\..") else if /I "%SCRIPT_LEAF%"=="RimWorldModBase" (set "MODS_ROOT=%~dp0..") else (set "MODS_ROOT=%~dp0.")
set "CHECKER=%~dp0CheckModsBuild.ps1"

if not exist "%CHECKER%" (
    echo ERROR: CheckModsBuild.ps1 was not found.
    pause
    exit /b 1
)

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%CHECKER%" -ModsRoot "%MODS_ROOT%"
set "RESULT=%ERRORLEVEL%"

echo.
echo This checker does not run Build.bat or dotnet build.
if "%RESULT%"=="0" (
    echo Project inspection completed.
) else (
    echo One or more folders were excluded or could not be inspected.
)
echo.
pause
exit /b %RESULT%
