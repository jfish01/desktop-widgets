# Shows a normal Windows notification. It also stays in the notification list of Windows.
function Show-Alert {
    param([string]$Title, [string]$Text)

    # Windows needs a name for the sender.
    $id = 'DesktopWidgets.Alerts'
    $key = "HKCU:\Software\Classes\AppUserModelId\$id"
    if (!(Test-Path -LiteralPath $key)) {
        [void](New-Item -Path $key -Force)
        [void](New-ItemProperty -LiteralPath $key -Name DisplayName -Value 'Desktop Widgets')
    }
    [void][Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
    $xml = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent('ToastText02')
    $lines = $xml.GetElementsByTagName('text')
    [void]$lines.Item(0).AppendChild($xml.CreateTextNode($Title))
    [void]$lines.Item(1).AppendChild($xml.CreateTextNode($Text))
    [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($id).Show([Windows.UI.Notifications.ToastNotification]::new($xml))
}

# One check of all usage limits. $View is the result of Format-Quota.
function Send-UsageAlert {
    param($Alerts, $Settings, [string]$Provider, [string]$Limit, $View)

    # No number, or a limit that was reset and has no new number yet.
    if ($View.Percentage -eq 'Unavailable') { return }
    $used = 100 - $View.Value
    $level = $Alerts.Check($Settings, "$Provider $Limit", $used)
    if (!$level) { return }
    $title = if ($level -eq 2) { "$Provider usage is almost at its limit" } else { "$Provider usage is high" }
    Show-Alert $title ("{0}: {1:0.#}% used. {2}" -f $Limit, $used, $View.Reset)
}

function Send-CommandAlert {
    param($Row)
    $title = if ($Row.State -eq 'Failed') { "$($Row.Source) command failed" } else { "$($Row.Source) command finished" }
    Show-Alert $title "$($Row.Project): $($Row.Title) ($($Row.Length))"
}
