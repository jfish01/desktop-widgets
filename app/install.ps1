# Copies the widgets to a permanent folder, unblocks those copies, and adds desktop shortcuts.
param(
    [string]$Destination = (Join-Path $env:USERPROFILE 'Desktop Widgets'),
    [string]$ShortcutFolder = [Environment]::GetFolderPath('Desktop'),
    [switch]$Quiet
)
$ErrorActionPreference = 'Stop'

$widgets = @(
    @{ Name = 'AI Usage'; Start = 'Start AI Usage.cmd'; Icon = 'perfmon.exe,0' }
    @{ Name = 'Power Settings'; Start = 'Start Power Settings.cmd'; Icon = 'powercpl.dll,0' }
    @{ Name = 'Quick Files'; Start = 'Start Quick Files.cmd'; Icon = 'shell32.dll,3' }
    @{ Name = 'Usage Monitor'; Start = 'Start Usage Monitor.cmd'; Icon = 'Taskmgr.exe,0' }
)
$exitCode = 0
try {
    $source = (Split-Path -Parent $PSScriptRoot).TrimEnd('\')
    $Destination = [IO.Path]::GetFullPath($Destination).TrimEnd('\')

    foreach ($file in Get-ChildItem -LiteralPath $source -Recurse -File) {
        $target = Join-Path $Destination $file.FullName.Substring($source.Length + 1)
        if ($source -ne $Destination) {
            [void][IO.Directory]::CreateDirectory((Split-Path -Parent $target))
            Copy-Item -LiteralPath $file.FullName -Destination $target -Force
        }
        Unblock-File -LiteralPath $target
    }
    "Installed in: $Destination"

    $shell = New-Object -ComObject WScript.Shell
    foreach ($widget in $widgets) {
        $path = Join-Path $ShortcutFolder ($widget.Name + '.lnk')
        $start = Join-Path $Destination $widget.Start
        $shortcut = $shell.CreateShortcut($path)
        if ((Test-Path -LiteralPath $path) -and $shortcut.TargetPath -ne $start) {
            "Shortcut skipped, another one has the same name: $path"
            continue
        }
        $shortcut.TargetPath = $start
        $shortcut.WorkingDirectory = $Destination
        $shortcut.IconLocation = Join-Path ([Environment]::SystemDirectory) $widget.Icon
        $shortcut.WindowStyle = 7
        $shortcut.Save()
        "Shortcut added: $path"
    }

    ''
    'AI Usage needs these command-line programs, signed in to your own account:'
    $claude = (Test-Path -LiteralPath (Join-Path $env:USERPROFILE '.local\bin\claude.exe')) -or
        (Get-Command claude.exe, claude.cmd -CommandType Application -ErrorAction SilentlyContinue)
    $codex = Get-Command codex.exe, codex.cmd -CommandType Application -ErrorAction SilentlyContinue
    '  Claude Code: ' + $(if ($claude) { 'found' } else { 'NOT FOUND. See README.txt.' })
    '  Codex CLI:   ' + $(if ($codex) { 'found' } else { 'NOT FOUND. See README.txt.' })
    ''
    'Done. Open the widgets from your desktop.'
}
catch {
    "Installation failed: $($_.Exception.GetBaseException().Message)"
    $exitCode = 1
}
if (!$Quiet) { $null = Read-Host 'Press Enter to close' }
exit $exitCode
