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
    }
    $window.FindName('OptionRow').Visibility = if ($label) { 'Visible' } else { 'Collapsed' }
    $window.FindName('OptionLabel').Text = $label
    $window.FindName('WidgetNote').Text = switch ($title) {
        'Command Feed' { 'Commands are recorded also when this widget is off. Choose Paused to stop that.' }
        'AI Usage' { 'The widget does not ask for the usage of a hidden side.' }
        'Quick Files' { 'To change a link, right-click it on the widget.' }
        'Power settings' { 'This only changes how the widget looks. It does not change your power plan.' }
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
        'Command Feed' { Select-Choice $optionChoices $(if ([IO.File]::Exists($pausePath)) { 'Paused' } else { 'On' }) }
    }

    Select-Choice $themes $settings.Theme
    Select-Choice $accents $settings.Accent
    if (!$opacityTimer.IsEnabled) {
        $script:loading = $true
        $opacitySlider.Value = $settings.Opacity
        $script:loading = $false
        $opacityLabel.Text = "Background opacity: $($settings.Opacity)%"
    }
    $lockSwitch.IsChecked = $settings.Locked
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
    $opacityLabel = $window.FindName('OpacityLabel')
    $opacitySlider = $window.FindName('OpacitySlider')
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

    # Saves the opacity a moment after the last movement of the slider.
    $opacityTimer = [Windows.Threading.DispatcherTimer]::new()
    $opacityTimer.Interval = [TimeSpan]::FromMilliseconds(150)
    $opacityTimer.Add_Tick({
        $opacityTimer.Stop()
        $percent = [int]$opacitySlider.Value
        Save-Change { param($s) $s.Opacity = $percent }.GetNewClosure()
    })
    $opacitySlider.Add_ValueChanged({
        if ($script:loading) { return }
        $opacityLabel.Text = "Background opacity: $([int]$opacitySlider.Value)%"
        $opacityTimer.Stop()
        $opacityTimer.Start()
    })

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
        # A last movement of the slider can still wait.
        if ($opacityTimer.IsEnabled) {
            $opacityTimer.Stop()
            $percent = [int]$opacitySlider.Value
            try {
                [WidgetSettings]::Update({ param($s) $s.Opacity = $percent }.GetNewClosure())
                [WidgetWindow]::Tell([WidgetWindow]::Refresh)
            }
            catch { }
        }
    })
    [void]$window.ShowDialog()
}
catch {
    $message = $_.Exception.GetBaseException().Message
    [void][Windows.MessageBox]::Show($message, 'Widget settings could not start', 'OK', 'Error')
    exit 1
}
