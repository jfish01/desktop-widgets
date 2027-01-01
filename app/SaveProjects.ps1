# The last step of the scheduled task that syncs the Projects widget. It uses no network and no Claude usage.
# It reads the index file that the task wrote, counts the releases and saves only the names and the numbers of the builds.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Web.Extensions
Add-Type -Path (Join-Path $PSScriptRoot 'WidgetSettings.cs')
Add-Type -Path (Join-Path $PSScriptRoot 'ProjectCount.cs') -ReferencedAssemblies ([Web.Script.Serialization.JavaScriptSerializer].Assembly.Location), 'System.Core'

$indexPath = Join-Path ([WidgetSettings]::Folder) 'projects-index.json'
$target = Join-Path ([WidgetSettings]::Folder) 'projects.json'
try {
    if (!(Test-Path -LiteralPath $indexPath)) { throw 'The index file is missing.' }
    $index = [ProjectCount]::Index($indexPath)
    $url = [WidgetSettings]::Load().TrackerUrl
    if (![WidgetSettings]::IsTracker($url)) { throw 'The settings of the Projects widget have no Build Tracker address.' }
    if ($index['url'] -ne $url) { throw 'The task reads another Build Tracker than the one in the settings of the Projects widget.' }
    $rows = @([ProjectCount]::Read($index) | Select-Object Id, Name, Root, Done, Check, Total)
    $result = @{ SyncedAt = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); Url = $url; Projects = $rows } | ConvertTo-Json -Compress -Depth 4
    [IO.File]::WriteAllText("$target.tmp", $result)
    Move-Item -LiteralPath "$target.tmp" -Destination $target -Force
    foreach ($row in $rows) { "$($row.Name): $($row.Done) of $($row.Total) done, $($row.Check) to check" }

    # The saved lists have the full text of the tracker. Delete only the copies that the Claude app made for this task.
    $files = foreach ($name in @($index.Keys)) { if ($index[$name] -is [string]) { if ($name -like '*.js') { $index[$name] } } elseif ($index[$name]) { $index[$name]['file'] } }
    foreach ($file in $files) {
        if ($file -match '\\tool-results\\mcp-claude-artifacts-blob-[^\\]+$|\\artifact-files\\[^\\]+\\(plan|own)\.js$') { Remove-Item -LiteralPath $file -ErrorAction SilentlyContinue }
    }
}
catch {
    "Not saved. $($_.Exception.GetBaseException().Message)"
    exit 1
}
finally { Remove-Item -LiteralPath $indexPath -ErrorAction SilentlyContinue }
