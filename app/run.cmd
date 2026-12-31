@echo off
rem Usage: run.cmd WidgetScript.ps1
setlocal
set "WIDGET_SCRIPT=%~dp0%~1"
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"

if not exist "%WIDGET_SCRIPT%" (
    echo The widget files are missing. Extract the whole ZIP and keep the "app" folder next to the Start files.
    pause
    exit /b 1
)

rem Downloaded scripts are blocked by Windows. Without this check the widget would fail with no message.
"%PS%" -NoProfile -NonInteractive -Command "if (Get-ChildItem -LiteralPath (Split-Path $env:WIDGET_SCRIPT) -File | Get-Item -Stream Zone.Identifier -ErrorAction SilentlyContinue) { exit 3 }"
if errorlevel 3 (
    echo Windows has blocked these files because they were downloaded.
    echo.
    echo If you trust the person who sent them:
    echo   1. Double-click Install.cmd in this folder.
    echo   2. Open the widgets from the new shortcuts on your desktop.
    echo.
    pause
    exit /b 3
)

rem The launcher opens the widget with no window. Without it, the widget closes when its hidden window is closed.
if exist "%~dp0WidgetLauncher.exe" (
    start "" "%~dp0WidgetLauncher.exe" "%~1"
    exit /b 0
)
start "" "%PS%" -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File "%WIDGET_SCRIPT%"
