@echo off
chcp 65001 >nul
python -B -I -X utf8 "%~dp0LootTrailForever_Dev\tools\update.py" %*
pause
