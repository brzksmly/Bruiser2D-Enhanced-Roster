@echo off
title Enhanced Roster
if not exist "%~dp0resources\GuiBootstrap.ps1" (
  echo Missing GUI resources. Extract the complete update.
  pause
  exit /b 1
)
start "" "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0resources\GuiBootstrap.ps1"
exit /b
