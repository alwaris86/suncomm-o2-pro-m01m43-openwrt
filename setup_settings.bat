@echo off
title Suncomm - first-time settings
cd /d "%~dp0"
where python >nul 2>&1
if errorlevel 1 (
  echo Python is not installed. Install it from https://www.python.org/downloads/
  echo Tick "Add Python to PATH" during install, then run this file again.
  start https://www.python.org/downloads/
  pause
  exit /b
)
python -m pip install --user -q "paramiko<4"
python suncomm_config.py
echo.
echo Testing connection to the router...
python suncomm_run.py "echo Device name: $(cat /proc/sys/kernel/hostname); echo Board: $(cat /proc/device-tree/model); uptime"
echo.
pause
