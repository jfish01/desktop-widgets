# Loads the shared widget code. All widgets use the same settings file: see WidgetSettings.cs.
Add-Type -Path @('WidgetSettings.cs', 'WidgetWindow.cs', 'WidgetControl.cs', 'WidgetTheme.cs', 'WidgetMenu.cs', 'WidgetHost.cs', 'SettingsHost.cs', 'WidgetAlerts.cs' | ForEach-Object { Join-Path $PSScriptRoot $_ }) `
    -ReferencedAssemblies PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Core

[WidgetControl]::AppFolder = $PSScriptRoot

# Call this before the window opens.
function Initialize-WidgetLayout {
    $title = $window.Title
    if (![WidgetControl]::Claim($title, { [WidgetControl]::IsOpen($title) })) {
        # It is already open, but it can be hidden.
        [WidgetWindow]::Tell([WidgetWindow]::Show)
        exit 0
    }
    $script:widgetHost = [WidgetHost]::new($window)
}
