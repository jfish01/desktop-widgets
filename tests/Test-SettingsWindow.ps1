# Opens the real widgets and the settings window, and uses them with the mouse.
# It moves the mouse for about a minute, so it runs only on GitHub, or when the variable CI is set.
$ErrorActionPreference = 'Stop'
if (!$env:CI) { 'SKIP  This test moves the mouse. Set the variable CI to run it.'; exit 0 }
$folder = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid())
$env:DESKTOP_WIDGETS_FOLDER = $folder
$app = Join-Path (Split-Path -Parent $PSScriptRoot) 'app'
Add-Type -AssemblyName PresentationFramework, UIAutomationClient, UIAutomationTypes, System.Drawing, System.Windows.Forms
. (Join-Path $app 'WidgetLayout.ps1')
Add-Type -Namespace Test -Name Mouse -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y); [DllImport("user32.dll")] public static extern void mouse_event(uint flags, uint x, uint y, uint data, UIntPtr extra);'
$script:failed = 0

function Assert-Equal {
    param([string]$Name, $Expected, $Actual)
    if ("$Expected" -eq "$Actual") { "PASS  $Name" }
    else { $script:failed++; "FAIL  $Name : expected '$Expected', got '$Actual'"; Save-Picture "fail-$($script:failed)" }
}

function Wait-Until {
    param([scriptblock]$Condition, [int]$Seconds = 30)
    $end = [DateTime]::Now.AddSeconds($Seconds)
    while ([DateTime]::Now -lt $end) { if (& $Condition) { return $true }; Start-Sleep -Milliseconds 200 }
    $false
}

function Save-Picture {
    param([string]$Name, [int[]]$Area)
    if (!$env:WIDGET_PICTURES) { return }
    [void][IO.Directory]::CreateDirectory($env:WIDGET_PICTURES)
    $screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    if (!$Area) { $Area = 0, 0, $screen.Width, $screen.Height }
    $picture = [Drawing.Bitmap]::new($Area[2], $Area[3])
    $canvas = [Drawing.Graphics]::FromImage($picture)
    $canvas.CopyFromScreen($Area[0], $Area[1], 0, 0, $picture.Size)
    $picture.Save((Join-Path $env:WIDGET_PICTURES "$Name.png"))
    $canvas.Dispose(); $picture.Dispose()
}

function Invoke-Mouse {
    param([int]$X, [int]$Y, [switch]$Right)
    [void][Test.Mouse]::SetCursorPos($X, $Y)
    Start-Sleep -Milliseconds 120
    $down, $up = if ($Right) { 8, 16 } else { 2, 4 }
    [Test.Mouse]::mouse_event($down, 0, 0, 0, [UIntPtr]::Zero)
    [Test.Mouse]::mouse_event($up, 0, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 500
}

$desktop = [Windows.Automation.AutomationElement]::RootElement
function Get-Named {
    param($Parent, [string]$Name, $Type)
    $condition = [Windows.Automation.AndCondition]::new(
        [Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::NameProperty, $Name),
        [Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::ControlTypeProperty, $Type))
    $Parent.FindFirst('Descendants', $condition)
}

function Invoke-Click {
    param($Parent, [string]$Name, $Type)
    $element = Get-Named $Parent $Name $Type
    if (!$element) { throw "Not found: $Name" }
    $r = $element.Current.BoundingRectangle
    Invoke-Mouse ($r.X + $r.Width / 2) ($r.Y + $r.Height / 2)
}

# A menu is a window of its own, so search for it from the desktop.
function Get-Menu { param([string]$Name) Get-Named $desktop $Name ([Windows.Automation.ControlType]::MenuItem) }

function Open-Menu {
    param([string]$Title)
    $b = [WidgetWindow]::Bounds([WidgetWindow]::Find($Title))
    Invoke-Mouse ($b[0] + $b[2] / 2) ($b[1] + 20) -Right
}

function Get-Open { (@([WidgetSettings]::Widgets | ForEach-Object { $_[0] } | Where-Object { [WidgetControl]::IsOpen($_) }) -join ',') }
function Get-Saved { [WidgetSettings]::Load() }

$type = [Windows.Automation.ControlType]
$all = 'Usage Monitor,Command Feed,Power settings,AI Usage,Quick Files'
$processes = @(Get-Process powershell, WidgetTray -ErrorAction SilentlyContinue | ForEach-Object Id)
try {
    if (!(Test-Path (Join-Path $app 'WidgetTray.exe'))) { & (Join-Path $app 'Build-Launcher.ps1') }
    (New-Object -ComObject Shell.Application).MinimizeAll()
    $launcher = Join-Path $app 'WidgetLauncher.exe'

    # Power settings is off before the start.
    [WidgetSettings]::Update({ param($s) $s.SetOn('Power settings', $false) })
    Start-Process $launcher '--saved'
    Assert-Equal 'start with Windows: only the widgets that are on' $true (Wait-Until { (Get-Open) -eq 'Usage Monitor,Command Feed,AI Usage,Quick Files' })
    Start-Process $launcher 'PowerWidget.ps1'
    Assert-Equal 'a desktop shortcut turns its widget on' "True " "$(Wait-Until { (Get-Open) -eq $all }) $((Get-Saved).Off -join ',')"
    Start-Sleep 4
    Save-Picture '1-graphite'
    $places = [WidgetWindow]::All() | ForEach-Object { "$([WidgetWindow]::Title($_)) $([WidgetWindow]::Bounds($_) -join ',')" } | Sort-Object

    # The right-click menu.
    Open-Menu 'AI Usage'
    Assert-Equal 'right-click: the menu opens' $true (Wait-Until { Get-Menu 'AI Usage settings' } 5)
    Save-Picture '2-menu'
    $r = (Get-Menu 'Command Feed').Current.BoundingRectangle
    Invoke-Mouse ($r.X + 60) ($r.Y + $r.Height / 2)
    Assert-Equal 'the menu turns another widget off, and this is saved' 'True Command Feed' "$(Wait-Until { ![WidgetControl]::IsOpen('Command Feed') } 10) $((Get-Saved).Off -join ',')"
    Start-Sleep 2
    $now = [WidgetWindow]::All() | ForEach-Object { "$([WidgetWindow]::Title($_)) $([WidgetWindow]::Bounds($_) -join ',')" } | Sort-Object
    Assert-Equal 'the other widgets do not move' (($places | Where-Object { $_ -notlike 'Command Feed*' }) -join ';') ($now -join ';')

    Open-Menu 'AI Usage'
    $r = (Get-Menu 'AI Usage settings').Current.BoundingRectangle
    Invoke-Mouse ($r.X + 60) ($r.Y + $r.Height / 2)
    Assert-Equal 'the menu opens the settings' $true (Wait-Until { Get-Named $desktop 'Widget settings' $type::Window })
    $settings = Get-Named $desktop 'Widget settings' $type::Window
    Start-Sleep 1
    Assert-Equal 'with the right widget' 'AI Usage' (Get-Named $settings 'AI Usage settings' $type::ListItem | Where-Object { $_.GetCurrentPattern([Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected } | ForEach-Object { 'AI Usage' })
    $b = $settings.Current.BoundingRectangle; $area = [int[]]($b.X, $b.Y, $b.Width, $b.Height)
    Save-Picture '3-settings-widgets' $area

    # Each widget.
    Invoke-Click $settings 'Command Feed' $type::CheckBox
    Assert-Equal 'a switch turns a widget on' "True " "$(Wait-Until { [WidgetControl]::IsOpen('Command Feed') }) $((Get-Saved).Off -join ',')"
    Invoke-Click $settings 'Show on desktop' $type::CheckBox
    Assert-Equal 'the other switch turns this widget off' 'True AI Usage' "$(Wait-Until { ![WidgetControl]::IsOpen('AI Usage') }) $((Get-Saved).Off -join ',')"
    Start-Sleep 2
    Invoke-Click $settings 'Show on desktop' $type::CheckBox
    Assert-Equal 'and on again' $true (Wait-Until { [WidgetControl]::IsOpen('AI Usage') })
    Invoke-Click $settings 'Claude' $type::RadioButton
    Invoke-Click $settings 'Blue' $type::RadioButton
    Assert-Equal 'AI Usage: one side and its own color' 'Claude Blue' "$((Get-Saved).QuotaShow) $((Get-Saved).AccentOf('AI Usage'))"
    Invoke-Click $settings 'Usage Monitor settings' $type::ListItem
    Invoke-Click $settings '5 seconds' $type::RadioButton
    Assert-Equal 'Usage Monitor: update time' 5 (Get-Saved).UpdateSeconds
    $pause = Join-Path $env:USERPROFILE '.command-feed\paused'
    Invoke-Click $settings 'Command Feed settings' $type::ListItem
    Invoke-Click $settings 'Paused' $type::RadioButton
    $paused = Test-Path $pause
    Save-Picture '4-settings-feed' $area
    Invoke-Click $settings 'On' $type::RadioButton
    Assert-Equal 'Command Feed: pause and record again' 'True False' "$paused $(Test-Path $pause)"

    # The look.
    Invoke-Click $settings 'Look' $type::TabItem
    foreach ($theme in 'Midnight', 'Plum', 'Light') {
        Invoke-Click $settings $theme $type::RadioButton
        Assert-Equal "theme $theme" $theme (Get-Saved).Theme
        Start-Sleep 2
        Save-Picture "5-$theme"
    }
    Invoke-Click $settings 'Violet' $type::RadioButton
    $slider = (Get-Named $settings 'Opacity' $type::Slider).Current.BoundingRectangle
    Invoke-Mouse ($slider.X + 5) ($slider.Y + $slider.Height / 2)
    Start-Sleep 1
    Assert-Equal 'accent for all, and opacity' 'Violet 40' "$((Get-Saved).Accent) $((Get-Saved).Opacity)"
    Save-Picture '6-light-violet'
    Invoke-Click $settings 'Back to the original look' $type::Button
    Assert-Equal 'back to the original look' 'Graphite Original 100 0' "$((Get-Saved).Theme) $((Get-Saved).Accent) $((Get-Saved).Opacity) $((Get-Saved).Accents.Count)"

    # General.
    Invoke-Click $settings 'General' $type::TabItem
    Invoke-Click $settings 'Lock place and size' $type::CheckBox
    Assert-Equal 'unlock' $false (Get-Saved).Locked
    Invoke-Click $settings 'Lock place and size' $type::CheckBox
    $shortcut = Join-Path ([Environment]::GetFolderPath('Startup')) 'Desktop Widgets.lnk'
    Invoke-Click $settings 'Start with Windows' $type::CheckBox
    $added = Wait-Until { Test-Path $shortcut } 5
    Save-Picture '7-settings-general' $area
    Invoke-Click $settings 'Start with Windows' $type::CheckBox
    Assert-Equal 'start with Windows: on and off' 'True True' "$added $(Wait-Until { !(Test-Path $shortcut) } 5)"

    # A second request uses the same window.
    Start-Process $launcher 'SettingsWindow.ps1 "Quick Files"'
    $quick = Wait-Until { $i = Get-Named $settings 'Quick Files settings' $type::ListItem; $i -and $i.GetCurrentPattern([Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected } 15
    $windows = $desktop.FindAll('Children', [Windows.Automation.PropertyCondition]::new([Windows.Automation.AutomationElement]::NameProperty, 'Widget settings')).Count
    Assert-Equal 'a second request uses the open window' 'True 1' "$quick $windows"
    $settings.GetCurrentPattern([Windows.Automation.WindowPattern]::Pattern).Close()
    Start-Sleep 1

    # Quick Files keeps its own right-click, and the X button is remembered.
    $b = [WidgetWindow]::Bounds([WidgetWindow]::Find('Quick Files'))
    Invoke-Mouse ($b[0] + $b[2] / 4) ($b[1] + $b[3] * 0.25) -Right
    $quickWindow = [Windows.Automation.AutomationElement]::FromHandle([WidgetWindow]::Find('Quick Files'))
    Assert-Equal 'a right-click on a link opens the editor, not the menu' 'True False' "$([bool](Get-Named $quickWindow 'Save' $type::Button)) $([bool](Get-Menu 'Quick Files settings'))"
    Save-Picture '8-quick-files-editor'
    Invoke-Click $quickWindow 'Cancel' $type::Button
    Invoke-Click $quickWindow 'Close widget' $type::Button
    Assert-Equal 'the X button turns the widget off' 'True Quick Files' "$(Wait-Until { ![WidgetControl]::IsOpen('Quick Files') } 10) $((Get-Saved).Off -join ',')"
    Save-Picture '9-end'
}
finally {
    Get-Process powershell, WidgetTray -ErrorAction SilentlyContinue | Where-Object { $_.Id -notin $processes } | Stop-Process -Force
    if (Test-Path -LiteralPath $folder) { Remove-Item -LiteralPath $folder -Recurse -ErrorAction SilentlyContinue }
}
if ($script:failed) { exit 1 }
