using System;
using System.Diagnostics;
using System.IO;
using System.Text.RegularExpressions;
using System.Windows.Forms;

// Opens a widget with no PowerShell window, and remembers that it is on.
// Usage: WidgetLauncher.exe CommandFeed.ps1
//        WidgetLauncher.exe SettingsWindow.ps1 "AI Usage"   The settings. The widget is optional.
//        WidgetLauncher.exe --open                          All widgets that are on, and the settings. The desktop icon.
//        WidgetLauncher.exe --saved                         All widgets that are on. Windows starts this.
internal static class WidgetLauncher
{
    [STAThread]
    private static int Main(string[] arguments)
    {
        try
        {
            string directory = AppDomain.CurrentDomain.BaseDirectory;
            if (arguments.Length == 1 && (arguments[0] == "--saved" || arguments[0] == "--open"))
            {
                // Widgets that are open can be hidden.
                WidgetWindow.Tell(WidgetWindow.Show);
                WidgetSettings settings = WidgetSettings.Load();
                foreach (string[] widget in WidgetSettings.Widgets)
                    if (!settings.Off.Contains(widget[0]) && WidgetWindow.Find(widget[0]) == IntPtr.Zero) Open(directory, widget[1], null);
                // A window that is open comes to the front, and keeps its page.
                if (arguments[0] == "--open" && !WidgetWindow.ShowSettings(-1)) Open(directory, "SettingsWindow.ps1", null);
            }
            else if (arguments.Length == 1 || arguments.Length == 2)
            {
                string[] widget = Array.Find(WidgetSettings.Widgets, delegate(string[] w) { return w[1] == arguments[0]; });
                if (widget != null) TurnOn(widget[0]);
                Open(directory, arguments[0], arguments.Length == 2 ? arguments[1] : null);
            }
            else throw new ArgumentException("Open the widgets from the Desktop Widgets icon.");

            // The tray icon controls the widgets. It closes by itself when one is already open.
            string tray = Path.Combine(directory, "WidgetTray.exe");
            if (File.Exists(tray)) using (Process process = Process.Start(tray)) { }
            return 0;
        }
        catch (Exception error)
        {
            MessageBox.Show(error.Message, "Could not open the widget", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }

    private static void Open(string directory, string name, string title)
    {
        if (!Regex.IsMatch(name, @"^\w+\.ps1$")) throw new ArgumentException("Open the widgets from the Desktop Widgets icon.");
        // Only a known title becomes part of the command line.
        if (title != null && !Array.Exists(WidgetSettings.Widgets, delegate(string[] w) { return w[0] == title; }))
            throw new ArgumentException("There is no widget with this name: " + title);
        string script = Path.Combine(directory, name);
        if (!File.Exists(script)) throw new FileNotFoundException("The widget script is missing: " + name);

        var start = new ProcessStartInfo
        {
            FileName = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe"),
            WorkingDirectory = directory,
            Arguments = "-NoProfile -STA -ExecutionPolicy RemoteSigned -File \"" + script + "\"" + (title == null ? "" : " \"" + title + "\""),
            UseShellExecute = false,
            CreateNoWindow = true
        };
        using (Process process = Process.Start(start)) { }
    }

    private static void TurnOn(string title)
    {
        try
        {
            if (WidgetSettings.Load().Off.Contains(title))
                WidgetSettings.Update(delegate(WidgetSettings s) { s.SetOn(title, true); });
        }
        // The widget must open even when this choice cannot be saved.
        catch (Exception error) { Trace.WriteLine("Widget: " + error.Message); }
    }
}
