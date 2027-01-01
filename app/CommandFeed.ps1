#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, System.Windows.Forms, System.Web.Extensions
. (Join-Path $PSScriptRoot 'WidgetLayout.ps1')
. (Join-Path $PSScriptRoot 'ShowAlert.ps1')

function Set-Status {
    param([string]$Text, [string]$Detail)
    $statusLabel.Text = $Text
    $statusLabel.ToolTip = if ($Detail) { $Detail } else { $null }
}

function Show-Pause {
    $paused = [IO.File]::Exists($pausePath)
    $pauseButton.Content = if ($paused) { 'Resume' } else { 'Pause' }
    $pauseButton.ToolTip = if ($paused) { 'Record new commands again' } else { 'Stop recording new commands' }
    if ($paused) { Set-Status 'Paused' 'New commands are not recorded.' }
    elseif ($statusLabel.Text -eq 'Paused') { Set-Status '' }
}

function Update-Feed {
    try {
        $log.Update([DateTime]::Now)
        foreach ($row in $log.TakeLong($widgetHost.Settings.CommandMinutes)) {
            if ($widgetHost.Settings.CommandOn) { try { Send-CommandAlert $row } catch { } }
        }
        $emptyLabel.Visibility = if ($log.Rows.Count) { 'Collapsed' } else { 'Visible' }
        Show-Pause
        if ($statusLabel.Text -ne 'Paused') { Set-Status $(if ($log.Running) { "$($log.Running) running" }) }
    }
    # The next check tries again. An error in a timer would close the whole widget.
    catch { Set-Status 'Feed unavailable' $_.Exception.GetBaseException().Message }
}

try {
    $webAssembly = [Web.Script.Serialization.JavaScriptSerializer].Assembly.Location
    Add-Type -Path (Join-Path $PSScriptRoot 'CommandLog.cs') -ReferencedAssemblies $webAssembly, 'System.Core', 'WindowsBase'
    $xaml = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'CommandFeed.xaml') -Raw -Encoding UTF8
    $window = [Windows.Markup.XamlReader]::Parse($xaml)
    # Not in AppData: Windows can give a packaged app, such as the Claude app, a private copy of new AppData folders.
    $dataFolder = Join-Path ([Environment]::GetFolderPath('UserProfile')) '.command-feed'
    [void][IO.Directory]::CreateDirectory($dataFolder)
    $pausePath = Join-Path $dataFolder 'paused'

    $pauseButton = $window.FindName('PauseButton')
    $statusLabel = $window.FindName('Status')
    $emptyLabel = $window.FindName('Empty')
    $commands = $window.FindName('Commands')
    $log = [CommandLog]::new((Join-Path $dataFolder 'events.jsonl'))
    $commands.ItemsSource = $log.Rows

    $commands.AddHandler([Windows.Controls.Primitives.ButtonBase]::ClickEvent, [Windows.RoutedEventHandler]{
        param($source, $e)
        $row = $e.OriginalSource.DataContext
        if ($row -is [CommandRow]) { $row.Open = !$row.Open }
    })
    $pauseButton.Add_Click({
        try {
            if ([IO.File]::Exists($pausePath)) { [IO.File]::Delete($pausePath) } else { [IO.File]::WriteAllText($pausePath, '') }
            Update-Feed
        }
        catch { Set-Status 'Could not pause' $_.Exception.GetBaseException().Message }
    })
    $window.FindName('ClearButton').Add_Click({
        try { $log.Clear(); Update-Feed }
        catch { Set-Status 'Could not clear' $_.Exception.GetBaseException().Message }
    })
    Initialize-WidgetLayout

    $timer = [Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromSeconds(1)
    $timer.Add_Tick({ Update-Feed })
    $window.Add_Closed({ $timer.Stop() })
    Update-Feed
    $timer.Start()
    [void]$window.ShowDialog()
}
catch {
    $message = $_.Exception.GetBaseException().Message
    [void][Windows.MessageBox]::Show($message, 'Command Feed could not start', 'OK', 'Error')
    exit 1
}
