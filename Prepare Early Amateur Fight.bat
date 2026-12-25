@echo off
title Prepare Early Amateur Fight
powershell.exe -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0CareerMod.ps1" -EarlyAmateurRefresh
echo.
pause
