$linkCount = 6

# Explorer's "Copy as path" adds quotation marks, so remove them.
function Format-LinkPath {
    param([string]$Text)
    return $Text.Trim().Trim('"').Trim()
}

function Test-WebLink {
    param([string]$Path)
    return $Path -match '^https?://'
}

# Judged from the text only, because a disconnected network drive is slow to check.
function Get-LinkKind {
    param([string]$Path)

    if (!$Path) { return 'Empty' }
    if (Test-WebLink $Path) { return 'Web' }
    if ($Path -match '\.[A-Za-z0-9]{1,8}$') { return 'File' }
    return 'Folder'
}

function Get-LinkTitle {
    param([string]$Name, [string]$Path)

    if ($Name.Trim()) { return $Name.Trim() }
    if (!$Path) { return 'Add a link' }
    if (Test-WebLink $Path) { return ([uri]$Path).Host }
    $leaf = ($Path.TrimEnd('\', '/') -split '[\\/]')[-1]
    if ($leaf) { return $leaf }
    return $Path
}

function New-QuickLink {
    param([int]$Number, [string]$Name, [string]$Path)

    $link = [QuickLink]::new()
    $link.Number = $Number
    $link.Path = Format-LinkPath $Path
    $link.Kind = Get-LinkKind $link.Path
    $link.Name = $Name.Trim()
    $link.Title = Get-LinkTitle $link.Name $link.Path
    $link.Detail = if ($link.Path) { $link.Path } else { 'Click to set the path' }
    return $link
}

# Always returns six links. Throws if the file exists but cannot be read.
function Read-QuickLinks {
    param([string]$File)

    $saved = @()
    if (Test-Path -LiteralPath $File -PathType Leaf) {
        $saved = @((Get-Content -LiteralPath $File -Raw -Encoding UTF8 | ConvertFrom-Json).Links)
    }
    for ($i = 0; $i -lt $linkCount; $i++) {
        $item = if ($i -lt $saved.Count) { $saved[$i] }
        New-QuickLink ($i + 1) ([string]$item.Name) ([string]$item.Path)
    }
}

function Save-QuickLinks {
    param([string]$File, [object[]]$Links)

    $data = @{ Links = @($Links | ForEach-Object { @{ Name = $_.Name; Path = $_.Path } }) }
    $directory = Split-Path -Parent $File
    [void][IO.Directory]::CreateDirectory($directory)
    $temporary = Join-Path $directory ([guid]::NewGuid().ToString() + '.tmp')
    try {
        [IO.File]::WriteAllText($temporary, ($data | ConvertTo-Json -Depth 4))
        if ([IO.File]::Exists($File)) { [IO.File]::Replace($temporary, $File, [NullString]::Value) }
        else { [IO.File]::Move($temporary, $File) }
    }
    finally {
        if ([IO.File]::Exists($temporary)) { Remove-Item -LiteralPath $temporary -ErrorAction SilentlyContinue }
    }
}

# Folders open in File Explorer, files in their default app, and web links in the browser.
function Open-QuickLink {
    param([string]$Path)

    $target = $Path
    $start = [Diagnostics.ProcessStartInfo]::new()
    if (!(Test-WebLink $Path)) {
        $target = [Environment]::ExpandEnvironmentVariables($Path)
        if (![IO.Path]::IsPathRooted($target)) { throw "This is not a full path: $Path" }
        if (!(Test-Path -LiteralPath $target)) { throw "Not found: $Path" }
        if (Test-Path -LiteralPath $target -PathType Leaf) {
            $start.WorkingDirectory = [IO.Path]::GetDirectoryName($target)
        }
    }
    $start.FileName = $target
    $start.UseShellExecute = $true
    [void][Diagnostics.Process]::Start($start)
}
