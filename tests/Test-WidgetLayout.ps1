# Run: powershell -NoProfile -STA -ExecutionPolicy RemoteSigned -File tests\Test-WidgetLayout.ps1
# Shows a small test window for a few seconds and pretends that the screens change.
$ErrorActionPreference = 'Stop'
$app = Join-Path (Split-Path -Parent $PSScriptRoot) 'app'
Add-Type -AssemblyName PresentationFramework, System.Windows.Forms
Add-Type -Path (Join-Path $app 'WidgetWindow.cs')
. (Join-Path $app 'WidgetLayout.ps1')
$folder = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid())
$layoutPath = Join-Path $folder 'layout.json'
$script:failed = 0
$script:screens = 'docked'
function Get-WidgetSetup { $script:screens }

function Assert-Equal {
    param([string]$Name, $Expected, $Actual)
    if ("$Expected" -eq "$Actual") { "PASS  $Name" }
    else { $script:failed++; "FAIL  $Name : expected '$Expected', got '$Actual'" }
}

function New-TestWindow {
    $script:window = [Windows.Markup.XamlReader]::Parse(@'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Widget layout test" Width="300" SizeToContent="Height" WindowStyle="None" AllowsTransparency="True"
        Background="#303538" ResizeMode="NoResize" ShowInTaskbar="False" ShowActivated="False">
  <Grid><Grid.LayoutTransform><ScaleTransform x:Name="WidgetScale"/></Grid.LayoutTransform>
    <StackPanel><Grid x:Name="DragArea" Height="30"/><Thumb x:Name="ResizeGrip" Height="60"/></StackPanel></Grid>
</Window>
'@)
    $script:baseWidth = 300
    $script:scale = $window.FindName('WidgetScale')
    $script:resize = @{}
    $placement.Setups = @{}
    $placement.Setup = $placement.Seen = $placement.Placed = $null
    $script:savedLayout = Read-WidgetLayout
    Initialize-WidgetLayout
    $window.Show()
    Wait-Test 300
}

# Keeps the window working while the test waits.
function Wait-Test {
    param([int]$Milliseconds)
    $frame = [Windows.Threading.DispatcherFrame]::new()
    $wait = [Windows.Threading.DispatcherTimer]::new()
    $wait.Interval = [TimeSpan]::FromMilliseconds($Milliseconds)
    $wait.Add_Tick({ $wait.Stop(); $frame.Continue = $false }.GetNewClosure())
    $wait.Start()
    [Windows.Threading.Dispatcher]::PushFrame($frame)
}

function Get-Handle { [Windows.Interop.WindowInteropHelper]::new($window).Handle }
function Get-Place { $b = [WidgetWindow]::Bounds((Get-Handle)); "$($b[0]),$($b[1])" }
function Get-Saved { param([string]$Setup) $s = (Get-Content -LiteralPath $layoutPath -Raw | ConvertFrom-Json).Setups.$Setup; if ($s) { "$($s.X),$($s.Y)" } }

# The same steps as a drag by the user.
function Move-AsUser {
    param([int]$X, [int]$Y, [double]$Size = $scale.ScaleX)
    $placement.Busy = $true
    Set-WidgetScale $Size
    $window.UpdateLayout()
    [WidgetWindow]::Move((Get-Handle), $X, $Y)
    $placement.Busy = $false
    Save-WidgetDrag
}

try {
    Assert-Equal 'names the real screens' $true ([WidgetWindow]::Setup() -match '^(-?\d+,-?\d+,\d+,\d+ ?)+$')
    [void][IO.Directory]::CreateDirectory($folder)
    [IO.File]::WriteAllText($layoutPath, '{"X":200,"Y":150,"Scale":0.75}')
    New-TestWindow
    Assert-Equal 'opens at a position saved by the old version' '200,150' (Get-Place)
    Assert-Equal 'keeps it for these screens' '200,150' (Get-Saved 'docked')

    Move-AsUser 320 210 1.1
    Assert-Equal 'saves right after a drag' '320,210' (Get-Saved 'docked')

    $grip = $window.FindName('ResizeGrip')
    $grip.RaiseEvent([Windows.Controls.Primitives.DragStartedEventArgs]::new(0, 0))
    Set-WidgetScale 1.3
    Wait-Test 1300
    $grip.RaiseEvent([Windows.Controls.Primitives.DragCompletedEventArgs]::new(0, 0, $false))
    Assert-Equal 'saves the size after a resize' 1.3 (Get-Content -LiteralPath $layoutPath -Raw | ConvertFrom-Json).Setups.docked.Scale
    Move-AsUser 320 210 1.1

    [WidgetWindow]::Move((Get-Handle), 20, 20)
    Wait-Test 1500
    Assert-Equal 'undoes a move by Windows' '320,210' (Get-Place)

    # Windows moves the window first, and the screens change just after.
    [WidgetWindow]::Move((Get-Handle), 5, 5)
    $script:screens = 'one of two'
    Wait-Test 700
    $script:screens = 'laptop'
    Wait-Test 4500
    Assert-Equal 'new screens start from the last layout' '320,210' (Get-Place)
    Assert-Equal 'a short in-between set is ignored' '' (Get-Saved 'one of two')
    Move-AsUser 60 400 0.8
    Assert-Equal 'the docked layout is not overwritten' '320,210' (Get-Saved 'docked')

    [WidgetWindow]::Move((Get-Handle), 5, 5)
    $script:screens = 'docked'
    Wait-Test 4500
    Assert-Equal 'docked again: position is back' '320,210' (Get-Place)
    Assert-Equal 'docked again: size is back' 1.1 $scale.ScaleX

    $window.WindowState = 'Minimized'
    $script:screens = 'laptop'
    Wait-Test 1500
    $window.WindowState = 'Normal'
    Wait-Test 4500
    Assert-Equal 'undocked while minimized: position is back' '60,400' (Get-Place)
    Assert-Equal 'undocked while minimized: size is back' 0.8 $scale.ScaleX

    $window.Close()
    $script:screens = 'docked'
    New-TestWindow
    Assert-Equal 'opens with the layout for the connected screens' '320,210 1.1' "$(Get-Place) $($scale.ScaleX)"

    $placement.Setups['docked'] = @{ X = 9000; Y = 9000; Scale = 1.0 }
    $script:screens = 'new'
    Wait-Test 4500
    $b = [WidgetWindow]::Bounds((Get-Handle))
    $area = [WidgetWindow]::WorkArea($b[0], $b[1])
    Assert-Equal 'new screens: fully visible' $true ($b[0] -ge $area[0] -and $b[1] -ge $area[1] -and
        $b[0] + $b[2] -le $area[0] + $area[2] -and $b[1] + $b[3] -le $area[1] + $area[3])
}
finally {
    if ($window) { $window.Close() }
    if (Test-Path -LiteralPath $folder) { Remove-Item -LiteralPath $folder -Recurse }
}
if ($script:failed) { exit 1 }
