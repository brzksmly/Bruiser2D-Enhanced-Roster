@echo off
title Tae's Roster Mod
powershell.exe -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0CareerMod.ps1" -UseCustomRoster
echo.
pause
