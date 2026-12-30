@echo off
chcp 65001 >nul
cd /d "%~dp0"
rem Build the Steamworks helper (first run, and after source changes)
dotnet build "%~dp0workshop_deps\WorkshopDeps.csproj" -c Release -o "%~dp0workshop_deps\bin" --nologo -v q
if errorlevel 1 (
  echo Build failed. Check that the dotnet SDK is installed.
  pause
  exit /b 1
)
rem Prepare steam_api64.dll from the game folder and the appid file
copy /y "%~dp0..\..\..\steam_api64.dll" "%~dp0workshop_deps\bin\steam_api64.dll" >nul
echo 294100> "%~dp0workshop_deps\bin\steam_appid.txt"
"%~dp0workshop_deps\bin\WorkshopDeps.exe" check
echo.
pause
