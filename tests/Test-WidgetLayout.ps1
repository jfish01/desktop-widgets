# Run: powershell -NoProfile -STA -ExecutionPolicy RemoteSigned -File tests\Test-WidgetLayout.ps1
# Shows two small test windows for a few seconds. It uses its own settings, so open widgets do not change.
$ErrorActionPreference = 'Stop'
$folder = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid())
$env:DESKTOP_WIDGETS_FOLDER = $folder
Add-Type -AssemblyName PresentationFramework
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'app\WidgetLayout.ps1')
$script:failed = 0

function Assert-Equal {
    param([string]$Name, $Expected, $Actual)
    if ("$Expected" -eq "$Actual") { "PASS  $Name" }
    else { $script:failed++; "FAIL  $Name : expected '$Expected', got '$Actual'" }
}

# Every place as text, to compare layouts.
function Format-Layout { param($Settings) "$($Settings.Width) " + (@($Settings.Places.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value -join ',')" }) -join ' ') }

# True when no widgets overlap and all are inside the area.
function Test-Layout {
    param($Settings, [int[]]$Area)
    $all = @($Settings.Places.Values)
    for ($i = 0; $i -lt $all.Count; $i++) {
        $a = $all[$i]
        if ($a[0] -lt $Area[0] -or $a[1] -lt $Area[1] -or $a[0] + $Settings.Width -gt $Area[0] + $Area[2] -or
            $a[1] + $Settings.Height -gt $Area[1] + $Area[3]) { return $false }
        for ($j = $i + 1; $j -lt $all.Count; $j++) {
            $b = $all[$j]
            if ([Math]::Abs($a[0] - $b[0]) -lt $Settings.Width -and [Math]::Abs($a[1] - $b[1]) -lt $Settings.Height) { return $false }
        }
    }
    $true
}

function New-TestWindow {
    param([string]$Title)
    $window = [Windows.Markup.XamlReader]::Parse(@"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="$Title" Width="450" Height="273" WindowStyle="None" AllowsTransparency="True" Background="#303538" ResizeMode="NoResize">
  <Grid><Grid.LayoutTransform><ScaleTransform x:Name="WidgetScale"/></Grid.LayoutTransform>
    <StackPanel><Grid x:Name="DragArea" Height="30"/><CheckBox x:Name="LockWidget"/><Thumb x:Name="ResizeGrip" Height="60"/></StackPanel></Grid>
</Window>
"@)
    $widget = [WidgetHost]::new($window)
    $window.Show()
    @{ Window = $window; Host = $widget; Handle = [Windows.Interop.WindowInteropHelper]::new($window).Handle }
}

# Keeps the windows working while the test waits.
function Wait-Test {
    param([int]$Milliseconds)
    $frame = [Windows.Threading.DispatcherFrame]::new()
    $wait = [Windows.Threading.DispatcherTimer]::new()
    $wait.Interval = [TimeSpan]::FromMilliseconds($Milliseconds)
    $wait.Add_Tick({ $wait.Stop(); $frame.Continue = $false }.GetNewClosure())
    $wait.Start()
    [Windows.Threading.Dispatcher]::PushFrame($frame)
}

function Get-Bounds { param($Widget) [WidgetWindow]::Bounds($Widget.Handle) -join ',' }
function Set-Lock { param([bool]$Locked) [WidgetSettings]::Update({ param($s) $s.Locked = $Locked }.GetNewClosure()); [WidgetWindow]::Tell(0) }

$docked = 0, 0, 1920, 1020
$first = $second = $null
try {
    $settings = [WidgetSettings]::Load()
    Assert-Equal 'no settings yet: all six widgets, locked' '6 True' "$($settings.Places.Count) $($settings.Locked)"
    Assert-Equal 'every widget is 422 x 256' '422 256' "$($settings.Width) $($settings.Height)"
    Assert-Equal 'the first layout fits without overlap' $true (Test-Layout $settings $docked)
    $original = Format-Layout $settings
    $settings.Fit($docked)
    Assert-Equal 'a main screen that fits changes nothing' $original (Format-Layout $settings)

    foreach ($area in @(0, 0, 1536, 816), @(0, 0, 1280, 680), @(0, 40, 1080, 1840)) {
        $small = [WidgetSettings]::Load()
        $small.Fit($area)
        Assert-Equal "main screen $($area[2]) x $($area[3]): all visible, no overlap" $true (Test-Layout $small $area)
    }
    foreach ($width in 338, 500, 5000) {
        $sized = [WidgetSettings]::Load()
        $sized.Resize($width, $docked)
        Assert-Equal "resize to $width ($($sized.Width)): all visible, no overlap" $true (Test-Layout $sized $docked)
    }
    $dragged = [WidgetSettings]::Load()
    $dragged.Place('AI Usage', 3000, -50, $docked)
    Assert-Equal 'a drag to another screen stops at the edge' '1498,0' ($dragged.Places['AI Usage'] -join ',')

    [void][IO.Directory]::CreateDirectory($folder)
    [IO.File]::WriteAllText([WidgetSettings]::FilePath, "Width=abc`r`nLocked=`r`nQuick Files=1`r`nrubbish`r`nAI Usage=700,20")
    $damaged = [WidgetSettings]::Load()
    Assert-Equal 'damaged lines give default values' '422 True 1428,544 700,20' "$($damaged.Width) $($damaged.Locked) $($damaged.Places['Quick Files'] -join ',') $($damaged.Places['AI Usage'] -join ',')"
    Remove-Item -LiteralPath ([WidgetSettings]::FilePath)

    # The windows. Expected places come from the settings, so the test works on any screen.
    $fit = [WidgetSettings]::Load(); $fit.Fit([WidgetWindow]::MainArea())
    $firstPlace = "$($fit.Places['AI Usage'] -join ','),$($fit.Width),$($fit.Height)"
    $first = New-TestWindow 'AI Usage'
    $second = New-TestWindow 'Quick Files'
    Wait-Test 500
    Assert-Equal 'opens at its place and size' $firstPlace (Get-Bounds $first)
    Assert-Equal 'both widgets are found' 2 ([WidgetWindow]::All().Count)
    Assert-Equal 'not on top' $false $first.Window.Topmost
    Assert-Equal 'locked: the box is ticked and the grip is hidden' 'True Collapsed' "$($first.Window.FindName('LockWidget').IsChecked) $($first.Window.FindName('ResizeGrip').Visibility)"

    $first.Window.Left = 5; $first.Window.Top = 5
    Assert-Equal 'a move by Windows is refused at once' $firstPlace (Get-Bounds $first)
    [WidgetWindow]::Move($first.Handle, 5, 5)
    $first.Window.Width = 200
    Wait-Test 1500
    Assert-Equal 'a wrong place and size are repaired' $firstPlace (Get-Bounds $first)
    $first.Window.WindowState = 'Minimized'
    Wait-Test 1500
    Assert-Equal 'a minimized widget comes back' $firstPlace (Get-Bounds $first)

    Set-Lock $false
    Wait-Test 300
    Assert-Equal 'unlock one: all are unlocked' 'False Visible False Visible' (($first, $second | ForEach-Object { "$($_.Window.FindName('LockWidget').IsChecked) $($_.Window.FindName('ResizeGrip').Visibility)" }) -join ' ')

    [WidgetHost]::ResizeAll(380)
    Wait-Test 500
    Assert-Equal 'resize one: all get the same size' '380,231 380,231' (($first, $second | ForEach-Object { ([WidgetWindow]::Bounds($_.Handle))[2..3] -join ',' }) -join ' ')

    $beforeOther = Get-Bounds $second
    $method = [WidgetHost].GetField('placing', 'Instance,NonPublic')
    $method.SetValue($first.Host, $true); [WidgetWindow]::Move($first.Handle, 100, 120); $method.SetValue($first.Host, $false)
    $first.Host.SaveHere()
    Wait-Test 1500
    Assert-Equal 'a drag is kept' '100,120,380,231' (Get-Bounds $first)
    Assert-Equal 'a drag does not move the other widget' $beforeOther (Get-Bounds $second)

    # Only one other widget, so there is one place to line up with.
    $others = 'Usage Monitor', 'Command Feed', 'Power settings', 'Projects'
    [WidgetSettings]::Update({ param($s) foreach ($name in $others) { $s.SetOn($name, $false) } })
    $wide = [WidgetSettings]::Load()
    $near = $wide.Places['Quick Files']
    $method.SetValue($first.Host, $true); [WidgetWindow]::Move($first.Handle, $near[0] + 9, $near[1] - $wide.Height - 7); $method.SetValue($first.Host, $false)
    $first.Host.SaveHere()
    Wait-Test 300
    Assert-Equal 'a drag near another widget lines up' "$($near[0]),$($near[1] - $wide.Height - 11)" (([WidgetWindow]::Bounds($first.Handle))[0..1] -join ',')
    $method.SetValue($first.Host, $true); [WidgetWindow]::Move($first.Handle, 100, 120); $method.SetValue($first.Host, $false)
    $first.Host.SaveHere()

    [WidgetSettings]::Update({ param($s) foreach ($name in $others) { $s.SetOn($name, $true) } })
    $start = Format-Layout ([WidgetSettings]::Load())
    $sizer = [WidgetHost+Sizer]::new()
    foreach ($width in 400, 350, 410, 380) { $sizer.Set($width) }
    Assert-Equal 'the size slider: back to the first size gives the first places' $start (Format-Layout ([WidgetSettings]::Load()))
    $sizer.Set(360); Wait-Test 500
    Assert-Equal 'the size slider changes all widgets' '360 360' (($first, $second | ForEach-Object { ([WidgetWindow]::Bounds($_.Handle))[2] }) -join ' ')
    $sizer.Set(380); Wait-Test 300
    Assert-Equal 'the largest size fits the main screen' $true $(
        $largest = [WidgetSettings]::Load(); $largest.Resize([WidgetHost+Sizer]::Largest(), [WidgetWindow]::MainArea()); Test-Layout $largest ([WidgetWindow]::MainArea()))

    [WidgetWindow]::Tell(1); Wait-Test 1500
    Assert-Equal 'hide: both stay hidden' 'False False' "$([WidgetWindow]::IsShown($first.Handle)) $([WidgetWindow]::IsShown($second.Handle))"
    [WidgetWindow]::Tell(2); Wait-Test 500
    Assert-Equal 'show: both are back at their places' "True True 100,120,380,231 $beforeOther" "$([WidgetWindow]::IsShown($first.Handle)) $([WidgetWindow]::IsShown($second.Handle)) $(Get-Bounds $first) $(Get-Bounds $second)"

    Set-Lock $true
    $first.Window.Close()
    $first = New-TestWindow 'AI Usage'
    Wait-Test 500
    Assert-Equal 'opened again: same place, still locked' '100,120,380,231 True' "$(Get-Bounds $first) $($first.Window.FindName('LockWidget').IsChecked)"
}
finally {
    foreach ($widget in $first, $second) { if ($widget) { $widget.Window.Close() } }
    if (Test-Path -LiteralPath $folder) { Remove-Item -LiteralPath $folder -Recurse }
}
if ($script:failed) { exit 1 }
