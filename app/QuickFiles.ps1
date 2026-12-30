#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, System.Windows.Forms
. (Join-Path $PSScriptRoot 'WidgetLayout.ps1')
. (Join-Path $PSScriptRoot 'QuickLinks.ps1')

function Set-Status {
    param([string]$Text, [string]$Detail)
    $statusLabel.Text = $Text
    $statusLabel.ToolTip = if ($Detail) { $Detail } else { $null }
}

function Show-Links {
    $editRows.ItemsSource = $null
    $tiles.ItemsSource = $script:links
    $editView.Visibility = $editActions.Visibility = 'Collapsed'
    $tiles.Visibility = $editButton.Visibility = 'Visible'
}

function Show-Editor {
    param([int]$Number = 1)

    Set-Status ''
    # Edit copies, so Cancel leaves the saved links alone.
    $script:drafts = @($script:links | ForEach-Object { New-QuickLink $_.Number $_.Name $_.Path })
    $editRows.ItemsSource = $script:drafts
    $tiles.Visibility = $editButton.Visibility = 'Collapsed'
    $editView.Visibility = $editActions.Visibility = 'Visible'
    $window.UpdateLayout()
    $row = $editRows.ItemContainerGenerator.ContainerFromIndex($Number - 1)
    $box = $row.ContentTemplate.FindName('NameBox', $row)
    [void]$box.Focus()
    $box.SelectAll()
}

function Save-Editor {
    try {
        $updated = @($script:drafts | ForEach-Object { New-QuickLink $_.Number $_.Name $_.Path })
        if ($script:linksUnreadable) {
            Copy-Item -LiteralPath $linksPath -Destination ($linksPath + '.bak') -Force
        }
        Save-QuickLinks $linksPath $updated
        $script:linksUnreadable = $false
        $script:links = $updated
        Show-Links
        Set-Status 'Saved'
    }
    catch { Set-Status 'Could not save' $_.Exception.GetBaseException().Message }
}

function Select-LinkPath {
    param($Link, [bool]$Folder)

    # The owner keeps the dialog in front of an always-on-top widget.
    $owner = [System.Windows.Forms.NativeWindow]::new()
    $owner.AssignHandle([Windows.Interop.WindowInteropHelper]::new($window).Handle)
    $dialog = if ($Folder) { [System.Windows.Forms.FolderBrowserDialog]::new() } else { [System.Windows.Forms.OpenFileDialog]::new() }
    try {
        $current = [Environment]::ExpandEnvironmentVariables((Format-LinkPath $Link.Path))
        if ($Folder) {
            $dialog.Description = "Choose the folder for link $($Link.Number)"
            $dialog.SelectedPath = $current
        }
        else {
            $dialog.Title = "Choose the file for link $($Link.Number)"
            # Keep a chosen shortcut as the shortcut itself.
            $dialog.DereferenceLinks = $false
            if ($current -and !(Test-WebLink $current) -and [IO.Path]::IsPathRooted($current)) {
                $parent = [IO.Path]::GetDirectoryName($current)
                if ($parent) { $dialog.InitialDirectory = $parent }
            }
        }
        if ($dialog.ShowDialog($owner) -eq 'OK') {
            $Link.Path = if ($Folder) { $dialog.SelectedPath } else { $dialog.FileName }
        }
    }
    finally {
        $dialog.Dispose()
        $owner.ReleaseHandle()
    }
}

try {
    Add-Type -Path @((Join-Path $PSScriptRoot 'QuickLink.cs'), (Join-Path $PSScriptRoot 'WidgetWindow.cs'))
    $xaml = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'QuickFiles.xaml') -Raw -Encoding UTF8
    $window = [Windows.Markup.XamlReader]::Parse($xaml)
    $baseWidth = $window.Width
    $scale = $window.FindName('WidgetScale')
    $dataFolder = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'DesktopQuickFiles'
    $layoutPath = Join-Path $dataFolder 'layout.json'
    $linksPath = Join-Path $dataFolder 'links.json'
    $savedLayout = Read-WidgetLayout
    $resize = @{}

    $tiles = $window.FindName('Tiles')
    $editView = $window.FindName('EditView')
    $editRows = $window.FindName('EditRows')
    $editButton = $window.FindName('EditButton')
    $editActions = $window.FindName('EditActions')
    $statusLabel = $window.FindName('Status')
    $clickEvent = [Windows.Controls.Primitives.ButtonBase]::ClickEvent

    $tiles.AddHandler($clickEvent, [Windows.RoutedEventHandler]{
        param($source, $e)
        $link = $e.OriginalSource.DataContext
        if (!$link.Path) { Show-Editor $link.Number; return }
        Set-Status ''
        try { Open-QuickLink $link.Path }
        catch { Set-Status 'Could not open' $_.Exception.GetBaseException().Message }
    })
    $tiles.Add_PreviewMouseRightButtonUp({
        $link = $_.OriginalSource.DataContext
        if ($link -is [QuickLink]) { $_.Handled = $true; Show-Editor $link.Number }
    })
    $editRows.AddHandler($clickEvent, [Windows.RoutedEventHandler]{
        param($source, $e)
        $button = $e.OriginalSource
        try { Select-LinkPath $button.DataContext ($button.Tag -eq 'Folder') }
        catch { Set-Status 'Could not browse' $_.Exception.GetBaseException().Message }
    })
    $editButton.Add_Click({ Show-Editor })
    $window.FindName('SaveButton').Add_Click({ Save-Editor })
    $window.FindName('CancelButton').Add_Click({ Set-Status ''; Show-Links })
    $window.Add_PreviewKeyDown({
        if ($editView.Visibility -ne 'Visible') { return }
        if ($_.Key -eq 'Escape') { $_.Handled = $true; Set-Status ''; Show-Links }
        elseif ($_.Key -eq 'Return' -and $_.OriginalSource -is [Windows.Controls.TextBox]) { $_.Handled = $true; Save-Editor }
    })
    $window.FindName('CloseButton').Add_Click({ $window.Close() })
    $window.FindName('PinWidget').Add_Checked({ $window.Topmost = $true })
    $window.FindName('PinWidget').Add_Unchecked({ $window.Topmost = $false })
    Initialize-WidgetLayout -TopOffset 580

    $script:linksUnreadable = $false
    try { $script:links = @(Read-QuickLinks $linksPath) }
    catch {
        $script:linksUnreadable = $true
        $script:links = @(1..$linkCount | ForEach-Object { New-QuickLink $_ '' '' })
        Set-Status 'Links could not be read' $_.Exception.GetBaseException().Message
    }
    Show-Links
    [void]$window.ShowDialog()
}
catch {
    $message = $_.Exception.GetBaseException().Message
    [void][Windows.MessageBox]::Show($message, 'Quick Files could not start', 'OK', 'Error')
    exit 1
}
