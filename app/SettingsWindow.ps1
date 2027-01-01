#Requires -Version 5.1
# The settings of all widgets. It is a program of its own, so a problem here does not stop a widget.
param([string]$Widget)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, System.Windows.Forms
. (Join-Path $PSScriptRoot 'WidgetLayout.ps1')
. (Join-Path $PSScriptRoot 'Shortcuts.ps1')

$titles = @([WidgetSettings]::Widgets | ForEach-Object { $_[0] })

function Set-Status {
    param([string]$Text)
    $status.Text = $Text
    $status.Visibility = if ($Text) { 'Visible' } else { 'Collapsed' }
}

# Saves one change and shows it in all widgets.
function Save-Change {
    param([scriptblock]$Change)
    try {
        [WidgetSettings]::Update($Change)
        [WidgetWindow]::Tell([WidgetWindow]::Refresh)
        Set-Status ''
    }
    catch { Set-Status "Could not save. $($_.Exception.GetBaseException().Message)" }
    Show-Settings
}

function Add-Choice {
    param($Panel, [string]$Name, [string]$Value, [switch]$Color)

    $choice = [Windows.Controls.RadioButton]::new()
    $choice.Tag = $Value
    $choice.GroupName = $Panel.Name
    if ($Color) {
        $choice.Width = $choice.Height = 32
        $choice.Padding = 0
        $choice.ToolTip = $Name
    }
    else { $choice.Content = $Name }
    [Windows.Automation.AutomationProperties]::SetName($choice, $Name)
    [void]$Panel.Children.Add($choice)
}

function Select-Choice {
    param($Panel, [string]$Value)
    foreach ($choice in $Panel.Children) { $choice.IsChecked = $choice.Tag -eq $Value }
}

# The choice that was clicked, or nothing.
function Get-Clicked { param($Click) if ($Click.OriginalSource -is [Windows.Controls.RadioButton]) { $Click.OriginalSource } }

# A widget needs a moment to open or close. Until then the switch shows what was asked.
function Test-On {
    param([string]$Title)
    $open = [WidgetControl]::IsOpen($Title)
    $ask = $asked[$Title]
    if ($ask) {
        if ($open -ne $ask.On -and [DateTime]::Now -lt $ask.Until) { return $ask.On }
        $asked.Remove($Title)
    }
    $open
}

function Switch-Widget {
    param([string]$Title, [bool]$On)
    $asked[$Title] = @{ On = $On; Until = [DateTime]::Now.AddSeconds(15) }
    try {
        if ($On) { [WidgetControl]::TurnOn($Title) } else { [WidgetControl]::TurnOff($Title) }
        Set-Status ''
    }
    catch {
        $asked.Remove($Title)
        Set-Status $_.Exception.GetBaseException().Message
    }
    Show-Settings
}

# The one option that some widgets have.
function Show-Widget {
    $title = $titles[$list.SelectedIndex]
    $window.FindName('WidgetName').Text = $title
    $optionChoices.Children.Clear()
    $label = $null
    switch ($title) {
        'Usage Monitor' {
            $label = 'Update every'
            foreach ($seconds in [WidgetSettings]::UpdateChoices) { Add-Choice $optionChoices "$seconds seconds" $seconds }
        }
        'AI Usage' {
            $label = 'Show'
            foreach ($side in [WidgetSettings]::QuotaChoices) { Add-Choice $optionChoices $side $side }
        }
        'Command Feed' {
            $label = 'Record commands'
            Add-Choice $optionChoices 'On' 'On'
            Add-Choice $optionChoices 'Paused' 'Paused'
        }
        'Projects' {
            $label = 'Sync every'
            $names = @{ 15 = '15 minutes'; 60 = '1 hour'; 240 = '4 hours'; 1440 = '1 day' }
            foreach ($minutes in [WidgetSettings]::SyncChoices) { Add-Choice $optionChoices $names[$minutes] $minutes }
            $trackerBox.Text = [WidgetSettings]::Load().TrackerUrl
        }
    }
    $window.FindName('OptionRow').Visibility = if ($label) { 'Visible' } else { 'Collapsed' }
    $window.FindName('OptionLabel').Text = $label
    $window.FindName('TrackerRow').Visibility = if ($title -eq 'Projects') { 'Visible' } else { 'Collapsed' }
    $window.FindName('WidgetNote').Text = switch ($title) {
        'Command Feed' { 'Commands are recorded also when this widget is off. Choose Paused to stop that.' }
        'AI Usage' { 'The widget does not ask for the usage of a hidden side.' }
        'Quick Files' { 'To change a link, right-click it on the widget.' }
        'Power settings' { 'This only changes how the widget looks. It does not change your power plan.' }
        'Projects' { 'Each sync asks Claude Code to read the tracker, which uses a little of your Claude usage. The tracker is never changed.' }
        default { '' }
    }
    Show-Settings
}

# Shows the saved settings. Another program can also change them, so this runs every second.
function Show-Settings {
    # A widget can be writing the file at this moment. The next check tries again.
    try { $settings = [WidgetSettings]::Load() } catch { return }
    $look = "$($settings.Theme)|$($settings.Accent)"
    if ($look -ne $script:look) {
        $script:look = $look
        [WidgetTheme]::Apply($window.Resources, $settings.Theme, $settings.Accent)
        $settingsHost.SetDark([WidgetTheme]::IsDark($settings.Theme))
        foreach ($panel in $accents, $widgetAccents) {
            foreach ($choice in $panel.Children) {
                if ([WidgetTheme]::AccentChoices -contains $choice.Tag) {
                    $choice.Background = [WidgetTheme]::AccentBrush($settings.Theme, $choice.Tag)
                }
            }
        }
    }

    $title = $titles[$list.SelectedIndex]
    foreach ($name in $titles) { $switches[$name].IsChecked = Test-On $name }
    $showSwitch.IsChecked = $switches[$title].IsChecked
    $own = ''
    [void]$settings.Accents.TryGetValue($title, [ref]$own)
    Select-Choice $widgetAccents $own
    switch ($title) {
        'Usage Monitor' { Select-Choice $optionChoices $settings.UpdateSeconds }
        'AI Usage' { Select-Choice $optionChoices $settings.QuotaShow }
        'Projects' { Select-Choice $optionChoices $settings.SyncMinutes }
        'Command Feed' { Select-Choice $optionChoices $(if ([IO.File]::Exists($pausePath)) { 'Paused' } else { 'On' }) }
    }

    Select-Choice $themes $settings.Theme
    Select-Choice $accents $settings.Accent
    if (!$sliderTimer.IsEnabled) {
        # The size that fits depends on the main screen.
        $shown = [WidgetSettings]::Load()
        $shown.Fit([WidgetWindow]::MainArea())
        $script:loading = $true
        try {
            $sizeSlider.Maximum = [Math]::Max([WidgetHost+Sizer]::Largest(), $sizeSlider.Minimum + 2)
            foreach ($entry in $sliders) {
                $value = & $entry.Read $(if ($entry.Slider -eq $sizeSlider) { $shown } else { $settings })
                $entry.Slider.Value = $value
                $entry.Label.Text = & $entry.Text $value
            }
        }
        finally { $script:loading = $false }
    }
    $lockSwitch.IsChecked = $settings.Locked
    foreach ($name in $flags.Keys) { $window.FindName($name).IsChecked = $settings.($flags[$name]) }
}

# A slider saves its value a moment after the last movement.
function Add-Slider {
    param([string]$Name, [scriptblock]$Text, [scriptblock]$Save, [scriptblock]$Read)

    $entry = @{ Slider = $window.FindName("$($Name)Slider"); Label = $window.FindName("$($Name)Label"); Text = $Text; Save = $Save; Read = $Read; Waiting = $false }
    $entry.Slider.Tag = $entry
    $entry.Slider.Add_ValueChanged({
        param($source, $e)
        if ($script:loading) { return }
        $source.Tag.Label.Text = & $source.Tag.Text ([int]$source.Value)
        $source.Tag.Waiting = $true
        $sliderTimer.Stop()
        $sliderTimer.Start()
    })
    $sliders.Add($entry)
}

function Save-Sliders {
    foreach ($entry in $sliders) {
        if (!$entry.Waiting) { continue }
        $entry.Waiting = $false
        try { & $entry.Save ([int]$entry.Slider.Value); Set-Status '' }
        catch { Set-Status "Could not save. $($_.Exception.GetBaseException().Message)" }
    }
    [WidgetWindow]::Tell([WidgetWindow]::Refresh)
}

function Save-Tracker {
    $url = $trackerBox.Text.Trim() -replace '[#?].*$', ''
    if ($url -eq [WidgetSettings]::Load().TrackerUrl) { $trackerBox.Text = $url; return }
    if ($url -and ![WidgetSettings]::IsTracker($url)) {
        Set-Status 'This is not the address of a Claude artifact. It starts with https://claude.ai/artifact/'
        return
    }
    $trackerBox.Text = $url
    Save-Change { param($s) $s.TrackerUrl = $url }.GetNewClosure()
}

function Show-Startup { $startSwitch.IsChecked = @(Get-WidgetShortcut $root $startupFolder).Count -gt 0 }

try {
    # One settings window at a time.
    if (![WidgetControl]::Claim('settings-window', { [WidgetWindow]::ShowSettings([Array]::IndexOf($titles, $Widget)) })) { exit 0 }

    $xaml = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'SettingsWindow.xaml') -Raw -Encoding UTF8
    $window = [Windows.Markup.XamlReader]::Parse($xaml)
    $settingsHost = [SettingsHost]::new($window)
    $status = $window.FindName('Status')
    $tabs = $window.FindName('Tabs')
    $list = $window.FindName('WidgetList')
    $showSwitch = $window.FindName('ShowSwitch')
    $widgetAccents = $window.FindName('WidgetAccents')
    $optionChoices = $window.FindName('OptionChoices')
    $themes = $window.FindName('Themes')
    $accents = $window.FindName('Accents')
    $sizeSlider = $window.FindName('SizeSlider')
    $trackerBox = $window.FindName('TrackerBox')
    $lockSwitch = $window.FindName('LockSwitch')
    $startSwitch = $window.FindName('StartSwitch')
    $script:look = $null
    $script:loading = $false
    $asked = @{}
    $switches = @{}
    $root = Split-Path -Parent $PSScriptRoot
    $startupFolder = [Environment]::GetFolderPath('Startup')
    $feedFolder = Join-Path ([Environment]::GetFolderPath('UserProfile')) '.command-feed'
    $pausePath = Join-Path $feedFolder 'paused'
    $clickEvent = [Windows.Controls.Primitives.ButtonBase]::ClickEvent

    foreach ($name in $titles) {
        $switch = [Windows.Controls.CheckBox]::new()
        $switch.Tag = $name
        [Windows.Automation.AutomationProperties]::SetName($switch, $name)
        [Windows.Controls.DockPanel]::SetDock($switch, 'Right')
        $text = [Windows.Controls.TextBlock]::new()
        $text.Text = $name
        $text.VerticalAlignment = 'Center'
        $row = [Windows.Controls.DockPanel]::new()
        [void]$row.Children.Add($switch)
        [void]$row.Children.Add($text)
        $item = [Windows.Controls.ListBoxItem]::new()
        $item.Content = $row
        [Windows.Automation.AutomationProperties]::SetName($item, "$name settings")
        [void]$list.Items.Add($item)
        $switches[$name] = $switch
    }
    Add-Choice $widgetAccents 'Same as all' ''
    Add-Choice $accents 'Original colors' ([WidgetSettings]::OriginalAccent)
    foreach ($panel in $widgetAccents, $accents) {
        foreach ($color in [WidgetTheme]::AccentChoices) { Add-Choice $panel $color $color -Color }
    }
    foreach ($theme in [WidgetTheme]::ThemeChoices) { Add-Choice $themes $theme $theme }

    $sliders = [Collections.Generic.List[object]]::new()
    $sliderTimer = [Windows.Threading.DispatcherTimer]::new()
    $sliderTimer.Interval = [TimeSpan]::FromMilliseconds(150)
    $sliderTimer.Add_Tick({ $sliderTimer.Stop(); Save-Sliders; Show-Settings })
    $sizer = [WidgetHost+Sizer]::new()
    Add-Slider 'Size' { param($v) 'Widget size: {0:0}%' -f (100 * $v / [WidgetSettings]::DefaultWidth) } { param($v) $sizer.Set($v) } { param($s) $s.Width }
    Add-Slider 'Opacity' { param($v) "Background opacity: $v%" } { param($v) [WidgetSettings]::Update({ param($s) $s.Opacity = $v }.GetNewClosure()) } { param($s) $s.Opacity }
    Add-Slider 'Warn' { param($v) "When Claude or Codex usage reaches $v%" } { param($v) [WidgetSettings]::Update({ param($s) $s.SetWarnPercent($v) }.GetNewClosure()) } { param($s) $s.WarnPercent }
    Add-Slider 'Final' { param($v) "When Claude or Codex usage reaches $v%" } { param($v) [WidgetSettings]::Update({ param($s) $s.SetFinalPercent($v) }.GetNewClosure()) } { param($s) $s.FinalPercent }
    Add-Slider 'Command' { param($v) "When a command finishes or fails after $v $(if ($v -eq 1) { 'minute' } else { 'minutes' }) or more" } { param($v) [WidgetSettings]::Update({ param($s) $s.CommandMinutes = $v }.GetNewClosure()) } { param($s) $s.CommandMinutes }

    # Switches that only save a yes or a no.
    $flags = @{ SnapSwitch = 'Snap'; WarnSwitch = 'WarnOn'; FinalSwitch = 'FinalOn'; CommandSwitch = 'CommandOn' }
    foreach ($name in $flags.Keys) {
        $window.FindName($name).Add_Click({
            param($source, $e)
            $field = $flags[$source.Name]
            $on = $source.IsChecked -eq $true
            Save-Change { param($s) $s.$field = $on }.GetNewClosure()
        })
    }
    $trackerBox.Add_LostKeyboardFocus({ Save-Tracker })
    $trackerBox.Add_KeyDown({ param($source, $e) if ($e.Key -eq 'Return') { Save-Tracker } })

    $list.AddHandler($clickEvent, [Windows.RoutedEventHandler]{
        param($source, $e)
        $switch = $e.OriginalSource
        if ($switch -is [Windows.Controls.CheckBox]) { Switch-Widget $switch.Tag ($switch.IsChecked -eq $true) }
    })
    $showSwitch.Add_Click({ Switch-Widget $titles[$list.SelectedIndex] ($showSwitch.IsChecked -eq $true) })
    $widgetAccents.AddHandler($clickEvent, [Windows.RoutedEventHandler]{
        param($source, $e)
        $choice = Get-Clicked $e
        if (!$choice) { return }
        $title = $titles[$list.SelectedIndex]
        $value = $choice.Tag
        Save-Change { param($s) $s.SetAccent($title, $value) }.GetNewClosure()
    })
    $optionChoices.AddHandler($clickEvent, [Windows.RoutedEventHandler]{
        param($source, $e)
        $choice = Get-Clicked $e
        if (!$choice) { return }
        $value = $choice.Tag
        switch ($titles[$list.SelectedIndex]) {
            'Usage Monitor' { Save-Change { param($s) $s.UpdateSeconds = [int]$value }.GetNewClosure() }
            'AI Usage' { Save-Change { param($s) $s.QuotaShow = $value }.GetNewClosure() }
            'Projects' { Save-Change { param($s) $s.SyncMinutes = [int]$value }.GetNewClosure() }
            'Command Feed' {
                # The same file as the Pause button of the widget. The hook program reads it.
                try {
                    [void][IO.Directory]::CreateDirectory($feedFolder)
                    if ($value -eq 'Paused') { [IO.File]::WriteAllText($pausePath, '') } else { [IO.File]::Delete($pausePath) }
                    Set-Status ''
                }
                catch { Set-Status $_.Exception.GetBaseException().Message }
                Show-Settings
            }
        }
    })
    $themes.AddHandler($clickEvent, [Windows.RoutedEventHandler]{
        param($source, $e)
        $choice = Get-Clicked $e
        if (!$choice) { return }
        $value = $choice.Tag
        Save-Change { param($s) $s.Theme = $value }.GetNewClosure()
    })
    $accents.AddHandler($clickEvent, [Windows.RoutedEventHandler]{
        param($source, $e)
        $choice = Get-Clicked $e
        if (!$choice) { return }
        $value = $choice.Tag
        Save-Change { param($s) $s.Accent = $value }.GetNewClosure()
    })
    $window.FindName('ResetButton').Add_Click({ Save-Change { param($s) $s.ResetLook() } })
    $lockSwitch.Add_Click({
        $locked = $lockSwitch.IsChecked -eq $true
        Save-Change { param($s) $s.Locked = $locked }.GetNewClosure()
    })
    $startSwitch.Add_Click({
        try {
            Set-WidgetShortcut $root $startupFolder '--saved' ($startSwitch.IsChecked -eq $true)
            Set-Status ''
        }
        catch { Set-Status $_.Exception.GetBaseException().Message }
        Show-Startup
    })
    $settingsHost.add_WidgetAsked({
        param($number)
        $tabs.SelectedIndex = 0
        $list.SelectedIndex = $number
    })

    $list.SelectedIndex = [Math]::Max(0, [Array]::IndexOf($titles, $Widget))
    Show-Widget
    Show-Startup
    $list.Add_SelectionChanged({ if ($list.SelectedIndex -ge 0) { Show-Widget } })
    $timer = [Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromSeconds(1)
    # The next check tries again. An error in a timer would close the window.
    $timer.Add_Tick({ try { Show-Settings } catch { Set-Status $_.Exception.GetBaseException().Message } })
    $timer.Start()
    $window.Add_Closed({
        $timer.Stop()
        # A last movement of a slider can still wait.
        if ($sliderTimer.IsEnabled) { $sliderTimer.Stop(); Save-Sliders }
    })
    # The last size, but never larger than the main screen. The window opens in the middle of that screen.
    $size = try { [WidgetSettings]::Load().Window } catch { [WidgetSettings]::WindowWidth, [WidgetSettings]::WindowHeight }
    $window.Width = [Math]::Min($size[0], [Windows.SystemParameters]::WorkArea.Width)
    $window.Height = [Math]::Min($size[1], [Windows.SystemParameters]::WorkArea.Height)
    $window.Add_Closing({
        $box = $window.RestoreBounds
        if ($box.IsEmpty) { return }
        $size = [int[]]([Math]::Round($box.Width), [Math]::Round($box.Height))
        try { [WidgetSettings]::Update({ param($s) $s.Window = $size }.GetNewClosure()) } catch { }
    })
    [void]$window.ShowDialog()
}
catch {
    $message = $_.Exception.GetBaseException().Message
    [void][Windows.MessageBox]::Show($message, 'Widget settings could not start', 'OK', 'Error')
    exit 1
}
