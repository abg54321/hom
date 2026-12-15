@echo off
title NEXUS Smart Home - Arduino Demo Bridge
cd /d "%~dp0hardware\arduino_uno_serial"
echo ======================================================
echo   NEXUS Smart Home AI - Arduino UNO Demo Launcher
echo ======================================================
echo.
echo   Make sure:
echo   1. Arduino UNO is plugged into USB
echo   2. Wireless SD Shield switch is on MICRO (not USB)
echo   3. Phone Hotspot is ON and this laptop is connected to it
echo.
node bridge.js
pause
