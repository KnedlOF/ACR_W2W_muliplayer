@echo off
rem Takes ACR W2W out of the game.
title ACR W2W
set S=%~dp0ue4ss\Mods\ACR W2W\setup.ps1
if not exist "%S%" echo Unpack the whole zip first, then open Uninstall.bat from the unpacked folder.& pause & exit /b 1
powershell -NoProfile -ExecutionPolicy Bypass -File "%S%" -Remove %*
set R=%ERRORLEVEL%
echo.
pause
exit /b %R%
