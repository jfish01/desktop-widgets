DESKTOP WIDGETS FOR WINDOWS
===========================

Six small desktop widgets:

  AI Usage         How much of your Claude and Codex plan you have left
  Command Feed     Shell commands that Claude Code and Codex run
  Power Settings   Screen, sleep and lid settings for your current power plan
  Projects         Progress of each project, synced from a build tracker
  Quick Files      Six links that open a folder, file or web page
  Usage Monitor    CPU and memory use, with the top five apps


SETUP
-----
Only install this if you know and trust the person who sent it to you.

  1. Right-click the ZIP and choose Extract All.
  2. Open the extracted folder and double-click Install.cmd. Windows may warn
     you that the publisher is unknown, because the file is not signed.
  3. Choose whether the widgets open when Windows starts.
  4. Double-click the new Desktop Widgets icon on your desktop. It opens the
     widgets and the settings, where you turn each widget on or off.

The installer copies the widgets to a "Desktop Widgets" folder in your user
folder, removes the Windows download block from those copies, builds three small
programs from the source code, and adds one desktop icon. It does not need
administrator rights. You can delete the ZIP and the extracted folder afterwards.

If you have an older version, close its widgets before you install.

Would you rather have Claude Code do it? Use "Prompt for Claude Code.txt".


USING THE WIDGETS
-----------------
- The widgets sit on the desktop, behind your apps. They are not on the taskbar
  or in Alt+Tab. Press Windows+D to see them.
- To move or resize them, clear the Locked box on any widget. Drag a widget by
  its title, or drag the bottom right corner to resize all of them. Then select
  Locked again. The settings also have a slider for the size.
- Windows notifications can warn you about high Claude or Codex usage and about
  long commands. Change or turn them off on the General tab of the settings.
- Right-click a widget to change its settings or to turn any widget on or off.
  The settings also have themes and colors. Your choices stay after a restart.
- The icon near the clock hides, shows, locks, opens and closes the widgets,
  and opens the settings. Windows may put it behind the ^ arrow.
- The widgets keep one layout on your main screen. It does not depend on which
  other screens are connected.


WHAT YOU NEED
-------------
Windows 10 or 11.

AI Usage and Command Feed need one or both of these, installed and signed in:

  Claude   The Claude Code command-line program. AI Usage needs a paid Claude
           plan, and the copy inside the Claude desktop app does not count.
           Install guide: https://code.claude.com/docs/en/setup
  Codex    The Codex command-line program (Codex CLI), signed in with your
           ChatGPT account.

If you only have one of them, that side of AI Usage works and the other shows
"Usage unavailable".

Projects needs Claude Code and the address of a Build Tracker, which you enter in
its settings. See "How Projects works" in README.md.

Command Feed stays empty until you add its hooks to Claude Code or Codex. See
"Connect Command Feed" in README.md. Codex also asks you to approve the hooks.


GOOD TO KNOW
------------
- AI Usage shows your own account. It asks the Claude Code and Codex programs
  on your computer every 90 seconds. It does not read or store your passwords.
- Command Feed keeps the commands and part of their output in a log on your
  computer. It hides text that looks like a password or key, but it cannot
  recognize every secret, so treat the log as private.
- Projects asks Claude Code to read your tracker, once an hour unless you change
  it. Each time uses a little of your Claude usage. It never changes the tracker.
- Power Settings changes real Windows settings, but only when you choose Apply.
- In Quick Files, click an empty tile to add a link. Right-click a tile or choose
  Edit to change it. Your links stay on your computer.
- To stop the widgets from opening with Windows, right-click a widget, choose
  All settings, and turn off Start with Windows on the General tab.


IF SOMETHING GOES WRONG
-----------------------
"Windows has blocked these files"
    You opened the Start file before installing. Double-click Install.cmd, then
    use the Desktop Widgets icon.

AI Usage says "Usage unavailable" or "Stale"
    Point at that text to see the reason. Then open a terminal, run "claude"
    or "codex", and check that you are signed in.

A work computer will not run the widgets
    Your company may block scripts. Ask your IT team.


TO REMOVE
---------
1. If you connected Command Feed, remove its hooks from Claude Code and Codex.
2. Choose Close all in the menu of the icon near the clock.
3. Delete the Desktop Widgets icon from your desktop and from the shell:startup
   folder.
4. Delete these folders in your user folder:
     Desktop Widgets, .desktop-widgets, .command-feed
5. Delete the DesktopQuickFiles folder under %LOCALAPPDATA%. It holds your
   links. Older versions also left DesktopQuotaWidget, DesktopPowerWidget and
   DesktopUsageMonitor there.
