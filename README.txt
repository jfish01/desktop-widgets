DESKTOP WIDGETS FOR WINDOWS
===========================

Four small floating widgets:

  AI Usage         How much of your Claude and Codex plan you have left
  Power Settings   Screen, sleep and lid settings for your current power plan
  Quick Files      Six links that open a folder, file or web page
  Usage Monitor    CPU and memory use, with the top five apps


SETUP
-----
Only install this if you know and trust the person who sent it to you.

  1. Right-click the ZIP and choose Extract All.
  2. Open the extracted folder and double-click Install.cmd. Windows may warn
     you that the publisher is unknown, because the file is not signed.
  3. Open the widgets from the new shortcuts on your desktop.

The installer copies the widgets to a "Desktop Widgets" folder in your user
folder, removes the Windows download block from those copies, and adds four
desktop shortcuts. It does not need administrator rights. You can delete the ZIP
and the extracted folder afterwards.

Would you rather have Claude Code do it? Use "Prompt for Claude Code.txt".

You can drag a widget by its title, resize it from the bottom right corner,
and close it with the X. It remembers its position and size. If you connect or
disconnect screens, it goes back to the place you chose for those screens.


WHAT YOU NEED
-------------
Windows 10 or 11.

AI Usage also needs one or both of these, installed and signed in:

  Claude   The Claude Code command-line program, signed in with a paid
           Claude plan. The copy inside the Claude desktop app does not count.
           Install guide: https://code.claude.com/docs/en/setup
  Codex    The Codex command-line program (Codex CLI), signed in with your
           ChatGPT account.

If you only have one of them, that side works and the other shows
"Usage unavailable".


GOOD TO KNOW
------------
- AI Usage shows your own account. It asks the Claude Code and Codex programs
  on your computer every 90 seconds. It does not read or store your passwords.
- Power Settings changes real Windows settings, but only when you choose Apply.
- In Quick Files, click an empty tile to add a link. Right-click a tile or choose
  Edit to change it. Your links stay on your computer.
- Only dragging sets a new place for a widget. If something else moves it, it
  goes back.
- The widgets do not start with Windows. To do that, press Windows+R, type
  shell:startup, and copy the desktop shortcut into that folder.


IF SOMETHING GOES WRONG
-----------------------
"Windows has blocked these files"
    You opened a Start file before installing. Double-click Install.cmd, then
    use the desktop shortcuts.

AI Usage says "Usage unavailable" or "Stale"
    Point at that text to see the reason. Then open a terminal, run "claude"
    or "codex", and check that you are signed in.

A work computer will not run the widgets
    Your company may block scripts. Ask your IT team.


TO REMOVE
---------
Close the widgets, then delete the four desktop shortcuts and the
"Desktop Widgets" folder in your user folder. Saved positions and
links are in these folders under %LOCALAPPDATA%, which you can also delete:
  DesktopQuotaWidget, DesktopPowerWidget, DesktopQuickFiles, DesktopUsageMonitor
