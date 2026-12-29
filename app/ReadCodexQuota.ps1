#Requires -Version 5.1
$ErrorActionPreference = 'Stop'

function Receive-Response {
    param([int]$RequestId)

    while ($true) {
        $remaining = [int]($deadline - [DateTime]::UtcNow).TotalMilliseconds
        $read = $server.StandardOutput.ReadLineAsync()
        if ($remaining -le 0 -or !$read.Wait($remaining)) { throw 'Codex did not respond in time.' }
        if ($null -eq $read.Result) { throw 'Codex closed its usage connection.' }
        if (!$read.Result.StartsWith('{')) { continue }
        $message = $read.Result | ConvertFrom-Json
        if ($message.id -ne $RequestId) { continue }
        if ($null -ne $message.error) { throw 'Codex did not provide account usage. Check your Codex sign-in.' }
        return $message.result
    }
}

$server = $null
try {
    $exe = Get-Command codex.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $start = [Diagnostics.ProcessStartInfo]::new()
    if ($exe) {
        $start.FileName = $exe.Source
        $start.Arguments = 'app-server --listen stdio://'
    }
    else {
        $cmd = Get-Command codex.cmd -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if (!$cmd) { throw 'Codex CLI is unavailable.' }
        $start.FileName = Join-Path $env:SystemRoot 'System32/cmd.exe'
        $start.Arguments = '/d /s /c ""{0}" app-server --listen stdio://"' -f $cmd.Source
    }
    $start.WorkingDirectory = [Environment]::GetFolderPath('LocalApplicationData')
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $server = [Diagnostics.Process]::Start($start)
    $stderr = $server.StandardError.ReadToEndAsync()
    $deadline = [DateTime]::UtcNow.AddSeconds(20)

    $server.StandardInput.WriteLine('{"id":1,"method":"initialize","params":{"clientInfo":{"name":"desktop_quota_widget","version":"1.0.0"}}}')
    $null = Receive-Response 1
    $server.StandardInput.WriteLine('{"method":"initialized"}')
    $server.StandardInput.WriteLine('{"id":2,"method":"account/rateLimits/read"}')
    $response = Receive-Response 2
    $limits = $response.rateLimitsByLimitId.codex
    if (!$limits) { $limits = $response.rateLimits }
    $snapshot = @{ CapturedAt = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() }
    foreach ($window in @($limits.primary, $limits.secondary)) {
        if ($null -eq $window.usedPercent -or $null -eq $window.resetsAt) { continue }
        switch ($window.windowDurationMins) {
            300 { $snapshot.five_hour = @{ Used = [double]$window.usedPercent; Reset = [long]$window.resetsAt } }
            10080 { $snapshot.seven_day = @{ Used = [double]$window.usedPercent; Reset = [long]$window.resetsAt } }
        }
    }
    $snapshot | ConvertTo-Json -Compress
}
catch {
    @{ Error = $_.Exception.GetBaseException().Message } | ConvertTo-Json -Compress
}
finally {
    if ($server) {
        $server.StandardInput.Close()
        if (!$server.WaitForExit(2000)) { $server.Kill() }
        $server.Dispose()
    }
}
