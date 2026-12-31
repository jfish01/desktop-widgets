# Run: powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests\Test-Quota.ps1
$ErrorActionPreference = 'Stop'
$library = Join-Path (Split-Path -Parent $PSScriptRoot) 'app\QuotaFormat.ps1'
if (Test-Path -LiteralPath $library) { . $library }
$script:failed = 0

function Test-Case {
    param([string]$Name, [scriptblock]$Body)
    try { & $Body; "PASS  $Name" }
    catch { $script:failed++; "FAIL  $Name : $($_.Exception.Message)" }
}

function Assert-Equal {
    param($Expected, $Actual)
    if ($Expected -ne $Actual) { throw "expected '$Expected', got '$Actual'" }
}

function Get-Epoch {
    param([string]$Text)
    [DateTimeOffset]::Parse($Text, [Globalization.CultureInfo]::InvariantCulture).ToUnixTimeSeconds()
}

$now = [DateTimeOffset]::Parse('2026-12-29T07:00:00Z')
$dot = [char]0xB7
$text = "You are currently using your subscription`n`n" +
    "Current session: 47% used $dot 3h 21m of 5h $dot resets Dec 29, 8:30am (UTC)`n" +
    "Current week (all models): 19% used $dot day 2 of 7 $dot resets Jan 4, 2027, 2am (UTC)`n" +
    "Current week (Opus): 88% used $dot resets Jan 4, 2027, 2am (UTC)`n`n  80%  Review sessions"

Test-Case 'reads both windows and ignores per-model weekly' {
    $result = ConvertFrom-ClaudeUsage $text $now
    Assert-Equal 47 $result.five_hour.Used
    Assert-Equal (Get-Epoch '2026-12-29T08:30:00Z') $result.five_hour.Reset
    Assert-Equal 19 $result.seven_day.Used
    Assert-Equal (Get-Epoch '2027-01-04T02:00:00Z') $result.seven_day.Reset
}
Test-Case 'uses next year when a date without a year is in January' {
    $eve = [DateTimeOffset]::Parse('2026-12-31T22:00:00Z')
    $result = ConvertFrom-ClaudeUsage 'Current session: 5% used - resets Jan 1, 1am (UTC)' $eve
    Assert-Equal (Get-Epoch '2027-01-01T01:00:00Z') $result.five_hour.Reset
}
Test-Case 'keeps the percentage when there is no reset time' {
    $result = ConvertFrom-ClaudeUsage 'Current session: 0% used' $now
    Assert-Equal 0 $result.five_hour.Used
    Assert-Equal $null $result.five_hour.Reset
}
Test-Case 'does not guess when the time zone is not UTC' {
    $result = ConvertFrom-ClaudeUsage 'Current session: 5% used - resets Dec 29, 1am (America/Los_Angeles)' $now
    Assert-Equal 5 $result.five_hour.Used
    Assert-Equal $null $result.five_hour.Reset
}
Test-Case 'rejects text with no usage' {
    $message = ''
    try { $null = ConvertFrom-ClaudeUsage 'Something else' $now } catch { $message = $_.Exception.Message }
    Assert-Equal 'Claude Code did not return plan usage.' $message
}
Test-Case 'shows remaining, not used' {
    $view = Format-Quota @{ Used = 43; Reset = $now.AddHours(1).ToUnixTimeSeconds() } $now
    Assert-Equal '57% left' $view.Percentage
    Assert-Equal 57 $view.Value
}
Test-Case 'never shows less than zero remaining' {
    $view = Format-Quota @{ Used = 104; Reset = $now.AddHours(1).ToUnixTimeSeconds() } $now
    Assert-Equal '0% left' $view.Percentage
}
Test-Case 'missing data is unavailable, not 100% left' {
    $view = Format-Quota $null $now
    Assert-Equal 'Unavailable' $view.Percentage
    Assert-Equal 0 $view.Value
}
Test-Case 'a passed reset waits for new data' {
    $view = Format-Quota @{ Used = 43; Reset = $now.AddHours(-1).ToUnixTimeSeconds() } $now
    Assert-Equal 'Unavailable' $view.Percentage
    Assert-Equal 'Reset passed. Waiting for update.' $view.Reset
}
Test-Case 'shows remaining when only the reset time is missing' {
    $view = Format-Quota @{ Used = 0; Reset = $null } $now
    Assert-Equal '100% left' $view.Percentage
    Assert-Equal 'Reset time unavailable' $view.Reset
}
Test-Case 'survives the trip through JSON when there is no reset time' {
    # Claude Code gives no reset time for an unused window. The reader sends the result to the widget as JSON.
    $json = ConvertFrom-ClaudeUsage 'Current session: 0% used' $now | ConvertTo-Json -Compress
    $quota = ($json | ConvertFrom-Json).five_hour
    Assert-Equal $true ($null -eq $quota.Reset)
    $view = Format-Quota $quota $now
    Assert-Equal '100% left' $view.Percentage
    Assert-Equal 'Reset time unavailable' $view.Reset
}
Test-Case 'accepts an unreadable reset time' {
    foreach ($reset in '{}', '""', '"soon"', '[]', '99999999999999999999', '-5') {
        $view = Format-Quota ("{`"Used`":43,`"Reset`":$reset}" | ConvertFrom-Json) $now
        Assert-Equal '57% left' $view.Percentage
        Assert-Equal 'Reset time unavailable' $view.Reset
    }
}
Test-Case 'an unreadable percentage is unavailable, not 100% left' {
    foreach ($quota in '{"Reset":null}', '{"Used":null}', '{"Used":{}}', '{"Used":"x"}', '{"Used":""}') {
        $view = Format-Quota ($quota | ConvertFrom-Json) $now
        Assert-Equal 'Unavailable' $view.Percentage
        Assert-Equal 0 $view.Value
    }
}

if ($script:failed) { "$($script:failed) failed"; exit 1 }
'All passed'
