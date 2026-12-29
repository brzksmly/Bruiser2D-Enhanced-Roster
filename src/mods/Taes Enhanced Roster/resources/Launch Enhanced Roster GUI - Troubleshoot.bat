@echo off
title Tae's Enhanced Bruiser2D GUI Troubleshooter
powershell.exe -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0GuiBootstrap.ps1" -KeepConsole
set "GUI_EXIT=%ERRORLEVEL%"
echo.
echo GUI exited with code %GUI_EXIT%.
echo See logs\GUI-startup.log for the startup trace.
if "%GUI_EXIT%"=="0" exit /b 0
pause
exit /b %GUI_EXIT%
