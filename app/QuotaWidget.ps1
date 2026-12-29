#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, System.Windows.Forms
. (Join-Path $PSScriptRoot 'WidgetLayout.ps1')
. (Join-Path $PSScriptRoot 'QuotaFormat.ps1')

function Show-Quota {
    param($Provider, [DateTimeOffset]$Now)

    $snapshot = $Provider.Snapshot
    $rows = foreach ($entry in @(@('five_hour', '5 hours'), @('seven_day', 'Weekly'))) {
        $quota = if ($snapshot) { $snapshot.($entry[0]) }
        $view = Format-Quota $quota $Now
        [QuotaDisplayRow]::new($entry[1], $view.Percentage, $view.Reset, $view.Value, $Provider.Accent)
    }
    $Provider.List.ItemsSource = @($rows)
    $message = $Provider.Message
    $tooltip = $message
    if ($snapshot) {
        $captured = [DateTimeOffset]::FromUnixTimeSeconds($snapshot.CapturedAt).ToLocalTime()
        $age = $Now - $captured
        $message = if ($Provider.Error -or $age.TotalMinutes -ge 10) {
            'Stale since {0:h:mm tt}' -f $captured
        }
        else {
            'Updated {0:h:mm tt}' -f $captured
        }
        $tooltip = 'Last update {0:ddd, MMM d h:mm tt}' -f $captured
        if ($Provider.Error) { $tooltip += '. ' + $Provider.Error }
    }
    elseif ($Provider.Error) {
        $message = 'Usage unavailable'
        $tooltip = $Provider.Error
    }
    $Provider.Status.Text = $message
    $Provider.Status.ToolTip = $tooltip
}

function Update-Provider {
    param($Provider, [DateTimeOffset]$Now)

    if ($Provider.Process -and $Provider.Output.IsCompleted -and $Provider.Process.HasExited) {
        try {
            $result = $Provider.Output.GetAwaiter().GetResult() | ConvertFrom-Json
            if ($null -eq $result.CapturedAt) { throw "$($Provider.Name) usage unavailable. $($result.Error)" }
            $Provider.Snapshot = $result
            $Provider.Error = $null
        }
        catch {
            $Provider.Error = $_.Exception.GetBaseException().Message
        }
        finally {
            $Provider.Process.Dispose()
            $Provider.Process = $null
            $Provider.Output = $null
        }
    }

    if (!$Provider.Process -and $Now -ge $Provider.RefreshAt) {
        $Provider.RefreshAt = $Now.AddSeconds(90)
        try {
            $proc = [Diagnostics.ProcessStartInfo]::new()
            $proc.FileName = Join-Path $env:SystemRoot 'System32/WindowsPowerShell/v1.0/powershell.exe'
            $proc.Arguments = '-NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "{0}"' -f $Provider.Helper
            $proc.UseShellExecute = $false
            $proc.CreateNoWindow = $true
            $proc.RedirectStandardOutput = $true
            $Provider.Process = [Diagnostics.Process]::Start($proc)
            $Provider.Output = $Provider.Process.StandardOutput.ReadToEndAsync()
        }
        catch {
            $Provider.Error = "Could not start the $($Provider.Name) usage reader."
        }
    }
}

function Update-Quotas {
    $now = [DateTimeOffset]::Now
    Update-Provider $claude $now
    Update-Provider $codex $now

    # A Claude Code terminal session can save a newer update between the timed checks.
    if ([IO.File]::Exists($claudePath)) {
        try {
            $saved = [IO.File]::ReadAllText($claudePath) | ConvertFrom-Json
            if (!$claude.Snapshot -or $saved.CapturedAt -gt $claude.Snapshot.CapturedAt) {
                $claude.Snapshot = $saved
            }
        }
        catch {
            # The timed check still supplies Claude usage when this file is unreadable.
        }
    }

    Show-Quota $claude $now
    Show-Quota $codex $now
}

try {
    Add-Type -Path @((Join-Path $PSScriptRoot 'WidgetWindow.cs'), (Join-Path $PSScriptRoot 'QuotaDisplayRow.cs'))
    $xaml = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'QuotaWidget.xaml') -Raw -Encoding UTF8
    $window = [Windows.Markup.XamlReader]::Parse($xaml)
    $baseWidth = $window.Width
    $scale = $window.FindName('WidgetScale')
    $folder = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'DesktopQuotaWidget'
    $layoutPath = Join-Path $folder 'layout.json'
    $claudePath = Join-Path $folder 'claude-usage.json'
    $savedLayout = Read-WidgetLayout
    $resize = @{}
    $claude = @{
        Name = 'Claude'; Helper = Join-Path $PSScriptRoot 'ReadClaudeQuota.ps1'
        List = $window.FindName('ClaudeWindows'); Status = $window.FindName('ClaudeStatus')
        Accent = $window.FindResource('ClaudeAccent'); Snapshot = $null; Error = $null
        Message = 'Reading Claude usage'; RefreshAt = [DateTimeOffset]::MinValue
        Process = $null; Output = $null
    }
    $codex = @{
        Name = 'Codex'; Helper = Join-Path $PSScriptRoot 'ReadCodexQuota.ps1'
        List = $window.FindName('CodexWindows'); Status = $window.FindName('CodexStatus')
        Accent = $window.FindResource('CodexAccent'); Snapshot = $null; Error = $null
        Message = 'Reading Codex usage'; RefreshAt = [DateTimeOffset]::MinValue
        Process = $null; Output = $null
    }

    $window.FindName('CloseButton').Add_Click({ $window.Close() })
    $window.FindName('PinWidget').Add_Checked({ $window.Topmost = $true })
    $window.FindName('PinWidget').Add_Unchecked({ $window.Topmost = $false })
    Initialize-WidgetLayout -TopOffset 575
    $timer = [Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromSeconds(2)
    $timer.Add_Tick({ Update-Quotas })
    $window.Add_Closed({
        $timer.Stop()
        foreach ($provider in @($claude, $codex)) {
            if ($provider.Process) { $provider.Process.Dispose() }
        }
    })
    Update-Quotas
    $timer.Start()
    [void]$window.ShowDialog()
}
catch {
    $message = $_.Exception.GetBaseException().Message
    [void][Windows.MessageBox]::Show($message, 'AI Usage could not start', 'OK', 'Error')
    exit 1
}
