@echo off
rem Opens the widgets from this folder without an installation.
setlocal
set "APP=%~dp0app"
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"

if not exist "%APP%\Build-Launcher.ps1" (
    echo The widget files are missing. Extract the whole ZIP and keep the "app" folder next to this file.
    pause
    exit /b 1
)

rem Downloaded scripts are blocked by Windows. Without this check the widgets would fail with no message.
"%PS%" -NoProfile -NonInteractive -Command "if (Get-ChildItem -LiteralPath $env:APP -File | Get-Item -Stream Zone.Identifier -ErrorAction SilentlyContinue) { exit 3 }"
if errorlevel 3 (
    echo Windows has blocked these files because they were downloaded.
    echo.
    echo If you trust the person who sent them:
    echo   1. Double-click Install.cmd in this folder.
    echo   2. Open the widgets from the new Desktop Widgets icon on your desktop.
    echo.
    pause
    exit /b 3
)

if not exist "%APP%\WidgetLauncher.exe" "%PS%" -NoProfile -ExecutionPolicy RemoteSigned -File "%APP%\Build-Launcher.ps1"
if not exist "%APP%\WidgetLauncher.exe" (
    echo The widget programs could not be built. The reason is above.
    pause
    exit /b 1
)
start "" "%APP%\WidgetLauncher.exe" --open
