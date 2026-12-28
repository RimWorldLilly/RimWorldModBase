@echo off
chcp 65001 >nul
rem Fix GitHub Desktop EPERM renaming identities.gitconfig.lock
rem Relative to the current user profile; no drive path is hardcoded.
set "IDDIR=%USERPROFILE%\.github-desktop-identities"

echo Close GitHub Desktop completely first, then press any key.
pause >nul
tasklist /FI "IMAGENAME eq GitHubDesktop.exe" 2>nul | find /I "GitHubDesktop.exe" >nul
if not errorlevel 1 (
  echo GitHub Desktop is still running. Close it and run this again.
  pause
  exit /b 1
)

if not exist "%IDDIR%" (
  echo Not found: %IDDIR%
  echo Nothing to fix. Reopen GitHub Desktop.
  pause
  exit /b 0
)

echo Fixing: %IDDIR%
attrib -R "%IDDIR%" >nul 2>&1
attrib -R "%IDDIR%\*" /S /D >nul 2>&1
icacls "%IDDIR%" /grant "%USERNAME%:(OI)(CI)F" /T /C /Q >nul 2>&1
if exist "%IDDIR%\identities.gitconfig.lock" del /F /Q "%IDDIR%\identities.gitconfig.lock"

if exist "%IDDIR%\identities.gitconfig.lock" (
  echo Could not delete the .lock file. Check antivirus / folder permissions.
) else (
  echo Done. Reopen GitHub Desktop.
  echo If the error returns, turn off Options ^> Git ^> Author ^>
  echo "Manage authorship for external applications", Save, then turn it back on.
)
pause
