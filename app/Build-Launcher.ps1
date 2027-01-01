# Builds WidgetLauncher.exe and WidgetTray.exe. Run it again after a change to their .cs files.
$ErrorActionPreference = 'Stop'

function Build-Program {
    param([string[]]$Source, [string]$Target, [string[]]$References)

    # Build next to the target first, so a failed build keeps the program that works.
    $new = $Target + '.new.exe'
    $old = $Target + '.old.exe'
    Remove-Item -LiteralPath $new, $old -ErrorAction SilentlyContinue
    # A Windows program, not a console program, so that no window opens.
    Add-Type -Path $Source -OutputAssembly $new -OutputType WindowsApplication -ReferencedAssemblies $References
    # A program that is running can be renamed but not replaced.
    if (Test-Path -LiteralPath $Target) { Move-Item -LiteralPath $Target -Destination $old }
    Move-Item -LiteralPath $new -Destination $Target
    Remove-Item -LiteralPath $old -ErrorAction SilentlyContinue
    "Built: $Target"
}

$launcher = 'WidgetLauncher.cs', 'WidgetSettings.cs', 'WidgetWindow.cs' | ForEach-Object { Join-Path $PSScriptRoot $_ }
$tray = 'WidgetTray.cs', 'WidgetControl.cs', 'WidgetSettings.cs', 'WidgetWindow.cs' | ForEach-Object { Join-Path $PSScriptRoot $_ }
Build-Program $launcher (Join-Path $PSScriptRoot 'WidgetLauncher.exe') @('System.Windows.Forms', 'System.Core')
Build-Program $tray (Join-Path $PSScriptRoot 'WidgetTray.exe') @('System.Windows.Forms', 'System.Drawing', 'System.Core')
