# Desktop Widgets

Six small widgets for your Windows desktop. See how much of your Claude and Codex plan is left, watch the commands they run, track the progress of your projects, open your favorite files, change power settings, and check CPU and memory.

They stay on your desktop behind your apps, open with Windows if you choose, and keep their places when you dock or undock a laptop. Pick a theme and colors in one settings window.

<table>
  <tr>
    <td width="50%" valign="top"><b>AI Usage</b><br><img src="docs/ai-usage.png" width="380" alt="AI Usage widget"><br>How much of your Claude and Codex plan is left</td>
    <td width="50%" valign="top"><b>Command Feed</b><br><img src="docs/command-feed.png" width="380" alt="Command Feed widget"><br>Shell commands that Claude Code and Codex run, as they happen</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><b>Power Settings</b><br><img src="docs/power-settings.png" width="380" alt="Power Settings widget"><br>Screen, sleep and lid settings for the current power plan</td>
    <td width="50%" valign="top"><b>Quick Files</b><br><img src="docs/quick-files.png" width="380" alt="Quick Files widget"><br>Six links that open a folder, file or web page</td>
  </tr>
  <tr>
    <td width="50%" valign="top"><b>Usage Monitor</b><br><img src="docs/usage-monitor.png" width="380" alt="Usage Monitor widget"><br>CPU and memory use, with the top five apps</td>
    <td width="50%" valign="top"><b>Projects</b><br><img src="docs/projects.png" width="380" alt="Projects widget"><br>Progress of each project, synced from a build tracker</td>
  </tr>
</table>

The pictures show made-up data.

## How the widgets behave

- **On the desktop:** Widgets sit behind your apps and stay off the taskbar and out of Alt+Tab. Press Win+D to see them.
- **Locked in place:** The **Locked** box on any widget locks or unlocks all of them. To move a widget, clear the box, drag the widget by its title, and select the box again. When you let go, the widget snaps into line with the ones near it.
- **One size:** All widgets share the same size. To change it, use the size slider in the settings, or unlock them and drag the bottom right corner of any widget. The others, and the spaces between them, change to match.
- **Docking and monitors:** The layout stays on your main screen, whichever other screens are connected. If the main screen is too small, the widgets shrink to fit. They return to their normal size on a larger one.
- **Right-click menu:** Right-click a widget for its settings, or to turn any widget on or off.
- **Icon near the clock:** Use it to hide, show, lock, open or close the widgets, and to open the settings. Windows may put it behind the **^** arrow.
- **Alerts:** Windows notifications can warn you about high Claude or Codex usage, and tell you when a long command finishes or fails.

The first layout is made for a 1920 x 1080 main screen. On a larger screen, unlock the widgets and move or resize them once.

## Settings

Right-click a widget and choose its settings, or choose **Settings** from the icon near the clock. Changes show in the widgets within about a second. Drag a corner or an edge to resize the window. It opens at its last size.

- **Widgets** turns each widget on or off and gives it its own accent color. Usage Monitor can update every 2, 5 or 10 seconds. AI Usage can show both sides, only Claude or only Codex. For Command Feed you can pause recording here. For Projects you enter the address of your Build Tracker.
- **Look** has four themes (Graphite, Midnight, Plum and Light), one accent color for all widgets, the size of the widgets, and the opacity of the background. The size slider also works while the widgets are locked. **Back to the original look** undoes everything here except the size.
- **General** locks the widgets, turns **Snap to align** on or off, sets whether the widgets start with Windows, and has the alerts.

### Alerts

Each alert has its own switch and limit. Alerts are normal Windows notifications, so they stay in the notification list, and Do Not Disturb applies to them.

- **First usage warning** and **Final usage warning** come when a Claude or Codex limit reaches 80% and 95%. Each comes once for each limit, and again only after the usage has dropped. They need AI Usage to be on.
- **Long command finished** comes when a command in Command Feed finishes or fails after 5 minutes or more. It needs Command Feed to be on, and its hooks.

A widget that you turn off stays off after a restart and when you use the desktop icon, and the others keep their places. The X button also turns a widget off. Turn it on again in the settings, the right-click menu or the tray menu. **Close all** in the tray menu only closes the widgets, so they open again with Windows.

## Install

1. Select **Code**, then **Download ZIP**, and extract it.
2. Double-click `Install.cmd` in the extracted folder. Windows may warn you that the publisher is unknown, because the file is not signed.
3. Choose whether the widgets open when Windows starts.
4. Double-click the new **Desktop Widgets** icon. It opens the widgets and the settings window, where you turn each widget on or off.

The installer copies the widgets to `%USERPROFILE%\Desktop Widgets`, removes the Windows download block from those copies, and adds one desktop icon. It also builds three small programs on your computer from the source code in `app/`: the launcher, the tray icon and the Command Feed hook. It runs its own script with `-ExecutionPolicy Bypass`, which applies to that one run and does not change your computer's script policy.

To update from an older version, choose **Close all** in the tray menu, or close each widget, and then install again. Your Quick Files links, positions and sizes stay. If each widget had its own shortcut on the desktop or in the Startup folder, the installer replaces them with one. Positions saved by a version without the tray icon are not used.

To install without questions, run `Install.cmd -Quiet`, and add `-StartWithWindows` if you want that.

To have Claude Code install them, use [Prompt for Claude Code.txt](Prompt%20for%20Claude%20Code.txt). Change the ZIP name in the prompt to match the file you downloaded.

## Requirements

- Windows 10 or 11
- For AI Usage and Command Feed, one or both of these, installed and signed in:
  - [Claude Code](https://code.claude.com/docs/en/setup) command-line program. AI Usage needs a paid Claude plan. The copy inside the Claude desktop app does not count for AI Usage.
  - Codex CLI, signed in with a ChatGPT account.
- For Projects, which is optional: the Claude desktop app, signed in with a paid Claude plan, and a Build Tracker artifact that your account can open

If you only have one, that side of AI Usage works and the other shows "Usage unavailable".

## Connect Command Feed

Command Feed stays empty until you add its hooks. The installer does not change your Claude Code or Codex settings, so you add them yourself. Replace `YOUR-NAME` with the name of your user folder. If the path contains a space, put the path inside `\"` quotation marks.

If a file already has a `hooks` section, add these entries to it and keep the existing ones.

**Claude Code:** `%USERPROFILE%\.claude\settings.json`

```json
{
  "hooks": {
    "PreToolUse": [{ "matcher": "Bash|PowerShell", "hooks": [{ "type": "command", "command": "C:/Users/YOUR-NAME/.command-feed/CommandHook.exe claude", "async": true, "timeout": 10 }] }],
    "PostToolUse": [{ "matcher": "Bash|PowerShell", "hooks": [{ "type": "command", "command": "C:/Users/YOUR-NAME/.command-feed/CommandHook.exe claude", "async": true, "timeout": 10 }] }],
    "PostToolUseFailure": [{ "matcher": "Bash|PowerShell", "hooks": [{ "type": "command", "command": "C:/Users/YOUR-NAME/.command-feed/CommandHook.exe claude", "async": true, "timeout": 10 }] }],
    "Stop": [{ "hooks": [{ "type": "command", "command": "C:/Users/YOUR-NAME/.command-feed/CommandHook.exe claude", "async": true, "timeout": 10 }] }]
  }
}
```

**Codex:** `%USERPROFILE%\.codex\hooks.json`

```json
{
  "hooks": {
    "PreToolUse": [{ "matcher": "^Bash$", "hooks": [{ "type": "command", "command": "C:\\Users\\YOUR-NAME\\.command-feed\\CommandHook.exe codex", "async": true, "timeout": 10 }] }],
    "PostToolUse": [{ "matcher": "^Bash$", "hooks": [{ "type": "command", "command": "C:\\Users\\YOUR-NAME\\.command-feed\\CommandHook.exe codex", "async": true, "timeout": 10 }] }],
    "Stop": [{ "hooks": [{ "type": "command", "command": "C:\\Users\\YOUR-NAME\\.command-feed\\CommandHook.exe codex", "async": true, "timeout": 10 }] }]
  }
}
```

Codex does not run a new or changed hook until you approve it. Start Codex, open `/hooks`, check the commands and trust them.

## How Command Feed works

The hook program runs before and after each shell command and adds a line to a log on your computer. The widget reads that log every second. Click a command to see its full text and output.

- **Pause** stops recording new commands. **Clear** deletes the whole list, including commands that are still running.
- The log is `%USERPROFILE%\.command-feed\events.jsonl`. It holds the command, the start of its output and the project folder name. Old entries are removed when the file grows past 512 KB.
- The hook replaces text that looks like a password or key with `[hidden]`. This is a safety net and cannot recognize every secret, so treat the log as private.
- Nothing is sent anywhere.

## How AI Usage works

Every 90 seconds the widget asks each command-line program for your plan usage:

- **Claude:** runs `claude -p "/usage" --output-format json` and reads the percentages and reset times from the reply. It does not send a prompt to a model.
- **Codex:** starts `codex app-server` and calls `account/rateLimits/read`.

The widget does not read your passwords or sign-in tokens, and it sends nothing to the author.

The Claude reply is plain text, so a Claude Code update can change it and break the reader. The widget then shows "Stale" or "Usage unavailable" instead of a wrong number. Point at that text to see the reason.

## How Projects works

Projects shows the builds of a Build Tracker, which is a Claude artifact that keeps the releases of each build in its own database. Each build is one row: green is done, yellow is the rest, and the text below the bar says how many releases wait for a check. Click a row to open that build in your browser.

This widget is optional. If you do not have a Build Tracker, turn Projects off in the settings. The other widgets do not need it.

The widget itself does not connect to Claude. A scheduled task in the Claude desktop app reads the tracker and saves the numbers, and the widget shows them. To set it up:

1. Right-click the widget and choose **Projects settings**. Paste the address of your Build Tracker. It starts with `https://claude.ai/artifact/`.
2. Open [Projects sync task.txt](Projects%20sync%20task.txt), put in your tracker address and the folder of the widgets, and paste the text into a Claude Code session in the Claude desktop app. Claude creates the task.
3. Open the task in the app under **Scheduled** or **Routines** and choose **Run now** once. If it asks for permission, allow the tools that read artifacts, the index file and the script `SaveProjects.ps1`, so that later runs do not stop.

What the task does:

- It runs every 4 hours, only while the Claude app is open and the computer is awake. Change the time or use **Run now** in the Claude app.
- Each run is a Claude session and counts toward your Claude usage. A longer time between runs uses less.
- Claude reads the lists of the tracker. The instructions tell it never to change the tracker.
- The script `app/SaveProjects.ps1` checks that every list is complete, counts the releases and deletes the saved lists. It keeps only the names and the numbers, in `%USERPROFILE%\.desktop-widgets\projects.json`.
- If a run fails, the last numbers stay. The widget shows the time of the last sync, and marks the numbers as old after 24 hours.

The widget knows the data format of one kind of tracker: collections named `builds`, `plan` and `progress`, and `builds/ID/data`. Other artifacts do not work.

## How Quick Files works

Click an empty tile to set its name and path, or choose **Edit** to change all six. You can also right-click a tile. Press Enter to save or Escape to cancel. If you leave the name blank, the widget shows the file or folder name.

Folders open in File Explorer, files in their default app, and web links in your browser. The links are stored only on your computer, in `%LOCALAPPDATA%\DesktopQuickFiles\links.json`.

## Power Settings changes Windows settings

It changes the active power plan only when you choose **Apply**.

## Known limits

- The automatic tests use simulated screen sizes, not real monitors.
- The widgets rely on how Windows arranges the desktop, so a Windows update can change how they behave.

## Development

| Path | Contents |
|---|---|
| `app/*.ps1`, `app/*.xaml` | The widgets and their layouts |
| `app/WidgetSettings.cs` | Size, lock, look, places and on/off choices that all widgets share, stored in `%USERPROFILE%\.desktop-widgets\settings.txt` |
| `app/WidgetHost.cs`, `app/WidgetWindow.cs` | Desktop behaviour, dragging and resizing |
| `app/SettingsWindow.ps1`, `app/SettingsWindow.xaml`, `app/SettingsHost.cs` | The settings window |
| `app/WidgetTheme.cs` | Themes and accent colors. The layouts use their names, never a fixed color |
| `app/WidgetMenu.cs`, `app/WidgetControl.cs` | Right-click menu, and turning widgets on and off |
| `app/Shortcuts.ps1`, `app/DesktopWidgets.ico` | The desktop icon and the shortcut that starts the widgets with Windows |
| `app/WidgetAlerts.cs`, `app/ShowAlert.ps1` | When an alert comes, and the Windows notification |
| `app/SaveProjects.ps1`, `app/ProjectCount.cs`, `app/ProjectSync.ps1` | Projects: last step of the sync task, the counting and the status |
| `app/WidgetTray.cs`, `app/WidgetLauncher.cs` | Tray icon and launcher |
| `app/CommandHook.cs`, `app/CommandLog.cs` | Command Feed hook and log reader |
| `tests/` | Automatic tests |

After a change to the launcher, tray, settings or control code (`WidgetLauncher.cs`, `WidgetTray.cs`, `WidgetSettings.cs`, `WidgetWindow.cs`, `WidgetControl.cs`), run `app\Build-Launcher.ps1`. After a change to the hook, run `app\Setup-CommandFeed.ps1`, which builds all three programs.

Run the tests:

```powershell
powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests\Test-Quota.ps1
powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests\Test-QuickFiles.ps1
powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests\Test-CommandFeed.ps1
powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests\Test-Alerts.ps1
powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests\Test-Projects.ps1
powershell -NoProfile -STA -ExecutionPolicy RemoteSigned -File tests\Test-WidgetLayout.ps1
powershell -NoProfile -STA -ExecutionPolicy RemoteSigned -File tests\Test-WidgetSettings.ps1
powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests\Test-Install.ps1
```

`Test-WidgetLayout.ps1` shows two small windows for a few seconds. It uses its own settings, so open widgets do not change.

GitHub runs these tests on Windows for each pull request. It also runs `Test-SettingsWindow.ps1`, which opens the real widgets and uses the mouse. On your own computer that test is skipped unless you set the variable `CI`.

## About

Built with Codex and Claude Code. This is a personal project with limited support. It is not affiliated with or endorsed by Anthropic, OpenAI or Microsoft.

Released under the [MIT License](LICENSE).
