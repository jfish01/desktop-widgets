@echo off
rem Double-click to install. Add -Quiet to run without waiting for a key press.
if not exist "%~dp0app\install.ps1" (
    echo The widget files are missing. Extract the whole ZIP first, then open Install.cmd from the extracted folder.
    pause
    exit /b 1
)
rem Bypass applies to this one installer run only. It does not change the computer's script policy.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0app\install.ps1" %*
exit /b %errorlevel%
