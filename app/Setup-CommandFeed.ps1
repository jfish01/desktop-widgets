# Builds the hook program for Command Feed, and the launcher and tray icon for all widgets. Run it again after a change to their .cs files.
# It does not change the settings of Claude Code or Codex.
param([string]$DataFolder = (Join-Path ([Environment]::GetFolderPath('UserProfile')) '.command-feed'))
$ErrorActionPreference = 'Stop'

function Build-Program {
    param([string]$Source, [string]$Target, [string[]]$References)

    # Build next to the target first, so a failed build keeps the program that works.
    $new = $Target + '.new.exe'
    Remove-Item -LiteralPath $new -ErrorAction SilentlyContinue
    # A Windows program, not a console program, so that no window opens.
    Add-Type -Path $Source -OutputAssembly $new -OutputType WindowsApplication -ReferencedAssemblies $References
    Move-Item -LiteralPath $new -Destination $Target -Force
    "Built: $Target"
}

[void][IO.Directory]::CreateDirectory($DataFolder)
Build-Program (Join-Path $PSScriptRoot 'CommandHook.cs') (Join-Path $DataFolder 'CommandHook.exe') @('System.Web.Extensions')
& (Join-Path $PSScriptRoot 'Build-Launcher.ps1')
