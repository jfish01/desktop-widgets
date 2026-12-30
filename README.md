# Desktop Widgets

Four small floating widgets for Windows, written in PowerShell and WPF. They need no administrator rights and no extra runtime.

| AI Usage | Power Settings |
|---|---|
| ![AI Usage widget](docs/ai-usage.png) | ![Power Settings widget](docs/power-settings.png) |
| How much of your Claude and Codex plan is left | Screen, sleep and lid settings for the current power plan |

| Quick Files | Usage Monitor |
|---|---|
| ![Quick Files widget](docs/quick-files.png) | ![Usage Monitor widget](docs/usage-monitor.png) |
| Six links that open a folder, file or web page | CPU and memory use, with the top five apps |

Each widget can be moved, resized and kept on top of other windows. It remembers a separate position and size for each set of connected screens, so it returns to its place when you dock or undock a laptop.

## Install

1. Select **Code**, then **Download ZIP**, and extract it.
2. Double-click `Install.cmd` in the extracted folder. Windows may warn you that the publisher is unknown, because the file is not signed.
3. Open the widgets from the new desktop shortcuts.

The installer copies the widgets to `%USERPROFILE%\Desktop Widgets`, removes the Windows download block from those copies, and adds four desktop shortcuts. It runs its own script with `-ExecutionPolicy Bypass`, which applies to that one run and does not change your computer's script policy.

To have Claude Code install them, use [Prompt for Claude Code.txt](Prompt%20for%20Claude%20Code.txt). Change the ZIP name in the prompt to match the file you downloaded.

## Requirements

- Windows 10 or 11
- For AI Usage, one or both of these, installed and signed in:
  - [Claude Code](https://code.claude.com/docs/en/setup) command-line program, with a paid Claude plan. The copy inside the Claude desktop app does not count.
  - Codex CLI, signed in with a ChatGPT account.

If you only have one, that side works and the other shows "Usage unavailable".

## How AI Usage works

Every 90 seconds the widget asks each command-line program for your plan usage:

- **Claude:** runs `claude -p "/usage" --output-format json` and reads the percentages and reset times from the reply. It does not send a prompt to a model.
- **Codex:** starts `codex app-server` and calls `account/rateLimits/read`.

The widget does not read your passwords or sign-in tokens, and it sends nothing to the author. It stores only its window positions on your computer.

The Claude reply is plain text, so a Claude Code update can change it and break the reader. The widget then shows "Stale" or "Usage unavailable" instead of a wrong number. Point at that text to see the reason.

## How Quick Files works

Click an empty tile to set its name and path, or choose **Edit** to change all six. You can also right-click a tile. Press Enter to save or Escape to cancel. If you leave the name blank, the widget shows the file or folder name.

Folders open in File Explorer, files in their default app, and web links in your browser. The links are stored only on your computer, in `%LOCALAPPDATA%\DesktopQuickFiles\links.json`.

## Positions on different screens

A widget saves its place when you finish dragging or resizing it. About three seconds after the connected screens change, it moves to the place you chose for those screens. On screens it has not seen before, it starts from its last position and stays fully visible.

Only dragging sets a new place. If Windows or a keyboard shortcut moves a widget, the widget moves back.

## Power Settings changes Windows settings

It changes the active power plan only when you choose **Apply**.

## Development

| Path | Contents |
|---|---|
| `app/` | Widget scripts, layouts and helper classes |
| `tests/Test-Quota.ps1` | Tests for reading and formatting usage |
| `tests/Test-QuickFiles.ps1` | Tests for saving and opening links |
| `tests/Test-WidgetLayout.ps1` | Tests for positions when the screens change. Shows a small window for about 25 seconds. |

Run the tests:

```powershell
powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests\Test-Quota.ps1
powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests\Test-QuickFiles.ps1
powershell -NoProfile -STA -ExecutionPolicy RemoteSigned -File tests\Test-WidgetLayout.ps1
```

## About

Built with Codex and Claude Code. This is a personal project with limited support. It is not affiliated with or endorsed by Anthropic, OpenAI or Microsoft.

Released under the [MIT License](LICENSE).
