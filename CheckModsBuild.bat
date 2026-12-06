@echo off
setlocal
chcp 65001 >nul
title RimWorld 1.7 Mod Build Checker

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
if "%RESULT%"=="0" (
    echo All eligible RimWorld 1.7 projects built successfully.
) else (
    echo One or more eligible projects failed validation or build.
)
echo.
pause
exit /b %RESULT%
