# Asks the signed-in Claude Code program for plan usage. This does not send a prompt to a model.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'QuotaFormat.ps1')

$process = $null
try {
    $exe = Join-Path $env:USERPROFILE '.local\bin\claude.exe'
    if (!(Test-Path -LiteralPath $exe -PathType Leaf)) {
        # An npm installation provides claude.cmd instead of claude.exe.
        $command = Get-Command claude.exe, claude.cmd -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if (!$command) { throw 'Claude Code is not installed.' }
        $exe = $command.Source
    }

    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $exe
    # No session file, MCP servers, or user settings (hooks) for this background check.
    $start.Arguments = '-p "/usage" --output-format json --no-session-persistence --strict-mcp-config --setting-sources ""'
    if ([IO.Path]::GetExtension($exe) -eq '.cmd') {
        $start.FileName = Join-Path $env:SystemRoot 'System32\cmd.exe'
        $start.Arguments = '/d /s /c ""{0}" {1}"' -f $exe, $start.Arguments
    }
    $start.WorkingDirectory = [Environment]::GetFolderPath('LocalApplicationData')
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.StandardOutputEncoding = [Text.Encoding]::UTF8
    $start.EnvironmentVariables['TZ'] = 'UTC'

    $process = [Diagnostics.Process]::Start($start)
    $process.StandardInput.Close()
    $output = $process.StandardOutput.ReadToEndAsync()
    $null = $process.StandardError.ReadToEndAsync()
    if (!$process.WaitForExit(45000)) { throw 'Claude Code did not respond in time.' }

    $response = $output.GetAwaiter().GetResult() | ConvertFrom-Json
    if (!$response -or $response.is_error) { throw 'Claude Code did not provide usage. Check your Claude Code sign-in.' }
    ConvertFrom-ClaudeUsage $response.result ([DateTimeOffset]::UtcNow) | ConvertTo-Json -Compress
}
catch {
    @{ Error = $_.Exception.GetBaseException().Message } | ConvertTo-Json -Compress
}
finally {
    if ($process) {
        if (!$process.HasExited) { $process.Kill() }
        $process.Dispose()
    }
}
