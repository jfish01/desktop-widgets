function ConvertTo-ResetTime {
    param([string]$Text, [DateTimeOffset]$Now)

    # Return a real $null: ConvertTo-Json turns an empty result into {}, which is not a missing value.
    # The reader asks Claude Code for UTC. Any other time zone is not converted by guesswork.
    if ($Text -notmatch 'resets\s+(?<day>[A-Za-z]{3} \d{1,2})(?:, (?<year>\d{4}))?, (?<time>\d{1,2}(?::\d{2})?[ap]m) \(UTC\)') { return $null }
    $day = $Matches.day
    $time = $Matches.time
    $hasYear = [bool]$Matches.year
    $year = if ($hasYear) { [int]$Matches.year } else { $Now.UtcDateTime.Year }

    $formats = [string[]]@('MMM d yyyy h:mmtt', 'MMM d yyyy htt')
    $style = [Globalization.DateTimeStyles]::AssumeUniversal
    $parsed = [DateTimeOffset]::MinValue
    $culture = [Globalization.CultureInfo]::InvariantCulture
    if (![DateTimeOffset]::TryParseExact("$day $year $time", $formats, $culture, $style, [ref]$parsed)) { return $null }
    # Claude Code can omit the year. A date months in the past then belongs to next year.
    if (!$hasYear -and ($Now - $parsed).TotalDays -gt 180) { $parsed = $parsed.AddYears(1) }
    $parsed.ToUnixTimeSeconds()
}

function ConvertFrom-ClaudeUsage {
    param([string]$Text, [DateTimeOffset]$Now)

    $snapshot = @{ CapturedAt = $Now.ToUnixTimeSeconds() }
    $labels = @{ five_hour = 'Current session'; seven_day = 'Current week (all models)' }
    foreach ($name in $labels.Keys) {
        $pattern = '(?m)^\s*' + [regex]::Escape($labels[$name]) + ':\s*(?<used>\d+(?:\.\d+)?)% used(?<rest>[^\r\n]*)'
        $match = [regex]::Match($Text, $pattern)
        if (!$match.Success) { continue }
        $snapshot[$name] = @{
            Used = [double]::Parse($match.Groups['used'].Value, [Globalization.CultureInfo]::InvariantCulture)
            Reset = ConvertTo-ResetTime $match.Groups['rest'].Value $Now
        }
    }
    if ($snapshot.Count -eq 1) { throw 'Claude Code did not return plan usage.' }
    $snapshot
}

# Returns $null for anything that is not a valid Unix time.
function ConvertTo-LocalTime {
    param($Seconds)

    if ("$Seconds" -notmatch '^\d+$') { return $null }
    try { [DateTimeOffset]::FromUnixTimeSeconds([long]"$Seconds").ToLocalTime() } catch { $null }
}

function Format-Quota {
    param($Quota, [DateTimeOffset]$Now)

    $view = @{ Value = 0.0; Percentage = 'Unavailable'; Reset = 'Reset time unavailable' }
    if (!$Quota) { return $view }
    $used = if ($null -ne $Quota.Used -and "$($Quota.Used)") { $Quota.Used -as [double] }
    if ($null -eq $used) { return $view }
    $localReset = ConvertTo-LocalTime $Quota.Reset
    if ($localReset) {
        if ($localReset -le $Now) {
            $view.Reset = 'Reset passed. Waiting for update.'
            return $view
        }
        $view.Reset = 'Resets {0:ddd, MMM d h:mm tt}' -f $localReset
    }
    $view.Value = [Math]::Max(0.0, [Math]::Min(100.0, 100.0 - $used))
    $view.Percentage = '{0:0.#}% left' -f $view.Value
    $view
}
