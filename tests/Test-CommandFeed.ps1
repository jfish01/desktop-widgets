# Run: powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests\Test-CommandFeed.ps1
$ErrorActionPreference = 'Stop'
$app = Join-Path (Split-Path -Parent $PSScriptRoot) 'app'
Add-Type -AssemblyName System.Web.Extensions, WindowsBase
$web = [Web.Script.Serialization.JavaScriptSerializer].Assembly.Location
Add-Type -Path (Join-Path $app 'CommandHook.cs') -ReferencedAssemblies $web
Add-Type -Path (Join-Path $app 'CommandLog.cs') -ReferencedAssemblies $web, 'System.Core', 'WindowsBase'
$script:failed = 0
$folder = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid())
$now = [DateTime]::UtcNow
$env:CLAUDE_PROJECT_DIR = ''

function Test-Case {
    param([string]$Name, [scriptblock]$Body)
    try { & $Body; "PASS  $Name" }
    catch { $script:failed++; "FAIL  $Name : $($_.Exception.Message)" }
}
function Assert-Equal {
    param($Expected, $Actual)
    if ($Expected -cne $Actual) { throw "expected '$Expected', got '$Actual'" }
}
function New-Record {
    param([string]$Event, [hashtable]$Extra = @{}, [string]$Source = 'Claude', [string]$Id = 't1', [string]$Command = 'npm test', [DateTime]$At = $now)
    $data = @{ hook_event_name = $Event; session_id = 's1'; cwd = 'C:\Work\Shop'; tool_name = 'PowerShell'; tool_use_id = $Id
        tool_input = @{ command = $Command; description = 'Run the tests' } }
    foreach ($key in $Extra.Keys) { $data[$key] = $Extra[$key] }
    [CommandHook]::CreateRecord($Source, ($data | ConvertTo-Json -Compress -Depth 5), $At)
}
function Get-Row {
    param([string[]]$Lines, [DateTime]$At = $now)
    $file = Join-Path $folder ([guid]::NewGuid())
    [IO.File]::WriteAllText($file, (($Lines -join "`n") + "`n"))
    $log = [CommandLog]::new($file)
    $log.Update($At)
    , $log.Rows
}

[void][IO.Directory]::CreateDirectory($folder)
try {
    Test-Case 'shows a command that is running' {
        $row = (Get-Row (New-Record PreToolUse) $now.AddSeconds(42))[0]
        Assert-Equal 'Claude Shop Running 0:42 Run the tests' "$($row.Source) $($row.Project) $($row.State) $($row.Time) $($row.Title)"
    }
    Test-Case 'shows done with output and run time' {
        $end = New-Record PostToolUse @{ duration_ms = 65000; tool_response = @{ stdout = 'ok'; stderr = 'note' } } -At $now.AddSeconds(70)
        $row = (Get-Row (New-Record PreToolUse), $end)[0]
        Assert-Equal 'Done' $row.State
        Assert-Equal "ok`nnote" $row.Output
        Assert-Equal $true $row.Time.StartsWith('1:05 ')
    }
    Test-Case 'shows a failed Claude command' {
        $row = (Get-Row (New-Record PreToolUse), (New-Record PostToolUseFailure @{ error = "Exit code 1`nbad" }))[0]
        Assert-Equal "Failed Exit code 1`nbad" "$($row.State) $($row.Output)"
    }
    Test-Case 'accepts an end that arrives before the start' {
        $rows = Get-Row (New-Record PostToolUse), (New-Record PreToolUse)
        Assert-Equal '1 Done' "$($rows.Count) $($rows[0].State)"
    }
    Test-Case 'marks a refused command when the turn stops' {
        $rows = Get-Row (New-Record PreToolUse), (New-Record PostToolUse -Id t2), (New-Record Stop)
        Assert-Equal 'Done,No result' ((@($rows | ForEach-Object State) | Sort-Object) -join ',')
    }
    Test-Case 'puts running commands first, then the newest' {
        $rows = Get-Row (New-Record PreToolUse -Id run -At $now.AddMinutes(-9)), (New-Record PostToolUse -Id old -At $now.AddMinutes(-5)), (New-Record PostToolUse -Id new)
        Assert-Equal 'Clauderun,Claudenew,Claudeold' (@($rows | ForEach-Object Id) -join ',')
    }
    Test-Case 'keeps an open row open when new commands arrive' {
        $file = Join-Path $folder 'live'; [CommandHook]::Append($file, (New-Record PreToolUse))
        $log = [CommandLog]::new($file); $log.Update($now); $log.Rows[0].Open = $true
        [CommandHook]::Append($file, (New-Record PreToolUse -Id t2 -At $now.AddSeconds(1)))
        [CommandHook]::Append($file, (New-Record PostToolUse)); $log.Update($now)
        Assert-Equal '2 True Done' "$($log.Rows.Count) $($log.Rows[1].Open) $($log.Rows[1].State)"
        $log.Clear(); $log.Update($now)
        Assert-Equal 0 $log.Rows.Count
    }
    Test-Case 'skips damaged lines' {
        Assert-Equal 1 (Get-Row '{"event":', 'x', '{}', (New-Record PreToolUse)).Count
    }
    Test-Case 'ignores other tools and bad input' {
        Assert-Equal $true ($null -eq (New-Record PreToolUse @{ tool_name = 'Read' }))
        Assert-Equal $true ($null -eq [CommandHook]::CreateRecord('Claude', '[]', $now))
    }
    Test-Case 'uses the main project name in a worktree' {
        Assert-Equal 'Shop' ([CommandHook]::ProjectName('Codex', 'C:\Work\Shop\.claude\worktrees\fix-1'))
    }
    Test-Case 'reads the Codex result from its session log' {
        foreach ($case in @(0, 'Done'), @(1, 'Failed')) {
            $file = Join-Path $folder "codex$($case[0])"
            $item = @{ type = 'CommandExecution'; id = 'exec-9'; command = @('pwsh.exe', '-Command', 'npm test'); exit_code = $case[0]; duration = @{ secs = 2; nanos = 500000000 } }
            $entry = @{ timestamp = [DateTime]::UtcNow.ToString('o'); type = 'event_msg'; payload = @{ type = 'item_completed'; item = $item } } | ConvertTo-Json -Compress -Depth 6
            [IO.File]::WriteAllText($file, $entry + "`n")
            $record = New-Record PostToolUse @{ tool_name = 'Bash'; transcript_path = $file; tool_response = 'text' } Codex | ConvertFrom-Json
            Assert-Equal "$($case[1]) 2500 text" "$($record.state) $($record.duration) $($record.output)"
        }
    }
    Test-Case 'does not guess when Codex gives no result' {
        Assert-Equal 'Finished' (New-Record PostToolUse @{ tool_name = 'Bash'; tool_response = 'text' } Codex | ConvertFrom-Json).state
    }
    Test-Case 'hides keys and passwords' {
        # Built from parts, so that secret scanners do not report this file.
        $secret = 'Zq7' + 'xK2mPw9' + 'LtR4vB8nQ1'
        foreach ($text in "password=$secret", "`$env:API_KEY = '$secret'", "--token $secret", "{`"client_secret`": `"$secret`"}", "Authorization: Bearer $secret",
            "https://me:$secret@example.com/x", ('gh' + "p_$secret$secret"), ('sk' + "-ant-$secret"), "MY_SECRET_VALUE=$secret", "$secret$secret", "DB_PASSWORD: $secret",
            ('-----BEGIN RSA ' + "PRIVATE KEY-----`n$secret`n")) {
            $masked = [CommandHook]::Mask($text)
            if ($masked.Contains($secret) -or !$masked.Contains('[hidden]')) { throw "not hidden: $text -> $masked" }
        }
        Assert-Equal $false (New-Record PreToolUse -Command "x --password $secret").Contains($secret)
    }
    Test-Case 'keeps normal commands readable' {
        foreach ($text in 'git show 4266677bad8e55db7eb1462dc972c7f06e699eef', 'npm run build -- --token-limit', 'cd C:\Users\me\Projects\MyVeryLongFolderName2026\SubFolderNumber12345',
            'Get-Content a.txt | Select-String "password"', 'dotnet test --filter Name=LoginTests', 'https://example.com:8080/a@b') {
            Assert-Equal $text ([CommandHook]::Mask($text))
        }
    }
    Test-Case 'keeps the log small and its lines whole' {
        $file = Join-Path $folder 'big'; $line = '{"a":"' + ('x' * 4000) + '"}'
        foreach ($i in 1..200) { [CommandHook]::Append($file, $line) }
        if ((Get-Item $file).Length -gt 530KB) { throw 'too large' }
        foreach ($text in [IO.File]::ReadAllLines($file)) { Assert-Equal $line $text }
    }
}
finally { Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue }

if ($script:failed) { "$($script:failed) failed"; exit 1 }
'All passed'
