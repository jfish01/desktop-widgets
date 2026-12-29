function ConvertTo-ResetTime {
    param([string]$Text, [DateTimeOffset]$Now)

    # The reader asks Claude Code for UTC. Any other time zone is not converted by guesswork.
    if ($Text -notmatch 'resets\s+(?<day>[A-Za-z]{3} \d{1,2})(?:, (?<year>\d{4}))?, (?<time>\d{1,2}(?::\d{2})?[ap]m) \(UTC\)') { return }
    $day = $Matches.day
    $time = $Matches.time
    $hasYear = [bool]$Matches.year
    $year = if ($hasYear) { [int]$Matches.year } else { $Now.UtcDateTime.Year }

    $formats = [string[]]@('MMM d yyyy h:mmtt', 'MMM d yyyy htt')
    $style = [Globalization.DateTimeStyles]::AssumeUniversal
    $parsed = [DateTimeOffset]::MinValue
    $culture = [Globalization.CultureInfo]::InvariantCulture
    if (![DateTimeOffset]::TryParseExact("$day $year $time", $formats, $culture, $style, [ref]$parsed)) { return }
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

function Format-Quota {
    param($Quota, [DateTimeOffset]$Now)

    $view = @{ Value = 0.0; Percentage = 'Unavailable'; Reset = 'Reset time unavailable' }
    if (!$Quota) { return $view }
    if ($null -ne $Quota.Reset) {
        $localReset = [DateTimeOffset]::FromUnixTimeSeconds($Quota.Reset).ToLocalTime()
        if ($localReset -le $Now) {
            $view.Reset = 'Reset passed. Waiting for update.'
            return $view
        }
        $view.Reset = 'Resets {0:ddd, MMM d h:mm tt}' -f $localReset
    }
    $view.Value = [Math]::Max(0.0, [Math]::Min(100.0, 100.0 - [double]$Quota.Used))
    $view.Percentage = '{0:0.#}% left' -f $view.Value
    $view
}
