# Run: powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests\Test-QuickFiles.ps1
$ErrorActionPreference = 'Stop'
$app = Join-Path (Split-Path -Parent $PSScriptRoot) 'app'
Add-Type -Path (Join-Path $app 'QuickLink.cs')
. (Join-Path $app 'QuickLinks.ps1')
$script:failed = 0
$folder = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid())

function Test-Case {
    param([string]$Name, [scriptblock]$Body)
    try { & $Body; "PASS  $Name" }
    catch { $script:failed++; "FAIL  $Name : $($_.Exception.Message)" }
}

function Assert-Equal {
    param($Expected, $Actual)
    if ($Expected -ne $Actual) { throw "expected '$Expected', got '$Actual'" }
}

function Assert-Throws {
    param([string]$Pattern, [scriptblock]$Body)
    try { & $Body } catch { if ($_.Exception.Message -match $Pattern) { return }; throw }
    throw "expected an error that matches '$Pattern'"
}

Test-Case 'removes quotes from Copy as path' {
    Assert-Equal 'C:\My Files\a.txt' (Format-LinkPath ' "C:\My Files\a.txt" ')
}
Test-Case 'recognizes folders, files, web links and empty links' {
    Assert-Equal 'Folder' (Get-LinkKind 'C:\My Files\1. Reports')
    Assert-Equal 'File' (Get-LinkKind 'C:\Docs\Resume.docx')
    Assert-Equal 'Web' (Get-LinkKind 'https://example.com/a.pdf')
    Assert-Equal 'Empty' (Get-LinkKind '')
}
Test-Case 'uses the file name when the name is blank' {
    Assert-Equal 'Resume.docx' (New-QuickLink 1 ' ' 'C:\Docs\Resume.docx').Title
    Assert-Equal 'Docs' (New-QuickLink 1 '' 'C:\Docs\').Title
    Assert-Equal 'Add a link' (New-QuickLink 1 '' '').Title
}
Test-Case 'returns six empty links when nothing is saved' {
    $links = @(Read-QuickLinks (Join-Path $folder 'none.json'))
    Assert-Equal 6 $links.Count
    Assert-Equal 'Empty' $links[5].Kind
}
Test-Case 'saves, replaces and reads names and paths' {
    $file = Join-Path $folder 'links.json'
    $name = 'R' + [char]0xE9 + 'sum' + [char]0xE9
    $links = @(Read-QuickLinks $file)
    Save-QuickLinks $file $links
    $links[2].Name = $name
    $links[2].Path = 'C:\A [1] & B\x.docx'
    Save-QuickLinks $file $links
    $read = @(Read-QuickLinks $file)
    Assert-Equal 6 $read.Count
    Assert-Equal $name $read[2].Name
    Assert-Equal 'C:\A [1] & B\x.docx' $read[2].Path
    Assert-Equal 1 @(Get-ChildItem -LiteralPath $folder).Count
}
Test-Case 'reports an unreadable file' {
    $file = Join-Path $folder 'bad.json'
    [IO.File]::WriteAllText($file, '{ nope')
    Assert-Throws '.' { Read-QuickLinks $file }
}
Test-Case 'does not open missing or partial paths' {
    Assert-Throws 'Not found' { Open-QuickLink (Join-Path $folder 'missing.txt') }
    Assert-Throws 'not a full path' { Open-QuickLink 'missing.txt' }
}

if (Test-Path -LiteralPath $folder) { Remove-Item -LiteralPath $folder -Recurse }
if ($script:failed) { exit 1 }
