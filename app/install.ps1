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

# The source is complete even when the copy is not there yet.
. (Join-Path $PSScriptRoot 'Shortcuts.ps1')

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
    # Start files of older versions.
    foreach ($name in 'Start AI Usage.cmd', 'Start Command Feed.cmd', 'Start Power Settings.cmd', 'Start Quick Files.cmd', 'Start Usage Monitor.cmd', 'app\run.cmd', 'app\Startup.ps1') {
        $old = Join-Path $Destination $name
        if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old }
    }
    & (Join-Path $Destination 'app\Setup-CommandFeed.ps1') -DataFolder $CommandFeedFolder
    "Installed in: $Destination"

    # An earlier choice stays. The older startup shortcuts become one that opens only the widgets that are on.
    if (@(Get-WidgetShortcut $Destination $StartupFolder).Count) { $StartWithWindows = $true }
    if (!$Quiet -and !$StartWithWindows) {
        $StartWithWindows = (Read-Host 'Open the widgets when Windows starts? (y/n)') -match '^\s*y'
    }
    # One icon replaces the older five. Another program can have a shortcut with this name.
    try { Set-WidgetShortcut $Destination $ShortcutFolder '--open'; "Desktop icon added: Desktop Widgets" }
    catch { "Desktop icon skipped. $($_.Exception.GetBaseException().Message)" }
    if ($StartWithWindows) {
        Set-WidgetShortcut $Destination $StartupFolder '--saved'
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
    'Done. Open the widgets with the Desktop Widgets icon on your desktop. Right-click a widget for its settings.'
}
catch {
    "Installation failed: $($_.Exception.GetBaseException().Message)"
    $exitCode = 1
}
if (!$Quiet) { $null = Read-Host 'Press Enter to close' }
exit $exitCode
