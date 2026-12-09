@echo off
rem Suncomm O2 Pro backup checker - read-only. Double-click me inside a backup copy folder.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0verify_backup.ps1"
echo.
pause
