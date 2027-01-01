# Run: powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests\Test-Alerts.ps1
# Tests when an alert comes and what it says. It shows no notification.
$ErrorActionPreference = 'Stop'
$app = Join-Path (Split-Path -Parent $PSScriptRoot) 'app'
Add-Type -AssemblyName System.Web.Extensions, WindowsBase
Add-Type -Path (Join-Path $app 'WidgetSettings.cs'), (Join-Path $app 'WidgetAlerts.cs')
Add-Type -Path (Join-Path $app 'CommandLog.cs') -ReferencedAssemblies ([Web.Script.Serialization.JavaScriptSerializer].Assembly.Location), 'System.Core', 'WindowsBase'
. (Join-Path $app 'QuotaFormat.ps1')
. (Join-Path $app 'ShowAlert.ps1')
$script:failed = 0
$script:shown = @()
function Show-Alert { param([string]$Title, [string]$Text) $script:shown += "$Title / $Text" }

function Assert-Equal {
    param([string]$Name, $Expected, $Actual)
    if ("$Expected" -ceq "$Actual") { "PASS  $Name" }
    else { $script:failed++; "FAIL  $Name : expected '$Expected', got '$Actual'" }
}

$folder = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid())
[void][IO.Directory]::CreateDirectory($folder)
try {
    $file = Join-Path $folder 'alerts.txt'
    $settings = [WidgetSettings]::new()
    $alerts = [UsageAlerts]::new($file)
    Assert-Equal 'each warning comes one time' '0 1 0 2 0 0' ((79.9, 80, 90, 95, 100, 96 | ForEach-Object { $alerts.Check($settings, 'Claude Weekly', $_) }) -join ' ')
    Assert-Equal 'each limit has its own warning' 1 $alerts.Check($settings, 'Codex Weekly', 85)
    Assert-Equal 'a restart does not repeat a warning' '0 0' "$([UsageAlerts]::new($file).Check($settings, 'Claude Weekly', 97)) $([UsageAlerts]::new($file).Check($settings, 'Codex Weekly', 86))"
    Assert-Equal 'a warning comes again after the usage went down' '0 1' ((5, 82 | ForEach-Object { $alerts.Check($settings, 'Claude Weekly', $_) }) -join ' ')
    Assert-Equal 'from low to the limit: only the final warning' '2' $alerts.Check($settings, 'Claude 5 hours', 99)
    $settings.WarnOn = $false
    Assert-Equal 'first warning off' '0 2' ((90, 95 | ForEach-Object { $alerts.Check($settings, 'a', $_) }) -join ' ')
    $settings.WarnOn = $true; $settings.FinalOn = $false
    Assert-Equal 'final warning off' '1 0' ((90, 99 | ForEach-Object { $alerts.Check($settings, 'b', $_) }) -join ' ')
    $settings.FinalOn = $true; $settings.SetWarnPercent(60)
    Assert-Equal 'another percentage' '0 1' ((59, 60 | ForEach-Object { $alerts.Check($settings, 'c', $_) }) -join ' ')

    $settings = [WidgetSettings]::new()
    $now = [DateTimeOffset]::Now
    $later = $now.AddHours(3)
    foreach ($used in 50, 84, 84, 96) {
        $view = Format-Quota @{ Used = $used; Reset = $later.ToUnixTimeSeconds() } $now
        Send-UsageAlert $alerts $settings 'Codex' '5 hours' $view
    }
    $reset = 'Resets {0:ddd, MMM d h:mm tt}' -f $later
    Assert-Equal 'the text of a usage alert' "Codex usage is high / 5 hours: 84% used. $reset | Codex usage is almost at its limit / 5 hours: 96% used. $reset" ($script:shown -join ' | ')
    $script:shown = @()
    Send-UsageAlert $alerts $settings 'Claude' 'x' (Format-Quota @{ Used = 99; Reset = $now.AddMinutes(-1).ToUnixTimeSeconds() } $now)
    Send-UsageAlert $alerts $settings 'Claude' 'x' (Format-Quota $null $now)
    Assert-Equal 'no alert without a current number' 0 $script:shown.Count

    # Long commands.
    $log = Join-Path $folder 'events.jsonl'
    $clock = $now.ToUnixTimeMilliseconds()
    function Add-Command {
        param([string]$Id, [int]$Minutes, [string]$State, [long]$End)
        $data = @{ source = 'Claude'; session = 's'; id = $Id; project = 'Shop'; command = 'npm test'; description = "Run $Id"; time = $End; event = 'end'; state = $State; output = ''; duration = $Minutes * 60000 }
        [IO.File]::AppendAllText($log, ($data | ConvertTo-Json -Compress) + "`n")
    }
    Add-Command 'before' 30 'Done' ($clock - 60000)
    $feed = [CommandLog]::new($log)
    $end = $clock + 5000
    Add-Command 'short' 4 'Done' $end
    Add-Command 'long' 5 'Done' $end
    Add-Command 'bad' 75 'Failed' $end
    Add-Command 'background' 9 'Background' $end
    $feed.Update([DateTime]::Now)
    foreach ($row in $feed.TakeLong(5)) { Send-CommandAlert $row }
    Assert-Equal 'only long commands that ended after the start' 'Claude command failed / Shop: Run bad (1:15:00) | Claude command finished / Shop: Run long (5:00)' (($script:shown | Sort-Object) -join ' | ')
    Add-Command 'next' 1 'Done' $end
    $feed.Update([DateTime]::Now)
    Assert-Equal 'each command comes one time' 0 $feed.TakeLong(5).Count
}
finally { Remove-Item -LiteralPath $folder -Recurse }
if ($script:failed) { exit 1 }
