@echo off
chcp 65001 >nul
cd /d "%~dp0"
rem steamcmd is found relative to the script (ancestor folders), PATH, or STEAMCMD env.
python "%~dp0check_workshop_versions.py" --upload-diff %*
pause
