@echo off
setlocal
chcp 65001 >nul
title RimWorld 1.7 Mod Project Checker

rem This checker is stored in a mod folder under RimWorld\Mods.
rem The Mods directory is the parent of this repository folder.
set "MODS_ROOT=%~dp0.."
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
echo.
echo This checker does not run Build.bat or dotnet build.
echo.
if "%RESULT%"=="0" (
    echo Project inspection completed.
) else (
    echo One or more folders were excluded or could not be inspected.
)
echo.
pause
exit /b %RESULT%
