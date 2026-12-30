@echo off
chcp 65001 >nul
cd /d "%~dp0"
where py >nul 2>nul
if %errorlevel%==0 (
  py -3 "%~dp0check_mod_dependencies.py" --apply-about %*
) else (
  python "%~dp0check_mod_dependencies.py" --apply-about %*
)
echo.
pause
