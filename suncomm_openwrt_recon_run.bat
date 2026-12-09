@echo off
title Suncomm O2 Pro - OpenWrt Recon and Backup
cd /d "%~dp0"
where python >nul 2>&1
if errorlevel 1 (
  echo Python is not installed.
  echo Install it from https://www.python.org/downloads/  ^(tick "Add Python to PATH"^)
  start https://www.python.org/downloads/
  pause
  exit /b
)
python suncomm_openwrt_recon.py
