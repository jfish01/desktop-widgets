# Loads the shared widget code. All widgets use the same settings file: see WidgetSettings.cs.
Add-Type -Path @('WidgetSettings.cs', 'WidgetWindow.cs', 'WidgetHost.cs' | ForEach-Object { Join-Path $PSScriptRoot $_ }) `
    -ReferencedAssemblies PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Core

# Call this before the window opens.
function Initialize-WidgetLayout {
    if ([WidgetWindow]::Find($window.Title) -ne [IntPtr]::Zero) {
        # It is already open, but it can be hidden.
        [WidgetWindow]::Tell([WidgetWindow]::Show)
        exit 0
    }
    $script:widgetHost = [WidgetHost]::new($window)
}
