#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, System.Windows.Forms
. (Join-Path $PSScriptRoot 'WidgetLayout.ps1')
. (Join-Path $PSScriptRoot 'QuotaFormat.ps1')
. (Join-Path $PSScriptRoot 'ShowAlert.ps1')

function Show-Quota {
    param($Provider, [DateTimeOffset]$Now)

    $snapshot = $Provider.Snapshot
    $rows = foreach ($entry in @(@('five_hour', '5 hours'), @('seven_day', 'Weekly'))) {
        $quota = if ($snapshot) { $snapshot.($entry[0]) }
        $view = Format-Quota $quota $Now
        # A failed notification must not hide the numbers.
        try { Send-UsageAlert $alerts $widgetHost.Settings $Provider.Name $entry[1] $view } catch { }
        [QuotaDisplayRow]::new($entry[1], $view.Percentage, $view.Reset, $view.Value, $window.FindResource($Provider.Accent))
    }
    $Provider.List.ItemsSource = @($rows)
    $message = $Provider.Message
    $tooltip = $message
    if ($snapshot) {
        $captured = ConvertTo-LocalTime $snapshot.CapturedAt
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
            if (!(ConvertTo-LocalTime $result.CapturedAt)) { throw "$($Provider.Name) usage unavailable. $($result.Error)" }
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

    # A hidden side does not start its command-line program.
    if (!$Provider.Process -and $Provider.Panel.Visibility -eq 'Visible' -and $Now -ge $Provider.RefreshAt) {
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

# Shows both sides, or one side in the full width.
function Show-Sides {
    $show = $widgetHost.Settings.QuotaShow
    foreach ($provider in @($claude, $codex)) {
        $provider.Panel.Visibility = if ($show -in 'Both', $provider.Name) { 'Visible' } else { 'Collapsed' }
        $alone = $show -eq $provider.Name
        $column = if ($alone -or $provider.Name -eq 'Claude') { 0 } else { 2 }
        [Windows.Controls.Grid]::SetColumn($provider.Panel, $column)
        [Windows.Controls.Grid]::SetColumnSpan($provider.Panel, $(if ($alone) { 3 } else { 1 }))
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
            $savedAt = ConvertTo-LocalTime $saved.CapturedAt
            if ($savedAt -and (!$claude.Snapshot -or $savedAt -gt (ConvertTo-LocalTime $claude.Snapshot.CapturedAt))) {
                $claude.Snapshot = $saved
            }
        }
        catch {
            # The timed check still supplies Claude usage when this file is unreadable.
        }
    }

    foreach ($provider in @($claude, $codex)) {
        try { Show-Quota $provider $now }
        catch {
            # An error in a timer would close the whole widget.
            $provider.Status.Text = 'Usage unavailable'
            $provider.Status.ToolTip = $_.Exception.GetBaseException().Message
        }
    }
}

try {
    Add-Type -Path (Join-Path $PSScriptRoot 'QuotaDisplayRow.cs')
    $xaml = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'QuotaWidget.xaml') -Raw -Encoding UTF8
    $window = [Windows.Markup.XamlReader]::Parse($xaml)
    $folder = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'DesktopQuotaWidget'
    $claudePath = Join-Path $folder 'claude-usage.json'
    $claude = @{
        Name = 'Claude'; Helper = Join-Path $PSScriptRoot 'ReadClaudeQuota.ps1'
        List = $window.FindName('ClaudeWindows'); Status = $window.FindName('ClaudeStatus')
        Panel = $window.FindName('ClaudePanel'); Accent = 'AccentOrange'; Snapshot = $null; Error = $null
        Message = 'Reading Claude usage'; RefreshAt = [DateTimeOffset]::MinValue
        Process = $null; Output = $null
    }
    $codex = @{
        Name = 'Codex'; Helper = Join-Path $PSScriptRoot 'ReadCodexQuota.ps1'
        List = $window.FindName('CodexWindows'); Status = $window.FindName('CodexStatus')
        Panel = $window.FindName('CodexPanel'); Accent = 'AccentGreen'; Snapshot = $null; Error = $null
        Message = 'Reading Codex usage'; RefreshAt = [DateTimeOffset]::MinValue
        Process = $null; Output = $null
    }

    Initialize-WidgetLayout
    $alerts = [UsageAlerts]::new((Join-Path ([WidgetSettings]::Folder) 'alerts.txt'))
    $timer = [Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromSeconds(2)
    $timer.Add_Tick({ Update-Quotas })
    $window.Add_Closed({
        $timer.Stop()
        foreach ($provider in @($claude, $codex)) {
            if ($provider.Process) { $provider.Process.Dispose() }
        }
    })
    # A new theme or option shows at once.
    $widgetHost.add_Changed({ Show-Sides; Update-Quotas })
    Show-Sides
    Update-Quotas
    $timer.Start()
    [void]$window.ShowDialog()
}
catch {
    $message = $_.Exception.GetBaseException().Message
    [void][Windows.MessageBox]::Show($message, 'AI Usage could not start', 'OK', 'Error')
    exit 1
}
