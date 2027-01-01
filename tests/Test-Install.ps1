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
    Assert-Equal 'new installation: five desktop shortcuts' 'AI Usage.lnk,Command Feed.lnk,Power Settings.lnk,Quick Files.lnk,Usage Monitor.lnk' (Get-Names $places.ShortcutFolder)
    Assert-Equal 'nothing starts with Windows without a yes' '' (Get-Names $places.StartupFolder)
    $programs = @("$($places.Destination)\app\WidgetLauncher.exe", "$($places.Destination)\app\WidgetTray.exe", "$($places.CommandFeedFolder)\CommandHook.exe" | Where-Object { Test-Path $_ })
    Assert-Equal 'three programs are built' 3 $programs.Count

    # The version before this one had a startup shortcut for each widget.
    Copy-Item "$($places.ShortcutFolder)\*.lnk" $places.StartupFolder
    Invoke-Install
    Assert-Equal 'update: one startup shortcut replaces the five' 'Desktop Widgets.lnk' (Get-Names $places.StartupFolder)
    Invoke-Install '-StartWithWindows'
    Assert-Equal 'install again: still one' 'Desktop Widgets.lnk' (Get-Names $places.StartupFolder)
}
finally { if (Test-Path -LiteralPath $folder) { Remove-Item -LiteralPath $folder -Recurse } }
if ($script:failed) { exit 1 }
