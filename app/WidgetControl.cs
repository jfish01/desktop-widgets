using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Threading;

// What the tray icon, the right-click menu and the settings window can do with the widgets.
public static class WidgetControl
{
    // The folder with WidgetLauncher.exe. A widget runs inside PowerShell, so it sets its own folder here.
    public static string AppFolder = AppDomain.CurrentDomain.BaseDirectory;

    private static Mutex claim; // Kept until the program ends.

    // False when another program already shows this window. Two quick clicks start two programs before the first
    // window is there, so the second one waits for that window. It goes on when the first one ends without a window.
    public static bool Claim(string name, Func<bool> isOpen)
    {
        claim = new Mutex(false, WidgetSettings.Channel + ":" + name);
        for (int attempt = 0; attempt < 75; attempt++)
        {
            if (isOpen()) return false;
            try { if (claim.WaitOne(200)) return true; }
            catch (AbandonedMutexException) { return true; }
        }
        return false;
    }

    public static bool IsOpen(string title) { return WidgetWindow.Find(title) != IntPtr.Zero; }

    // The launcher also saves that the widget is on.
    public static void TurnOn(string title)
    {
        foreach (string[] widget in WidgetSettings.Widgets)
            if (widget[0] == title) Launch(widget[1]);
    }

    public static void TurnOff(string title)
    {
        IntPtr window = WidgetWindow.Find(title);
        // Close the widget even when its choice cannot be saved.
        try { WidgetSettings.Update(delegate(WidgetSettings s) { s.SetOn(title, false); }); }
        finally { if (window != IntPtr.Zero) WidgetWindow.Close(window); }
    }

    public static void Toggle(string title)
    {
        if (IsOpen(title)) TurnOff(title);
        else TurnOn(title);
    }

    // Opens the widgets that are on, or all of them when none is on.
    public static void OpenSaved()
    {
        List<string> off = WidgetSettings.Load().Off;
        bool none = off.Count >= WidgetSettings.Widgets.Length;
        foreach (string[] widget in WidgetSettings.Widgets)
            if (!IsOpen(widget[0]) && (none || !off.Contains(widget[0]))) Launch(widget[1]);
    }

    public static void OpenAll()
    {
        foreach (string[] widget in WidgetSettings.Widgets)
            if (!IsOpen(widget[0])) Launch(widget[1]);
    }

    public static void SetLocked(bool locked)
    {
        WidgetSettings.Update(delegate(WidgetSettings s) { s.Locked = locked; });
        WidgetWindow.Tell(WidgetWindow.Refresh);
    }

    // The title chooses the widget that the window shows first. It can be null.
    public static void OpenSettings(string title)
    {
        Launch("SettingsWindow.ps1" + (title == null ? "" : " \"" + title + "\""));
    }

    private static void Launch(string arguments)
    {
        using (Process.Start(Path.Combine(AppFolder, "WidgetLauncher.exe"), arguments)) { }
    }
}
