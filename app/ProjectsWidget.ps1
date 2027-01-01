#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, System.Windows.Forms, System.Web.Extensions
. (Join-Path $PSScriptRoot 'WidgetLayout.ps1')
. (Join-Path $PSScriptRoot 'QuotaFormat.ps1')
. (Join-Path $PSScriptRoot 'ProjectSync.ps1')

# Reads the saved numbers again only after the file changed.
function Read-Projects {
    $file = [IO.FileInfo]::new($path)
    $stamp = if ($file.Exists) { $file.LastWriteTimeUtc.Ticks } else { 0 }
    if ($stamp -eq $state.Stamp) { return }
    $state.Saved = if ($file.Exists) { [IO.File]::ReadAllText($path) | ConvertFrom-Json }
    $state.Stamp = $stamp
}

function Update-Projects {
    $now = [DateTimeOffset]::Now
    $settings = $widgetHost.Settings
    $hasTracker = [WidgetSettings]::IsTracker($settings.TrackerUrl)
    Read-Projects
    # Numbers of another tracker are not shown.
    $saved = if ($state.Saved -and $state.Saved.Url -eq $settings.TrackerUrl) { $state.Saved }
    $syncedAt = if ($saved) { ConvertTo-LocalTime $saved.SyncedAt }

    $mark = "$($state.Stamp)|$($settings.TrackerUrl)"
    if ($mark -ne $state.Shown) {
        $list.ItemsSource = @(ConvertTo-ProjectRow $saved)
        $state.Shown = $mark
    }
    $empty.Text = if (!$hasTracker) { 'Right-click this widget, choose Projects settings, and add the address of your Build Tracker.' }
        elseif (!$saved) { 'No sync yet. A scheduled task in the Claude app updates this widget. See the README.' }
        elseif (!@($saved.Projects).Count) { 'The Build Tracker has no open projects.' }
    $empty.Visibility = if ($empty.Text) { 'Visible' } else { 'Collapsed' }
    $view = Format-Sync $now $syncedAt
    $status.Text = $view.Text
    $status.ToolTip = $view.Detail
    $status.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $(if ($view.Old) { 'Warning' } else { 'TextMuted' }))
}

try {
    Add-Type -Path (Join-Path $PSScriptRoot 'ProjectCount.cs') -ReferencedAssemblies ([Web.Script.Serialization.JavaScriptSerializer].Assembly.Location), 'System.Core'
    $xaml = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'ProjectsWidget.xaml') -Raw -Encoding UTF8
    $window = [Windows.Markup.XamlReader]::Parse($xaml)
    $folder = [WidgetSettings]::Folder
    [void][IO.Directory]::CreateDirectory($folder)
    $path = Join-Path $folder 'projects.json'
    $list = $window.FindName('Projects')
    $empty = $window.FindName('Empty')
    $status = $window.FindName('Status')
    $state = @{ Stamp = -1; Saved = $null; Shown = $null }

    $list.AddHandler([Windows.Controls.Primitives.ButtonBase]::ClickEvent, [Windows.RoutedEventHandler]{
        param($source, $e)
        $row = $e.OriginalSource.DataContext
        $url = $widgetHost.Settings.TrackerUrl
        if ($row -isnot [ProjectRow] -or ![WidgetSettings]::IsTracker($url)) { return }
        try { Start-Process (Get-ProjectLink $url $row) }
        catch { $status.Text = 'Could not open the browser' }
    })
    Initialize-WidgetLayout

    $timer = [Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromSeconds(2)
    # The next check tries again. An error in a timer would close the whole widget.
    $update = { try { Update-Projects } catch { $status.Text = 'Projects unavailable'; $status.ToolTip = $_.Exception.GetBaseException().Message } }
    $timer.Add_Tick($update)
    $window.Add_Closed({ $timer.Stop() })
    $widgetHost.add_Changed($update)
    & $update
    $timer.Start()
    [void]$window.ShowDialog()
}
catch {
    $message = $_.Exception.GetBaseException().Message
    [void][Windows.MessageBox]::Show($message, 'Projects could not start', 'OK', 'Error')
    exit 1
}
