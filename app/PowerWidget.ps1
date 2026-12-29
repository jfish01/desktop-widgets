#Requires -Version 5.1
$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName PresentationFramework, System.Windows.Forms

function Set-Feedback {
    param([string]$Message, [switch]$ErrorMessage)

    $feedback = $window.FindName('Feedback')
    $feedback.Text = $Message
    $feedback.Foreground = if ($ErrorMessage) { '#FFD3A0' } else { '#ABC8EB' }
    $feedback.Visibility = if ($Message) { 'Visible' } else { 'Collapsed' }
}

function Get-TimeChoices {
    param([uint32]$Current)

    foreach ($seconds in (@(60, 120, 180, 300, 600, 900, 1200, 1800, 2700, 3600, 7200, 10800, 14400, $Current) |
            Where-Object { $_ -gt 0 } | Sort-Object -Unique)) {
        $label = if ($seconds % 3600 -eq 0) { '{0} hr' -f ($seconds / 3600) }
        elseif ($seconds % 60 -eq 0) { '{0} min' -f ($seconds / 60) }
        else { '{0} sec' -f $seconds }
        [pscustomobject]@{ Label = $label; Value = [uint32]$seconds }
    }
    [pscustomobject]@{ Label = 'Never'; Value = [uint32]0 }
}

function Get-LidChoices {
    param([uint32]$Current)

    $labels = @('Do nothing', 'Sleep', 'Hibernate', 'Shut down')
    for ($index = 0; $index -lt $labels.Count; $index++) {
        if ($index -ne 2 -or $Current -eq 2 -or $state.HibernateAvailable) {
            [pscustomobject]@{ Label = $labels[$index]; Value = [uint32]$index }
        }
    }
    if ($Current -ge $labels.Count) {
        [pscustomobject]@{ Label = "Current ($Current)"; Value = $Current }
    }
}

function Get-PendingChanges {
    foreach ($field in $fields) {
        $value = $field.Box.SelectedItem.Value
        if ($field.Box.IsEnabled -and $null -ne $value -and $value -ne $field.Baseline) {
            [PowerPlanChange]::new($field.Subgroup, $field.Setting, $field.PluggedIn,
                $field.Baseline, $value)
        }
    }
}

function Read-Settings {
    param([guid]$Scheme = [WidgetPowerPlan]::Active())

    $state.Loading = $true
    $state.Scheme = [guid]::Empty
    $applyButton.IsEnabled = $false
    $failedFields = 0
    try {
        $planName = [WidgetPowerPlan]::Name($Scheme)
        $window.FindName('PlanName').Text = "Active plan: $planName"
        $window.FindName('PlanName').ToolTip = $planName
        $state.HibernateAvailable = [WidgetPowerPlan]::HibernateAvailable()
        foreach ($field in $fields) {
            $field.Box.IsEnabled = $false
            try {
                $value = [WidgetPowerPlan]::Read($Scheme, $field.Subgroup, $field.Setting, $field.PluggedIn)
            }
            catch {
                $failedFields++
                $reason = $_.Exception.GetBaseException().Message
                $field.Box.ItemsSource = @([pscustomobject]@{ Label = 'Unavailable'; Value = $null })
                $field.Box.SelectedIndex = 0
                $field.Box.ToolTip = $reason
                continue
            }
            $field.Baseline = $value
            $field.Box.ItemsSource = if ($field.Kind -eq 'Lid') { @(Get-LidChoices $value) } else { @(Get-TimeChoices $value) }
            $field.Box.SelectedValue = $value
            $field.Box.ToolTip = $null
            $field.Box.IsEnabled = $true
        }
        $state.Scheme = $Scheme
        if ($failedFields -eq $fields.Count) {
            Set-Feedback 'Windows did not provide settings for this plan.' -ErrorMessage
        }
        else {
            Set-Feedback ''
        }
    }
    finally {
        $state.Loading = $false
    }
}

function Show-PowerSource {
    $power = [System.Windows.Forms.SystemInformation]::PowerStatus
    $source = $power.PowerLineStatus
    $onAC = $source -eq 'Online'
    $onBattery = $source -eq 'Offline'
    $accent = if ($onAC) { '#B8E896' } elseif ($onBattery) { '#F4D48B' } else { '#B9C3C6' }
    $label = if ($onAC) { 'Plugged in' } elseif ($onBattery) { 'On battery' } else { 'Power source unknown' }
    if (!($power.BatteryChargeStatus -band [System.Windows.Forms.BatteryChargeStatus]::NoSystemBattery) -and
            $power.BatteryLifePercent -ge 0 -and $power.BatteryLifePercent -le 1) {
        $label += '  {0}  {1:P0}' -f [char]0x00B7, $power.BatteryLifePercent
    }
    $window.FindName('PowerSource').Text = $label
    $window.FindName('PowerDot').Fill = $accent
    $window.FindName('PluggedHeader').Foreground = if ($onAC) { $accent } else { '#B9C3C6' }
    $window.FindName('BatteryHeader').Foreground = if ($onBattery) { $accent } else { '#B9C3C6' }
}

. (Join-Path $PSScriptRoot 'WidgetLayout.ps1')

try {
    Add-Type -Path @((Join-Path $PSScriptRoot 'PowerPlan.cs'), (Join-Path $PSScriptRoot 'WidgetWindow.cs'))
    $xaml = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'PowerWidget.xaml') -Raw -Encoding UTF8
    $window = [Windows.Markup.XamlReader]::Parse($xaml)
    $applyButton = $window.FindName('ApplyButton')
    $baseWidth = $window.Width
    $scale = $window.FindName('WidgetScale')
    $layoutPath = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'DesktopPowerWidget\layout.json'
    $savedLayout = Read-WidgetLayout
    $resize = @{}
    $state = @{ Scheme = [guid]::Empty; Loading = $false; HibernateAvailable = $false }

    $settings = @(
        @{ Kind = 'Screen'; Subgroup = '7516b95f-f776-4464-8c53-06167f40cc99'; Setting = '3c0bc021-c8a8-4e07-a973-6b14cbcb2b7e' }
        @{ Kind = 'Sleep'; Subgroup = '238c9fa8-0aad-41ed-83f4-97be242c8f20'; Setting = '29f6c1db-86da-48c5-9fdb-f2b67b1f44da' }
        @{ Kind = 'Lid'; Subgroup = '4f971e89-eebd-4455-a8de-9e59040e7347'; Setting = '5ca83367-6e45-459f-a27b-476b1d01c936' }
    )
    $fields = foreach ($setting in $settings) {
        foreach ($source in @('AC', 'DC')) {
            @{
                Box = $window.FindName($setting.Kind + $source)
                Kind = $setting.Kind
                Subgroup = [guid]$setting.Subgroup
                Setting = [guid]$setting.Setting
                PluggedIn = $source -eq 'AC'
                Baseline = [uint32]0
            }
        }
    }
    foreach ($field in $fields) {
        $field.Box.DisplayMemberPath = 'Label'
        $field.Box.SelectedValuePath = 'Value'
        $field.Box.Add_SelectionChanged({
            if (!$state.Loading) {
                $applyButton.IsEnabled = @(Get-PendingChanges).Count -gt 0 -and $state.Scheme -ne [guid]::Empty
                Set-Feedback ''
            }
        })
    }

    $applyButton.Add_Click({
        $scheme = $state.Scheme
        try {
            [WidgetPowerPlan]::Apply($scheme, [PowerPlanChange[]]@(Get-PendingChanges))
            Read-Settings
            Set-Feedback 'Settings applied.'
        }
        catch {
            $message = $_.Exception.GetBaseException().Message
            try { Read-Settings } catch { $message += ' Refresh to load the current settings.' }
            Set-Feedback $message -ErrorMessage
        }
    })
    $window.FindName('RefreshButton').Add_Click({
        try { Read-Settings } catch { Set-Feedback $_.Exception.GetBaseException().Message -ErrorMessage }
    })
    $window.FindName('PinWidget').Add_Checked({ $window.Topmost = $true })
    $window.FindName('PinWidget').Add_Unchecked({ $window.Topmost = $false })
    $window.FindName('CloseButton').Add_Click({ $window.Close() })
    Initialize-WidgetLayout

    $timer = [Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromSeconds(2)
    $timer.Add_Tick({
        try {
            Show-PowerSource
            $active = [WidgetPowerPlan]::Active()
            if ($active -ne $state.Scheme) {
                $hadChanges = $applyButton.IsEnabled
                Read-Settings $active
                if ($hadChanges) { Set-Feedback 'Windows switched power plans. Review the settings for this plan.' }
            }
        }
        catch {
            Set-Feedback $_.Exception.GetBaseException().Message -ErrorMessage
        }
    })
    $window.Add_Closed({ $timer.Stop() })

    Show-PowerSource
    try { Read-Settings } catch { Set-Feedback $_.Exception.GetBaseException().Message -ErrorMessage }
    $timer.Start()
    [void]$window.ShowDialog()
}
catch {
    $message = $_.Exception.GetBaseException().Message
    [void][Windows.MessageBox]::Show($message, 'Power widget could not start', 'OK', 'Error')
    exit 1
}
