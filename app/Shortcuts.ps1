# The "Desktop Widgets" shortcut on the desktop and in the Startup folder. The installer and the settings window use it.
$shortcutName = 'Desktop Widgets.lnk'
# Older versions had one shortcut for each widget.
$olderNames = 'AI Usage.lnk', 'Command Feed.lnk', 'Power Settings.lnk', 'Power Widget.lnk', 'Quick Files.lnk', 'Usage Monitor.lnk'

# The shortcuts that belong to the widgets in this folder. Other shortcuts with the same name are left alone.
function Get-WidgetShortcut {
    param([string]$Root, [string]$Folder)

    $shell = New-Object -ComObject WScript.Shell
    foreach ($name in @($shortcutName) + $olderNames) {
        $path = Join-Path $Folder $name
        if ((Test-Path -LiteralPath $path) -and
            $shell.CreateShortcut($path).TargetPath.StartsWith($Root.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { $path }
    }
}

# Use --open for the desktop and --saved for the Startup folder: see WidgetLauncher.cs.
function Set-WidgetShortcut {
    param([string]$Root, [string]$Folder, [string]$Argument, [bool]$On = $true)

    $path = Join-Path $Folder $shortcutName
    $ours = @(Get-WidgetShortcut $Root $Folder)
    if ($On) {
        if ((Test-Path -LiteralPath $path) -and $path -notin $ours) { throw "Another shortcut has the same name: $path" }
        $shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut($path)
        $shortcut.TargetPath = Join-Path $Root 'app\WidgetLauncher.exe'
        $shortcut.Arguments = $Argument
        $shortcut.WorkingDirectory = $Root
        $shortcut.IconLocation = (Join-Path $Root 'app\DesktopWidgets.ico') + ',0'
        $shortcut.Description = 'Opens your desktop widgets and their settings'
        $shortcut.Save()
    }
    # Add the new shortcut first, so a failure keeps the older ones.
    foreach ($item in $ours) { if (!$On -or $item -ne $path) { Remove-Item -LiteralPath $item } }
}
