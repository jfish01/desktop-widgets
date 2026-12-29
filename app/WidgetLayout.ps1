function Read-WidgetLayout {
    try {
        if (!(Test-Path -LiteralPath $layoutPath -PathType Leaf)) { return }
        $saved = Get-Content -LiteralPath $layoutPath -Raw | ConvertFrom-Json
        if ($null -eq $saved.X -or $null -eq $saved.Y -or $null -eq $saved.Scale) { return }
        $savedScale = [double]$saved.Scale
        if ([double]::IsNaN($savedScale) -or $savedScale -lt 0.25 -or $savedScale -gt 1.8) { return }
        @{ X = [int]$saved.X; Y = [int]$saved.Y; Scale = $savedScale }
    }
    catch {
        # An unreadable layout should not prevent the widget from opening.
        Write-Warning "Could not read the widget layout: $($_.Exception.Message)"
    }
}

function Save-WidgetLayout {
    $temporaryPath = $null
    try {
        $origin = $window.PointToScreen([Windows.Point]::new(0, 0))
        $layout = @{ X = [int]$origin.X; Y = [int]$origin.Y; Scale = $scale.ScaleX }
        $directory = Split-Path -Parent $layoutPath
        [void][IO.Directory]::CreateDirectory($directory)
        $temporaryPath = Join-Path $directory ([guid]::NewGuid().ToString() + '.tmp')
        [IO.File]::WriteAllText($temporaryPath, ($layout | ConvertTo-Json -Compress))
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

function Restore-WidgetPosition {
    $target = [Drawing.Point]::new($savedLayout.X, $savedLayout.Y)
    $area = [System.Windows.Forms.Screen]::FromPoint($target).WorkingArea
    $dpi = [Windows.Media.VisualTreeHelper]::GetDpi($window)
    $width = [Math]::Ceiling($window.ActualWidth * $dpi.DpiScaleX)
    $height = [Math]::Ceiling($window.ActualHeight * $dpi.DpiScaleY)
    $factor = [Math]::Min($area.Width / $width, $area.Height / $height)
    if ($factor -lt 1) {
        Set-WidgetScale ($scale.ScaleX * $factor)
        $window.UpdateLayout()
        $width = [Math]::Ceiling($window.ActualWidth * $dpi.DpiScaleX)
        $height = [Math]::Ceiling($window.ActualHeight * $dpi.DpiScaleY)
    }
    $x = [Math]::Max($area.Left, [Math]::Min($target.X, $area.Right - $width))
    $y = [Math]::Max($area.Top, [Math]::Min($target.Y, $area.Bottom - $height))
    $handle = [Windows.Interop.WindowInteropHelper]::new($window).Handle
    [WidgetWindow]::Move($handle, [int]$x, [int]$y)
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
        if ($_.ButtonState -eq 'Pressed') { $window.DragMove() }
    })
    $grip = $window.FindName('ResizeGrip')
    $grip.Add_DragStarted({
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
    $window.Add_Closing({ Save-WidgetLayout })

    $workArea = [Windows.SystemParameters]::WorkArea
    $window.Left = [Math]::Max($workArea.Left, $workArea.Right - $window.Width - 120)
    $window.Top = $workArea.Top + [Math]::Min($TopOffset, [Math]::Max(0, $workArea.Height - 300))
    if ($savedLayout) {
        Set-WidgetScale $savedLayout.Scale
        $window.Add_ContentRendered({
            try { Restore-WidgetPosition } catch { Write-Warning "Could not restore the widget position: $($_.Exception.Message)" }
        })
    }
}
