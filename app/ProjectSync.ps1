# What the Projects widget shows about its last sync, and its rows. A scheduled task in the Claude app does the sync.

function Format-Sync {
    param([DateTimeOffset]$Now, $SyncedAt)

    if (!$SyncedAt) { return @{ Text = ''; Detail = $null; Old = $false } }
    $clock = if ($SyncedAt.Date -eq $Now.Date) { '{0:h:mm tt}' -f $SyncedAt } else { '{0:MMM d h:mm tt}' -f $SyncedAt }
    $detail = 'Last sync {0:ddd, MMM d h:mm tt}' -f $SyncedAt
    if (($Now - $SyncedAt).TotalHours -gt 24) {
        return @{ Text = "Old. From $clock"; Detail = "$detail. Check the sync task in the Claude app."; Old = $true }
    }
    @{ Text = "Synced $clock"; Detail = $detail; Old = $false }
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
