@echo off
title Tae's Roster Mod
choice /C YN /N /M "Restore original game files and saved roster? Career saves stay unchanged. [Y/N]"
if errorlevel 2 exit /b 0
powershell.exe -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0RosterMod.ps1" -Mode Restore
echo.
pause
