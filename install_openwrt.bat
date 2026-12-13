@echo off
title Suncomm O2 Pro - OpenWrt installer
cd /d "%~dp0"
where python >nul 2>&1
if errorlevel 1 (
  echo Python is not installed. See the guide, Part 1.
  pause
  exit /b
)
python -m pip install --user -q "paramiko<4"
echo.
echo   1 = Check only (changes nothing)        - do this first
echo   2 = Install OpenWrt (asks before writing)
echo   3 = Uninstall: back to Suncomm for good (asks before writing)
echo   4 = Install again and KEEP my OpenWrt settings (needs a settings backup .tar.gz)
echo.
set CHOICE=1
set /p CHOICE=Choose [1]: 
if "%CHOICE%"=="2" goto install
if "%CHOICE%"=="3" goto uninstall
if "%CHOICE%"=="4" goto keep
python suncomm_install_openwrt.py
goto end
:install
python suncomm_install_openwrt.py --install
goto end
:uninstall
python suncomm_install_openwrt.py --uninstall
goto end
:keep
set SETF=
set /p SETF=Drag your settings backup .tar.gz into this window and press Enter: 
set SETF=%SETF:"=%
python suncomm_install_openwrt.py --install --settings "%SETF%"
:end
echo.
pause
