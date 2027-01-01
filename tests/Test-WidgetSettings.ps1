# Run: powershell -NoProfile -STA -ExecutionPolicy RemoteSigned -File tests\Test-WidgetSettings.ps1
# Tests the saved choices, the themes and the startup shortcut. It uses its own folders.
$ErrorActionPreference = 'Stop'
$folder = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid())
$env:DESKTOP_WIDGETS_FOLDER = $folder
$app = Join-Path (Split-Path -Parent $PSScriptRoot) 'app'
Add-Type -AssemblyName PresentationFramework
. (Join-Path $app 'WidgetLayout.ps1')
. (Join-Path $app 'Shortcuts.ps1')
$script:failed = 0

function Assert-Equal {
    param([string]$Name, $Expected, $Actual)
    if ("$Expected" -eq "$Actual") { "PASS  $Name" }
    else { $script:failed++; "FAIL  $Name : expected '$Expected', got '$Actual'" }
}

function Format-Look {
    param($Settings)
    "$($Settings.Theme) $($Settings.Accent) $($Settings.Opacity) off:$($Settings.Off -join ',') own:$($Settings.Accents.Count) $($Settings.UpdateSeconds) $($Settings.QuotaShow)"
}

function Get-Luminance {
    param($Color)
    $parts = foreach ($value in $Color.R, $Color.G, $Color.B) {
        $part = $value / 255
        if ($part -le 0.04045) { $part / 12.92 } else { [Math]::Pow(($part + 0.055) / 1.055, 2.4) }
    }
    0.2126 * $parts[0] + 0.7152 * $parts[1] + 0.0722 * $parts[2]
}

function Get-Contrast {
    param($First, $Second)
    $a = Get-Luminance $First; $b = Get-Luminance $Second
    ([Math]::Max($a, $b) + 0.05) / ([Math]::Min($a, $b) + 0.05)
}

try {
    $first = 'Graphite Original 100 off: own:0 2 Both'
    Assert-Equal 'no settings yet: the original look, all widgets on' $first (Format-Look ([WidgetSettings]::Load()))

    # A file from the version without themes.
    [void][IO.Directory]::CreateDirectory($folder)
    [IO.File]::WriteAllText([WidgetSettings]::FilePath, "Width=400`r`nLocked=no`r`nAI Usage=700,20`r`nQuick Files=10,20")
    $old = [WidgetSettings]::Load()
    Assert-Equal 'older file: original look' $first (Format-Look $old)
    Assert-Equal 'older file: size, lock and places stay' '400 False 700,20 10,20' "$($old.Width) $($old.Locked) $($old.Places['AI Usage'] -join ',') $($old.Places['Quick Files'] -join ',')"

    [WidgetSettings]::Update({ param($s)
        $s.Theme = 'Plum'; $s.Accent = 'Blue'; $s.Opacity = 70; $s.UpdateSeconds = 10; $s.QuotaShow = 'Codex'
        $s.SetOn('AI Usage', $false); $s.SetOn('Command Feed', $false); $s.SetAccent('Quick Files', 'Gold') })
    $saved = [WidgetSettings]::Load()
    Assert-Equal 'every choice is saved' 'Plum Blue 70 off:Command Feed,AI Usage own:1 10 Codex' (Format-Look $saved)
    Assert-Equal 'own accent, and the accent for all' 'Gold Blue' "$($saved.AccentOf('Quick Files')) $($saved.AccentOf('AI Usage'))"
    Assert-Equal 'off widgets keep their place' '700,20' ($saved.Places['AI Usage'] -join ',')
    Assert-Equal 'no extra places from the new lines' 6 $saved.Places.Count
    [WidgetSettings]::Update({ param($s) $s.SetOn('AI Usage', $true); $s.SetOn('AI Usage', $true); $s.SetAccent('Quick Files', ''); $s.ResetLook() })
    Assert-Equal 'on again, and the original look' 'Graphite Original 100 off:Command Feed own:0 10 Codex' (Format-Look ([WidgetSettings]::Load()))

    [IO.File]::WriteAllText([WidgetSettings]::FilePath, "Theme=Nothing`r`nAccent=#zz`r`nOpacity=5`r`nOff=Rubbish|Quick Files`r`nUpdateSeconds=0`r`nQuotaShow=x")
    $damaged = [WidgetSettings]::Load()
    Assert-Equal 'damaged values: safe defaults' '100 Quick Files 2 Both' "$($damaged.Opacity) $($damaged.Off -join ',') $($damaged.UpdateSeconds) $($damaged.QuotaShow)"
    $fallback = [Windows.ResourceDictionary]::new(); [WidgetTheme]::Apply($fallback, $damaged.Theme, $damaged.Accent)
    Assert-Equal 'an unknown theme and accent give the original colors' '#FF212729 #FFB8E896' "$($fallback['Panel']) $($fallback['AccentGreen'])"

    # A settings file from before the Projects widget.
    $area = 0, 0, 1920, 1020
    $five = "Width=422`r`nUsage Monitor=996,10`r`nCommand Feed=995,271`r`nPower settings=1424,11`r`nAI Usage=1423,270`r`nQuick Files=1430,531"
    [IO.File]::WriteAllText([WidgetSettings]::FilePath, $five)
    $new = [WidgetSettings]::Load(); $new.Fit($area)
    Assert-Equal 'Projects goes below Command Feed' '995,532' ($new.Places['Projects'] -join ',')
    [WidgetSettings]::Update({ param($s) $s.Theme = 'Plum' })
    Assert-Equal 'a change before the first check does not save a wrong place' $false ([IO.File]::ReadAllText([WidgetSettings]::FilePath) -match 'Projects=')
    [WidgetSettings]::Update({ param($s) $s.Fit($area) })
    $text = [IO.File]::ReadAllText([WidgetSettings]::FilePath)
    Assert-Equal 'the other widgets keep their places' 6 @(($five -split '\r\n') + 'Projects=995,532' | Where-Object { $_ -notlike 'Width*' -and $text.Contains($_) }).Count
    [IO.File]::WriteAllText([WidgetSettings]::FilePath, ($five -replace '995,271', '995,700'))
    $low = [WidgetSettings]::Load(); $low.Fit($area); $p = $low.Places['Projects']
    Assert-Equal 'no space there: a free place, and nothing else moves' '1423,270 True' "$($low.Places['AI Usage'] -join ',') $(@($low.Places.GetEnumerator() | Where-Object { $_.Key -ne 'Projects' -and [Math]::Abs($_.Value[0] - $p[0]) -lt 422 -and [Math]::Abs($_.Value[1] - $p[1]) -lt 256 }).Count -eq 0)"

    # Alerts, sync, snap and the settings window.
    [IO.File]::WriteAllText([WidgetSettings]::FilePath, '')
    [WidgetSettings]::Update({ param($s) $s.Snap = $false; $s.WarnOn = $false; $s.CommandOn = $false; $s.SetWarnPercent(70); $s.SetFinalPercent(90); $s.CommandMinutes = 12; $s.SyncMinutes = 240; $s.TrackerUrl = 'https://claude.ai/artifact/AbCdEfGhIjKl'; $s.Window = 450, 700 })
    $s = [WidgetSettings]::Load()
    Assert-Equal 'the new choices are saved' 'False False True False 70 90 12 240 https://claude.ai/artifact/AbCdEfGhIjKl 450,700' "$($s.Snap) $($s.WarnOn) $($s.FinalOn) $($s.CommandOn) $($s.WarnPercent) $($s.FinalPercent) $($s.CommandMinutes) $($s.SyncMinutes) $($s.TrackerUrl) $($s.Window -join ',')"
    [IO.File]::WriteAllText([WidgetSettings]::FilePath, "AlertWarnPercent=99`r`nAlertFinalPercent=101`r`nAlertCommandMinutes=0`r`nSyncMinutes=1`r`nSettingsWindow=5,5")
    $s = [WidgetSettings]::Load()
    Assert-Equal 'damaged new values: safe defaults' '94 95 5 60 400,600' "$($s.WarnPercent) $($s.FinalPercent) $($s.CommandMinutes) $($s.SyncMinutes) $($s.Window -join ',')"
    $s.SetWarnPercent(97); $up = "$($s.WarnPercent) $($s.FinalPercent)"; $s.SetFinalPercent(60)
    Assert-Equal 'the first warning stays below the final one' '97 98 59 60' "$up $($s.WarnPercent) $($s.FinalPercent)"

    $s = [WidgetSettings]::new()
    Assert-Equal 'snap: same edge, and the usual space below' '1428,812' ($s.SnapTo('Command Feed', 1437, 820) -join ',')
    Assert-Equal 'snap: too far away' '600,700' ($s.SnapTo('Command Feed', 600, 700) -join ',')
    $s.Snap = $false
    Assert-Equal 'snap off' '1437,820' ($s.SnapTo('Command Feed', 1437, 820) -join ',')

    # The layouts.
    foreach ($file in Get-ChildItem $app -Filter *.xaml) {
        $text = [IO.File]::ReadAllText($file.FullName)
        $unknown = @([regex]::Matches($text, 'DynamicResource (\w+)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique | Where-Object { [WidgetTheme]::Names -notcontains $_ })
        $fixed = @([regex]::Matches($text, '"#[0-9A-Fa-f]{6,8}"'))
        Assert-Equal "$($file.Name): only colors from the theme" ' 0' "$($unknown -join ',') $($fixed.Count)"
        [void][Windows.Markup.XamlReader]::Parse($text)
    }

    # Text must be easy to read in every theme with every accent color.
    foreach ($theme in [WidgetTheme]::ThemeChoices) {
        $low = foreach ($accent in @([WidgetSettings]::OriginalAccent) + [WidgetTheme]::AccentChoices) {
            $colors = [Windows.ResourceDictionary]::new()
            [WidgetTheme]::Apply($colors, $theme, $accent)
            if ($colors.Count -ne [WidgetTheme]::Names.Count) { "$accent has missing colors" }
            foreach ($text in 'Text', 'TextSoft', 'TextMuted', 'TextFaint', 'Info', 'Warning', 'AccentGreen', 'AccentBlue', 'AccentOrange', 'StatusDone', 'StatusWait', 'StatusFailed') {
                foreach ($back in 'Top', 'Detail', 'Panel', 'Button', 'Field') {
                    if ((Get-Contrast $colors[$text].Color $colors[$back].Color) -lt 4.5) { "$accent $text on $back" }
                }
            }
            if ((Get-Contrast $colors['AccentFillText'].Color $colors['AccentFill'].Color) -lt 4.5) { "$accent button" }
        }
        Assert-Equal "$theme`: all text is easy to read" '' (@($low) -join '; ')
    }

    # The startup shortcut.
    $root = Join-Path $folder 'Desktop Widgets'; $start = Join-Path $folder 'Startup'
    [void][IO.Directory]::CreateDirectory($start)
    $shell = New-Object -ComObject WScript.Shell
    foreach ($entry in @('AI Usage', "$root\app\WidgetLauncher.exe"), @('Quick Files', "$env:SystemRoot\notepad.exe")) {
        $link = $shell.CreateShortcut((Join-Path $start "$($entry[0]).lnk")); $link.TargetPath = $entry[1]; $link.Save()
    }
    Assert-Equal 'an older startup shortcut is found' 1 @(Get-WidgetShortcut $root $start).Count
    Set-WidgetShortcut $root $start '--saved' $true
    $names = (Get-ChildItem $start | Sort-Object Name | ForEach-Object Name) -join ','
    Assert-Equal 'one new shortcut replaces ours; another program keeps its own' 'Desktop Widgets.lnk,Quick Files.lnk' $names
    Assert-Equal 'it opens the saved widgets' '--saved' $shell.CreateShortcut((Join-Path $start 'Desktop Widgets.lnk')).Arguments
    Set-WidgetShortcut $root $start '--saved' $true
    Set-WidgetShortcut $root $start '--saved' $false
    Assert-Equal 'off removes only our shortcut' 'Quick Files.lnk' ((Get-ChildItem $start | ForEach-Object Name) -join ',')
}
finally { if (Test-Path -LiteralPath $folder) { Remove-Item -LiteralPath $folder -Recurse } }
if ($script:failed) { exit 1 }
