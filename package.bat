@echo off
rem Makes ACR_W2W.zip for the other players: unpack it anywhere and open the app.
cd /d "%~dp0"
call "%~dp0build.bat" || exit /b 1
set P=build\pack\ACR W2W
if exist build\pack rmdir /s /q build\pack
mkdir "%P%\game\ACR W2W\Scripts" "%P%\game\loader"
copy /y "ACR W2W.exe" "%P%" >nul || exit /b 1
copy /y README.md "%P%" >nul || exit /b 1
copy /y "game\ACR W2W\Scripts\*.lua" "%P%\game\ACR W2W\Scripts" >nul || exit /b 1
copy /y game\loader\* "%P%\game\loader" >nul || exit /b 1
if exist ACR_W2W.zip del ACR_W2W.zip
"%SystemRoot%\System32\tar.exe" -a -c -f ACR_W2W.zip -C build\pack "ACR W2W" || exit /b 1
rmdir /s /q build\pack
echo Made ACR_W2W.zip
