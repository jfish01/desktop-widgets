# Desktop Widgets

Three small floating widgets for Windows, written in PowerShell and WPF. They need no administrator rights and no extra runtime.

| AI Usage | Power Settings | Usage Monitor |
|---|---|---|
| ![AI Usage widget](docs/ai-usage.png) | ![Power Settings widget](docs/power-settings.png) | ![Usage Monitor widget](docs/usage-monitor.png) |
| How much of your Claude and Codex plan is left | Screen, sleep and lid settings for the current power plan | CPU and memory use, with the top five apps |

Each widget can be moved, resized and kept on top of other windows. It remembers its position and size.

## Install

1. Select **Code**, then **Download ZIP**, and extract it.
2. Double-click `Install.cmd` in the extracted folder. Windows may warn you that the publisher is unknown, because the file is not signed.
3. Open the widgets from the new desktop shortcuts.

The installer copies the widgets to `%USERPROFILE%\Desktop Widgets`, removes the Windows download block from those copies, and adds three desktop shortcuts. It runs its own script with `-ExecutionPolicy Bypass`, which applies to that one run and does not change your computer's script policy.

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

The widget does not read your passwords or sign-in tokens, and it sends nothing to the author. It stores only the window position on your computer.

The Claude reply is plain text, so a Claude Code update can change it and break the reader. The widget then shows "Stale" or "Usage unavailable" instead of a wrong number. Point at that text to see the reason.

## Power Settings changes Windows settings

It changes the active power plan only when you choose **Apply**.

## Development

| Path | Contents |
|---|---|
| `app/` | Widget scripts, layouts and helper classes |
| `tests/Test-Quota.ps1` | Tests for reading and formatting usage |

Run the tests:

```powershell
powershell -NoProfile -ExecutionPolicy RemoteSigned -File tests\Test-Quota.ps1
```

## About

Built with Codex and Claude Code. This is a personal project with limited support. It is not affiliated with or endorsed by Anthropic, OpenAI or Microsoft.

Released under the [MIT License](LICENSE).
