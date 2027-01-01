# When the Projects widget reads the tracker, and what it shows about that.

function Test-SyncDue {
    param([DateTimeOffset]$Now, $SyncedAt, $TriedAt, [int]$Minutes)

    # After a failed sync, wait before the next one. Each try uses some Claude usage.
    if ($TriedAt -and ($Now - $TriedAt).TotalMinutes -lt [Math]::Min($Minutes, 30)) { return $false }
    !$SyncedAt -or ($Now - $SyncedAt).TotalMinutes -ge $Minutes
}

function Format-Sync {
    param([DateTimeOffset]$Now, $SyncedAt, [int]$Minutes, [bool]$Running, [string]$ErrorText)

    $clock = if ($SyncedAt) { if ($SyncedAt.Date -eq $Now.Date) { '{0:h:mm tt}' -f $SyncedAt } else { '{0:MMM d h:mm tt}' -f $SyncedAt } }
    $detail = if ($SyncedAt) { 'Last sync {0:ddd, MMM d h:mm tt}' -f $SyncedAt }
    if ($ErrorText) { $detail = (@($detail, $ErrorText) | Where-Object { $_ }) -join '. ' }
    $old = $false
    $text = if ($Running) { 'Syncing' }
        elseif ($ErrorText) { $old = $true; if ($SyncedAt) { "Sync failed. From $clock" } else { 'Sync failed' } }
        elseif (!$SyncedAt) { '' }
        elseif (($Now - $SyncedAt).TotalMinutes -ge 2 * $Minutes) { $old = $true; "Old. From $clock" }
        else { "Synced $clock" }
    @{ Text = $text; Detail = $detail; Old = $old }
}

function ConvertTo-ProjectRow {
    param($Saved)
    foreach ($project in @($Saved.Projects)) {
        if (!$project) { continue }
        $row = [ProjectRow]::new()
        foreach ($name in 'Id', 'Name', 'Root', 'Done', 'Check', 'Total') { $row.$name = $project.$name }
        $row
    }
}

# The page of one build in the tracker.
function Get-ProjectLink {
    param([string]$Url, $Row)
    if ($Row.Root) { "$Url#home" }
    elseif ($Row.Id -match '^[A-Za-z0-9_-]+$') { "$Url#build-$($Row.Id)-home" } else { "$Url#overview" }
}
