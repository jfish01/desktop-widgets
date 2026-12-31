using System;
using System.Diagnostics;
using System.IO;
using System.Text.RegularExpressions;
using System.Windows.Forms;

// Opens a widget with no PowerShell window. Usage: WidgetLauncher.exe CommandFeed.ps1
internal static class WidgetLauncher
{
    [STAThread]
    private static int Main(string[] arguments)
    {
        try
        {
            string name = arguments.Length == 1 ? arguments[0] : "";
            if (!Regex.IsMatch(name, @"^\w+\.ps1$")) throw new ArgumentException("Open a widget from its desktop shortcut.");
            string directory = AppDomain.CurrentDomain.BaseDirectory;
            string script = Path.Combine(directory, name);
            if (!File.Exists(script)) throw new FileNotFoundException("The widget script is missing: " + name);

            var start = new ProcessStartInfo
            {
                FileName = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe"),
                WorkingDirectory = directory,
                Arguments = "-NoProfile -STA -ExecutionPolicy RemoteSigned -File \"" + script + "\"",
                UseShellExecute = false,
                CreateNoWindow = true
            };
            using (Process process = Process.Start(start)) { }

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
}
