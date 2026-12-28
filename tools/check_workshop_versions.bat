@echo off
chcp 65001 >nul
cd /d "%~dp0"
python "%~dp0check_workshop_versions.py" %*
pause
