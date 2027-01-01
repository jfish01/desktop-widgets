# The one shortcut that opens the widgets with Windows. The installer and the settings window use it.
$startupName = 'Desktop Widgets.lnk'
# Older versions had one startup shortcut for each widget.
$olderNames = 'AI Usage.lnk', 'Command Feed.lnk', 'Power Settings.lnk', 'Quick Files.lnk', 'Usage Monitor.lnk'

# The startup shortcuts that belong to the widgets in this folder. Other shortcuts with the same name are left alone.
function Get-WidgetStartup {
    param([string]$Root, [string]$Folder)

    $shell = New-Object -ComObject WScript.Shell
    foreach ($name in @($startupName) + $olderNames) {
        $path = Join-Path $Folder $name
        if ((Test-Path -LiteralPath $path) -and
            $shell.CreateShortcut($path).TargetPath.StartsWith($Root.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { $path }
    }
}

function Set-WidgetStartup {
    param([string]$Root, [string]$Folder, [bool]$On)

    $path = Join-Path $Folder $startupName
    $ours = @(Get-WidgetStartup $Root $Folder)
    if ($On) {
        if ((Test-Path -LiteralPath $path) -and $path -notin $ours) { throw "Another shortcut has the same name: $path" }
        $shortcut = (New-Object -ComObject WScript.Shell).CreateShortcut($path)
        $shortcut.TargetPath = Join-Path $Root 'app\WidgetLauncher.exe'
        $shortcut.Arguments = '--saved'
        $shortcut.WorkingDirectory = $Root
        $shortcut.IconLocation = (Join-Path ([Environment]::SystemDirectory) 'perfmon.exe') + ',0'
        $shortcut.Save()
    }
    # Add the new shortcut first, so a failure keeps the older ones.
    foreach ($item in $ours) { if (!$On -or $item -ne $path) { Remove-Item -LiteralPath $item } }
}
