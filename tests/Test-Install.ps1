# Run: powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests\Test-Install.ps1
# Installs the widgets in a temporary folder. It does not change your own installation or shortcuts.
$ErrorActionPreference = 'Stop'
$folder = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid())
$install = Join-Path (Split-Path -Parent $PSScriptRoot) 'app\install.ps1'
$places = @{ Destination = "$folder\Desktop Widgets"; ShortcutFolder = "$folder\Desktop"; StartupFolder = "$folder\Startup"; CommandFeedFolder = "$folder\feed" }
$arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$install`"", '-Quiet') + @($places.Keys | ForEach-Object { "-$_"; "`"$($places[$_])`"" })
$script:failed = 0

function Assert-Equal {
    param([string]$Name, $Expected, $Actual)
    if ("$Expected" -eq "$Actual") { "PASS  $Name" }
    else { $script:failed++; "FAIL  $Name : expected '$Expected', got '$Actual'" }
}

function Get-Names { param([string]$Path) (Get-ChildItem $Path | Sort-Object Name | ForEach-Object Name) -join ',' }

function Invoke-Install {
    param([string[]]$More)
    $output = & powershell $arguments $More | Out-String
    if ($LASTEXITCODE) { throw $output }
}

try {
    [void][IO.Directory]::CreateDirectory($places.ShortcutFolder); [void][IO.Directory]::CreateDirectory($places.StartupFolder)
    Invoke-Install
    Assert-Equal 'new installation: one desktop icon' 'Desktop Widgets.lnk' (Get-Names $places.ShortcutFolder)
    $shell = New-Object -ComObject WScript.Shell
    $icon = $shell.CreateShortcut("$($places.ShortcutFolder)\Desktop Widgets.lnk")
    Assert-Equal 'it opens the widgets and the settings, and has its own picture' "--open True $($places.Destination)\app\DesktopWidgets.ico,0" "$($icon.Arguments) $(Test-Path $icon.TargetPath) $($icon.IconLocation)"
    Assert-Equal 'nothing starts with Windows without a yes' '' (Get-Names $places.StartupFolder)
    $programs = @("$($places.Destination)\app\WidgetLauncher.exe", "$($places.Destination)\app\WidgetTray.exe", "$($places.CommandFeedFolder)\CommandHook.exe" | Where-Object { Test-Path $_ })
    Assert-Equal 'three programs are built' 3 $programs.Count

    # Older versions had a shortcut for each widget. Another program can have one with the same name.
    Remove-Item "$($places.ShortcutFolder)\*.lnk"
    foreach ($folderName in $places.ShortcutFolder, $places.StartupFolder) {
        foreach ($name in 'AI Usage', 'Command Feed', 'Power Settings', 'Usage Monitor') {
            $link = $shell.CreateShortcut("$folderName\$name.lnk"); $link.TargetPath = "$($places.Destination)\app\WidgetLauncher.exe"; $link.Save()
        }
    }
    $link = $shell.CreateShortcut("$($places.ShortcutFolder)\Quick Files.lnk"); $link.TargetPath = "$env:SystemRoot\notepad.exe"; $link.Save()
    Set-Content "$($places.Destination)\Start AI Usage.cmd" 'old'
    Invoke-Install
    Assert-Equal 'update: one icon replaces ours, another program keeps its own' 'Desktop Widgets.lnk,Quick Files.lnk' (Get-Names $places.ShortcutFolder)
    Assert-Equal 'update: the older start file is gone' False (Test-Path "$($places.Destination)\Start AI Usage.cmd")
    Assert-Equal 'update: one startup shortcut replaces the five' 'Desktop Widgets.lnk' (Get-Names $places.StartupFolder)
    Invoke-Install '-StartWithWindows'
    Assert-Equal 'install again: still one' 'Desktop Widgets.lnk' (Get-Names $places.StartupFolder)
}
finally { if (Test-Path -LiteralPath $folder) { Remove-Item -LiteralPath $folder -Recurse } }
if ($script:failed) { exit 1 }
