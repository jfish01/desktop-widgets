#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, System.Windows.Forms
. (Join-Path $PSScriptRoot 'WidgetLayout.ps1')

function Format-Memory {
    param([double]$Bytes)

    if ($Bytes -ge 1GB) { return '{0:N1} GiB' -f ($Bytes / 1GB) }
    return '{0:N0} MiB' -f ($Bytes / 1MB)
}

function Update-Usage {
    try {
        $usage = $sampler.Read()
        $cpuTotal.Text = if ($null -eq $usage.CpuPercent) { 'Sampling' } else { '{0:N1}%' -f $usage.CpuPercent }
        $cpuBar.Value = [double]$usage.CpuPercent
        $memoryPercent = 100.0 * $usage.UsedMemory / $usage.TotalMemory
        $memoryTotal.Text = '{0:N0}%  |  {1} used' -f $memoryPercent, (Format-Memory $usage.UsedMemory)
        $memoryTotal.ToolTip = '{0} of {1}' -f (Format-Memory $usage.UsedMemory), (Format-Memory $usage.TotalMemory)
        $memoryBar.Value = $memoryPercent
        $cpuApps.ItemsSource = @($usage.TopCpu | ForEach-Object {
            [pscustomobject]@{ Name = $_.Name; Value = '{0:N1}%' -f $_.CpuPercent }
        })
        $memoryApps.ItemsSource = @($usage.TopMemory | ForEach-Object {
            [pscustomobject]@{ Name = $_.Name; Value = Format-Memory $_.WorkingSet }
        })
        $cpuEmpty.Visibility = if ($usage.TopCpu.Length -eq 0) { 'Visible' } else { 'Collapsed' }
        $cpuEmpty.Text = if ($null -eq $usage.CpuPercent) { 'Sampling CPU...' } else { 'No measured CPU activity' }
        $statusLabel.Text = ''
        $statusLabel.ToolTip = $null
    }
    catch {
        $statusLabel.Text = 'Usage data unavailable'
        $statusLabel.ToolTip = $_.Exception.GetBaseException().Message
    }
}

try {
    Add-Type -Path (Join-Path $PSScriptRoot 'SystemUsage.cs')
    $xaml = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'UsageMonitor.xaml') -Raw -Encoding UTF8
    $window = [Windows.Markup.XamlReader]::Parse($xaml)

    $cpuTotal = $window.FindName('CpuTotal')
    $cpuBar = $window.FindName('CpuBar')
    $memoryTotal = $window.FindName('MemoryTotal')
    $memoryBar = $window.FindName('MemoryBar')
    $cpuApps = $window.FindName('CpuApps')
    $memoryApps = $window.FindName('MemoryApps')
    $cpuEmpty = $window.FindName('CpuEmpty')
    $statusLabel = $window.FindName('Status')
    $sampler = [SystemUsage]::new()
    Initialize-WidgetLayout

    $timer = [Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromSeconds(2)
    $timer.Add_Tick({ Update-Usage })
    $window.Add_Closed({ $timer.Stop() })
    $widgetHost.add_Changed({ $timer.Interval = [TimeSpan]::FromSeconds($widgetHost.Settings.UpdateSeconds) })
    Update-Usage
    $timer.Start()
    [void]$window.ShowDialog()
}
catch {
    $message = $_.Exception.GetBaseException().Message
    [void][Windows.MessageBox]::Show($message, 'Usage Monitor could not start', 'OK', 'Error')
    exit 1
}
