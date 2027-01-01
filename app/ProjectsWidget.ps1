#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, System.Windows.Forms, System.Web.Extensions
. (Join-Path $PSScriptRoot 'WidgetLayout.ps1')
. (Join-Path $PSScriptRoot 'QuotaFormat.ps1')
. (Join-Path $PSScriptRoot 'ProjectSync.ps1')

function Start-Sync {
    $state.TriedAt = [DateTimeOffset]::Now
    try {
        $proc = [Diagnostics.ProcessStartInfo]::new()
        $proc.FileName = Join-Path $env:SystemRoot 'System32/WindowsPowerShell/v1.0/powershell.exe'
        $proc.Arguments = '-NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "{0}" -Folder "{1}"' -f (Join-Path $PSScriptRoot 'SyncProjects.ps1'), $folder
        $proc.UseShellExecute = $false
        $proc.CreateNoWindow = $true
        $proc.RedirectStandardOutput = $true
        $state.Process = [Diagnostics.Process]::Start($proc)
        $state.Output = $state.Process.StandardOutput.ReadToEndAsync()
    }
    catch { $state.Error = 'Could not start the sync.' }
}

function Complete-Sync {
    if (!$state.Process -or !$state.Output.IsCompleted -or !$state.Process.HasExited) { return }
    try { $state.Error = ($state.Output.GetAwaiter().GetResult() | ConvertFrom-Json).Error }
    catch { $state.Error = 'The sync stopped.' }
    finally {
        $state.Process.Dispose()
        $state.Process = $state.Output = $null
    }
}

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
    Complete-Sync
    Read-Projects
    # Numbers of another tracker are not shown.
    $saved = if ($state.Saved -and $state.Saved.Url -eq $settings.TrackerUrl) { $state.Saved }
    $syncedAt = if ($saved) { ConvertTo-LocalTime $saved.SyncedAt }
    if ($settings.TrackerUrl -ne $state.Url) { $state.Url = $settings.TrackerUrl; $state.Error = $null; $state.TriedAt = $null }
    if ($hasTracker -and !$state.Process -and (Test-SyncDue $now $syncedAt $state.TriedAt $settings.SyncMinutes)) { Start-Sync }

    $mark = "$($state.Stamp)|$($settings.TrackerUrl)"
    if ($mark -ne $state.Shown) {
        $list.ItemsSource = @(ConvertTo-ProjectRow $saved)
        $state.Shown = $mark
    }
    $empty.Text = if (!$hasTracker) { 'Right-click this widget, choose Projects settings, and add the address of your Build Tracker.' }
        elseif (!$saved -and $state.Process) { 'Reading your projects. This takes about half a minute.' }
        elseif (!$saved) { 'No projects yet.' }
        elseif (!@($saved.Projects).Count) { 'The Build Tracker has no open projects.' }
    $empty.Visibility = if ($empty.Text) { 'Visible' } else { 'Collapsed' }
    $syncButton.IsEnabled = $hasTracker -and !$state.Process
    $view = Format-Sync $now $syncedAt $settings.SyncMinutes ([bool]$state.Process) $(if ($hasTracker) { $state.Error })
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
    $syncButton = $window.FindName('SyncButton')
    $state = @{ Process = $null; Output = $null; Error = $null; TriedAt = $null; Stamp = -1; Saved = $null; Shown = $null; Url = $null }

    $list.AddHandler([Windows.Controls.Primitives.ButtonBase]::ClickEvent, [Windows.RoutedEventHandler]{
        param($source, $e)
        $row = $e.OriginalSource.DataContext
        $url = $widgetHost.Settings.TrackerUrl
        if ($row -isnot [ProjectRow] -or ![WidgetSettings]::IsTracker($url)) { return }
        try { Start-Process (Get-ProjectLink $url $row) }
        catch { $state.Error = 'Could not open the browser.' }
    })
    $syncButton.Add_Click({ if (!$state.Process) { Start-Sync; Update-Projects } })
    Initialize-WidgetLayout

    $timer = [Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromSeconds(2)
    # The next check tries again. An error in a timer would close the whole widget.
    $update = { try { Update-Projects } catch { $status.Text = 'Projects unavailable'; $status.ToolTip = $_.Exception.GetBaseException().Message } }
    $timer.Add_Tick($update)
    $window.Add_Closed({ $timer.Stop(); if ($state.Process) { $state.Process.Dispose() } })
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
