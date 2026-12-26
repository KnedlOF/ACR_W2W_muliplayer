@echo off
rem Builds "ACR W2W.exe" with the compiler that comes with Windows. Nothing to install.
cd /d "%~dp0"
"%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /optimize /target:winexe /platform:x64 /out:"ACR W2W.exe" /r:System.Core.dll /r:System.Windows.Forms.dll /r:System.Drawing.dll src\Net.cs src\Bridge.cs src\App.cs
