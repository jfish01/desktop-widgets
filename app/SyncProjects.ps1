# Reads a Build Tracker with the signed-in Claude Code program and saves only the names and the numbers of its builds.
# Claude gets permission to save files in one temporary folder and no permission to change the tracker.
param([string]$Folder)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Web.Extensions
Add-Type -Path (Join-Path $PSScriptRoot 'WidgetSettings.cs')
Add-Type -Path (Join-Path $PSScriptRoot 'ProjectCount.cs') -ReferencedAssemblies ([Web.Script.Serialization.JavaScriptSerializer].Assembly.Location), 'System.Core'

$process = $null
$work = Join-Path $Folder ('sync-' + [guid]::NewGuid())
try {
    $url = [WidgetSettings]::Load().TrackerUrl
    if (![WidgetSettings]::IsTracker($url)) { throw 'Add the address of your Build Tracker in the settings of this widget.' }
    $exe = Join-Path $env:USERPROFILE '.local\bin\claude.exe'
    if (!(Test-Path -LiteralPath $exe -PathType Leaf)) {
        $command = Get-Command claude.exe, claude.cmd -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if (!$command) { throw 'Claude Code is not installed.' }
        $exe = $command.Source
    }
    # A sync that was stopped can leave its folder.
    Get-ChildItem -LiteralPath $Folder -Directory -Filter 'sync-*' | Where-Object { $_.CreationTime -lt [DateTime]::Now.AddMinutes(-30) } |
        Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    $data = Join-Path $work 'data'
    [void][IO.Directory]::CreateDirectory($data)

    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $exe
    # A small model, no session file, no user settings or MCP servers, and only the two tools for artifacts.
    $start.Arguments = '-p --model haiku --tools "ArtifactData,Artifact" --allowedTools "Edit(./data/**)" --strict-mcp-config --setting-sources "" --no-session-persistence --output-format stream-json --verbose'
    if ([IO.Path]::GetExtension($exe) -eq '.cmd') {
        $start.FileName = Join-Path $env:SystemRoot 'System32\cmd.exe'
        $start.Arguments = '/d /s /c ""{0}" {1}"' -f $exe, $start.Arguments
    }
    $start.WorkingDirectory = $work
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.StandardOutputEncoding = [Text.Encoding]::UTF8

    $process = [Diagnostics.Process]::Start($start)
    $output = $process.StandardOutput.ReadToEndAsync()
    $null = $process.StandardError.ReadToEndAsync()
    $process.StandardInput.Write(@"
Use ArtifactData (action list, query.limit 1000, out_dir "data") on the artifact URL below for these collections, all at once in one turn: builds, plan, progress. Use Artifact (action read, paths plan.js and own.js, out_dir "data") in the same turn. Then, for each build that the builds list saved, list its collection builds/ID/data the same way (out_dir "data"). A collection or file that does not exist is not an error. Never use another action. Do not read the saved files. Reply only OK, or the error in one line.
URL: $url
"@)
    $process.StandardInput.Close()
    if (!$process.WaitForExit(180000)) { throw 'Claude Code did not respond in time.' }

    [ProjectCount]::Verify($output.GetAwaiter().GetResult(), $data)
    $rows = @([ProjectCount]::Read($data) | Select-Object Id, Name, Root, Done, Check, Total)
    $result = @{ SyncedAt = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); Url = $url; Projects = $rows } | ConvertTo-Json -Compress -Depth 4
    $target = Join-Path $Folder 'projects.json'
    [IO.File]::WriteAllText("$target.tmp", $result)
    Move-Item -LiteralPath "$target.tmp" -Destination $target -Force
    '{}'
}
catch {
    @{ Error = $_.Exception.GetBaseException().Message } | ConvertTo-Json -Compress
}
finally {
    if ($process) {
        # Also the programs that it started.
        if (!$process.HasExited) { & "$env:SystemRoot\System32\taskkill.exe" /pid $process.Id /t /f 2>&1 | Out-Null }
        $process.Dispose()
    }
    # The folder has the full text of the tracker.
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
}
