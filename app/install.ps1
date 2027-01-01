# Copies the widgets to a permanent folder, unblocks those copies, builds the small helper programs and adds shortcuts.
# It does not change the settings of Claude Code or Codex.
param(
    [string]$Destination = (Join-Path $env:USERPROFILE 'Desktop Widgets'),
    [string]$ShortcutFolder = [Environment]::GetFolderPath('Desktop'),
    [string]$StartupFolder = [Environment]::GetFolderPath('Startup'),
    [string]$CommandFeedFolder = (Join-Path ([Environment]::GetFolderPath('UserProfile')) '.command-feed'),
    [switch]$StartWithWindows,
    [switch]$Quiet
)
$ErrorActionPreference = 'Stop'

$widgets = @(
    @{ Name = 'AI Usage'; Script = 'QuotaWidget.ps1'; Icon = 'perfmon.exe,0' }
    @{ Name = 'Command Feed'; Script = 'CommandFeed.ps1'; Icon = 'cmd.exe,0' }
    @{ Name = 'Power Settings'; Script = 'PowerWidget.ps1'; Icon = 'powercpl.dll,0' }
    @{ Name = 'Quick Files'; Script = 'QuickFiles.ps1'; Icon = 'shell32.dll,3' }
    @{ Name = 'Usage Monitor'; Script = 'UsageMonitor.ps1'; Icon = 'Taskmgr.exe,0' }
)

# The source is complete even when the copy is not there yet.
. (Join-Path $PSScriptRoot 'Startup.ps1')

function Add-WidgetShortcut {
    param([string]$Folder, $Widget)

    $path = Join-Path $Folder ($Widget.Name + '.lnk')
    $shortcut = $shell.CreateShortcut($path)
    # Replace only shortcuts to this installation, which includes those of an older version.
    if ((Test-Path -LiteralPath $path) -and
        !$shortcut.TargetPath.StartsWith($Destination + '\', [StringComparison]::OrdinalIgnoreCase)) {
        "Shortcut skipped, another one has the same name: $path"
        return
    }
    $shortcut.TargetPath = Join-Path $Destination 'app\WidgetLauncher.exe'
    $shortcut.Arguments = $Widget.Script
    $shortcut.WorkingDirectory = $Destination
    $shortcut.IconLocation = Join-Path ([Environment]::SystemDirectory) $Widget.Icon
    $shortcut.WindowStyle = 1
    $shortcut.Save()
    "Shortcut added: $path"
}

$exitCode = 0
try {
    $source = (Split-Path -Parent $PSScriptRoot).TrimEnd('\')
    $Destination = [IO.Path]::GetFullPath($Destination).TrimEnd('\')

    foreach ($file in Get-ChildItem -LiteralPath $source -Recurse -File) {
        $relative = $file.FullName.Substring($source.Length + 1)
        # The programs are built below. A running program could not be replaced by a copy.
        if ($relative -like '.git\*' -or $file.Extension -eq '.exe') { continue }
        $target = Join-Path $Destination $relative
        if ($source -ne $Destination) {
            [void][IO.Directory]::CreateDirectory((Split-Path -Parent $target))
            Copy-Item -LiteralPath $file.FullName -Destination $target -Force
        }
        Unblock-File -LiteralPath $target
    }
    & (Join-Path $Destination 'app\Setup-CommandFeed.ps1') -DataFolder $CommandFeedFolder
    "Installed in: $Destination"

    # An earlier choice stays. The older startup shortcuts become one that opens only the widgets that are on.
    if (@(Get-WidgetStartup $Destination $StartupFolder).Count) { $StartWithWindows = $true }
    if (!$Quiet -and !$StartWithWindows) {
        $StartWithWindows = (Read-Host 'Open the widgets when Windows starts? (y/n)') -match '^\s*y'
    }
    $shell = New-Object -ComObject WScript.Shell
    foreach ($widget in $widgets) {
        Add-WidgetShortcut $ShortcutFolder $widget
    }
    if ($StartWithWindows) {
        Set-WidgetStartup $Destination $StartupFolder $true
        'The widgets open when Windows starts. You can change this in the widget settings.'
    }

    ''
    'AI Usage and Command Feed need these command-line programs, signed in to your own account:'
    $claude = (Test-Path -LiteralPath (Join-Path $env:USERPROFILE '.local\bin\claude.exe')) -or
        (Get-Command claude.exe, claude.cmd -CommandType Application -ErrorAction SilentlyContinue)
    $codex = Get-Command codex.exe, codex.cmd -CommandType Application -ErrorAction SilentlyContinue
    '  Claude Code: ' + $(if ($claude) { 'found' } else { 'NOT FOUND. See README.txt.' })
    '  Codex CLI:   ' + $(if ($codex) { 'found' } else { 'NOT FOUND. See README.txt.' })
    ''
    'Command Feed stays empty until you add its hooks. See "Connect Command Feed" in README.md.'
    'Done. Open the widgets from your desktop. Right-click a widget for its settings.'
}
catch {
    "Installation failed: $($_.Exception.GetBaseException().Message)"
    $exitCode = 1
}
if (!$Quiet) { $null = Read-Host 'Press Enter to close' }
exit $exitCode
