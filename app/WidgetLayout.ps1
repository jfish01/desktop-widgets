# Each set of connected screens has its own saved position and size, so docking and undocking do not mix them up.
# Only a drag by the user replaces a saved position. Moves that Windows makes are undone.
$placement = @{ Setups = @{}; Setup = $null; Seen = $null; SeenAt = [DateTime]::MinValue; Placed = $null; Busy = $false }

# A separate function so that a test can pretend that the screens changed.
function Get-WidgetSetup { [WidgetWindow]::Setup() }

function ConvertTo-WidgetLayout {
    param($Saved)

    if ($null -eq $Saved.X -or $null -eq $Saved.Y -or $null -eq $Saved.Scale) { return }
    $savedScale = [double]$Saved.Scale
    if ([double]::IsNaN($savedScale) -or $savedScale -lt 0.25 -or $savedScale -gt 1.8) { return }
    @{ X = [int]$Saved.X; Y = [int]$Saved.Y; Scale = $savedScale }
}

# Returns the layout for the connected screens, or else the last one used.
function Read-WidgetLayout {
    try {
        if (!(Test-Path -LiteralPath $layoutPath -PathType Leaf)) { return }
        $saved = Get-Content -LiteralPath $layoutPath -Raw | ConvertFrom-Json
        if ($saved.Setups) {
            foreach ($entry in $saved.Setups.PSObject.Properties) {
                $layout = ConvertTo-WidgetLayout $entry.Value
                if ($layout) { $placement.Setups[$entry.Name] = $layout }
            }
        }
        $setup = Get-WidgetSetup
        if ($placement.Setups.ContainsKey($setup)) { return $placement.Setups[$setup] }
        ConvertTo-WidgetLayout $saved
    }
    catch {
        # An unreadable layout should not prevent the widget from opening.
        Write-Warning "Could not read the widget layout: $($_.Exception.Message)"
    }
}

# Saves the current place and size for the connected screens.
function Save-WidgetLayout {
    $temporaryPath = $null
    try {
        $bounds = [WidgetWindow]::Bounds([Windows.Interop.WindowInteropHelper]::new($window).Handle)
        if (!$bounds) { return }
        $setup = Get-WidgetSetup
        $layout = @{ X = $bounds[0]; Y = $bounds[1]; Scale = $scale.ScaleX }
        $placement.Setups[$setup] = $layout
        $placement.Setup = $placement.Seen = $setup
        $placement.Placed = $bounds

        $data = @{ X = $layout.X; Y = $layout.Y; Scale = $layout.Scale; Setups = $placement.Setups }
        $directory = Split-Path -Parent $layoutPath
        [void][IO.Directory]::CreateDirectory($directory)
        $temporaryPath = Join-Path $directory ([guid]::NewGuid().ToString() + '.tmp')
        [IO.File]::WriteAllText($temporaryPath, ($data | ConvertTo-Json -Compress -Depth 4))
        if ([IO.File]::Exists($layoutPath)) {
            [IO.File]::Replace($temporaryPath, $layoutPath, [NullString]::Value)
        }
        else {
            [IO.File]::Move($temporaryPath, $layoutPath)
        }
    }
    catch {
        Write-Warning "Could not save the widget layout: $($_.Exception.Message)"
    }
    finally {
        if ($temporaryPath -and [IO.File]::Exists($temporaryPath)) {
            Remove-Item -LiteralPath $temporaryPath -ErrorAction SilentlyContinue
        }
    }
}

function Set-WidgetScale {
    param([double]$Value)

    $scale.ScaleX = $Value
    $scale.ScaleY = $Value
    $window.Width = $baseWidth * $Value
}

# -Fit keeps the whole widget on one screen. A place that the user chose on these screens is used as it is.
function Set-WidgetPlace {
    param($Layout, [switch]$Fit)

    $handle = [Windows.Interop.WindowInteropHelper]::new($window).Handle
    if ($scale.ScaleX -ne $Layout.Scale) {
        Set-WidgetScale $Layout.Scale
        $window.UpdateLayout()
    }
    # Move first: the size in pixels can change on a screen with another scaling.
    [WidgetWindow]::Move($handle, $Layout.X, $Layout.Y)
    if ($Fit) {
        $area = [WidgetWindow]::WorkArea($Layout.X, $Layout.Y)
        $bounds = [WidgetWindow]::Bounds($handle)
        $factor = [Math]::Min($area[2] / $bounds[2], $area[3] / $bounds[3])
        if ($factor -lt 1) {
            Set-WidgetScale ($scale.ScaleX * $factor)
            $window.UpdateLayout()
            $bounds = [WidgetWindow]::Bounds($handle)
        }
        $x = [Math]::Max($area[0], [Math]::Min($Layout.X, $area[0] + $area[2] - $bounds[2]))
        $y = [Math]::Max($area[1], [Math]::Min($Layout.Y, $area[1] + $area[3] - $bounds[3]))
        [WidgetWindow]::Move($handle, $x, $y)
    }
    $placement.Placed = [WidgetWindow]::Bounds($handle)
}

function Restore-WidgetPosition {
    param([string]$Setup)

    if ($placement.Setups.ContainsKey($Setup)) {
        Set-WidgetPlace $placement.Setups[$Setup]
        $placement.Setup = $Setup
        return
    }
    # New set of screens: start from the last layout and remember the result.
    $last = if ($placement.Setup) { $placement.Setups[$placement.Setup] } else { $savedLayout }
    if ($last) { Set-WidgetPlace $last -Fit }
    Save-WidgetLayout
}

# Runs every second. A timer also notices changes during sleep, which Windows does not always announce.
function Watch-WidgetPosition {
    if ($placement.Busy) { return }
    $bounds = [WidgetWindow]::Bounds([Windows.Interop.WindowInteropHelper]::new($window).Handle)
    if (!$bounds) { return }
    $setup = Get-WidgetSetup
    if ($setup -ne $placement.Seen) {
        $placement.Seen = $setup
        $placement.SeenAt = [DateTime]::UtcNow
        return
    }
    if ($setup -ne $placement.Setup) {
        # Screens connect one after another, so wait until the set stays the same.
        if (([DateTime]::UtcNow - $placement.SeenAt).TotalSeconds -ge 2) { Restore-WidgetPosition $setup }
    }
    elseif ($placement.Placed -and ($bounds[0] -ne $placement.Placed[0] -or $bounds[1] -ne $placement.Placed[1])) {
        Restore-WidgetPosition $setup
    }
}

function Save-WidgetDrag {
    $bounds = [WidgetWindow]::Bounds([Windows.Interop.WindowInteropHelper]::new($window).Handle)
    if ($bounds -and "$bounds" -ne "$($placement.Placed)") { Save-WidgetLayout }
}
function Resize-Widget {
    param([Windows.Point]$Pointer)

    $horizontal = ($Pointer.X - $resize.StartX) / $resize.DpiX
    $vertical = ($Pointer.Y - $resize.StartY) / $resize.DpiY
    # Project the mouse movement onto the window's diagonal to keep its proportions.
    $change = ($horizontal + $resize.Aspect * $vertical) / (1 + $resize.Aspect * $resize.Aspect)
    $width = [Math]::Max($resize.MinWidth, [Math]::Min($resize.MaxWidth, $resize.Width + $change))
    $height = $width * $resize.Aspect

    $window.Left = [Math]::Max($resize.LeftEdge, [Math]::Min($resize.Left, $resize.RightEdge - $width))
    $window.Top = [Math]::Max($resize.TopEdge, [Math]::Min($resize.Top, $resize.BottomEdge - $height))
    Set-WidgetScale ($width / $baseWidth)
}

function Initialize-WidgetLayout {
    param([double]$TopOffset = 28)

    $window.FindName('DragArea').Add_MouseLeftButtonDown({
        if ($_.ButtonState -ne 'Pressed') { return }
        $placement.Busy = $true
        try { $window.DragMove() } finally { $placement.Busy = $false }
        Save-WidgetDrag
    })
    $grip = $window.FindName('ResizeGrip')
    $grip.Add_DragStarted({
        $placement.Busy = $true
        $mouse = [System.Windows.Forms.Cursor]::Position
        $area = [System.Windows.Forms.Screen]::FromPoint($mouse).WorkingArea
        $dpi = [Windows.Media.VisualTreeHelper]::GetDpi($window)
        $topLeft = $window.PointFromScreen([Windows.Point]::new($area.Left, $area.Top))
        $bottomRight = $window.PointFromScreen([Windows.Point]::new($area.Right, $area.Bottom))

        $resize.StartX = $mouse.X
        $resize.StartY = $mouse.Y
        $resize.DpiX = $dpi.DpiScaleX
        $resize.DpiY = $dpi.DpiScaleY
        $resize.Width = $window.ActualWidth
        $resize.Aspect = $window.ActualHeight / $window.ActualWidth
        $resize.Left = $window.Left
        $resize.Top = $window.Top
        $resize.LeftEdge = $window.Left + $topLeft.X
        $resize.TopEdge = $window.Top + $topLeft.Y
        $resize.RightEdge = $window.Left + $bottomRight.X
        $resize.BottomEdge = $window.Top + $bottomRight.Y
        $resize.MaxWidth = [Math]::Min($baseWidth * 1.8,
            [Math]::Min($bottomRight.X - $topLeft.X, ($bottomRight.Y - $topLeft.Y) / $resize.Aspect))
        $resize.MinWidth = [Math]::Min($baseWidth * 0.75, $resize.MaxWidth)
    })
    $grip.Add_DragDelta({
        $mouse = [System.Windows.Forms.Cursor]::Position
        Resize-Widget ([Windows.Point]::new($mouse.X, $mouse.Y))
    })
    $grip.Add_DragCompleted({
        $placement.Busy = $false
        Save-WidgetDrag
    })

    $workArea = [Windows.SystemParameters]::WorkArea
    $window.Left = [Math]::Max($workArea.Left, $workArea.Right - $window.Width - 120)
    $window.Top = $workArea.Top + [Math]::Min($TopOffset, [Math]::Max(0, $workArea.Height - 300))
    if ($savedLayout) { Set-WidgetScale $savedLayout.Scale }

    $placement.Timer = [Windows.Threading.DispatcherTimer]::new()
    $placement.Timer.Interval = [TimeSpan]::FromSeconds(1)
    $placement.Timer.Add_Tick({
        try { Watch-WidgetPosition } catch { Write-Warning "Could not check the widget position: $($_.Exception.Message)" }
    })
    $window.Add_ContentRendered({
        try {
            $placement.Seen = Get-WidgetSetup
            Restore-WidgetPosition $placement.Seen
        }
        catch { Write-Warning "Could not restore the widget position: $($_.Exception.Message)" }
        $placement.Timer.Start()
    })
    $window.Add_Closed({ $placement.Timer.Stop() })
}
