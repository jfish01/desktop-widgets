using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

// The icon near the clock that controls all widgets, because they are not in Alt+Tab or on the taskbar.
internal static class WidgetTray
{
    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SetProcessDPIAware();

    private static NotifyIcon icon;

    [STAThread]
    private static void Main()
    {
        bool first;
        using (Mutex mutex = new Mutex(true, WidgetSettings.Channel + ":tray", out first))
        {
            if (!first) return;
            SetProcessDPIAware();
            Application.EnableVisualStyles();
            ContextMenuStrip menu = new ContextMenuStrip();
            menu.Opening += delegate(object sender, System.ComponentModel.CancelEventArgs e) { Fill(menu); e.Cancel = false; };
            using (icon = new NotifyIcon())
            {
                icon.Icon = Draw();
                icon.Text = "Desktop widgets";
                icon.ContextMenuStrip = menu;
                icon.MouseUp += delegate(object sender, MouseEventArgs e)
                {
                    // The left button opens the same menu. This method also closes the menu after a click elsewhere.
                    if (e.Button == MouseButtons.Left)
                        typeof(NotifyIcon).GetMethod("ShowContextMenu", BindingFlags.Instance | BindingFlags.NonPublic).Invoke(icon, null);
                };
                icon.Visible = true;
                Application.Run();
                icon.Visible = false;
            }
        }
    }

    private static void Fill(ContextMenuStrip menu)
    {
        menu.Items.Clear();
        bool shown = WidgetWindow.All().Exists(WidgetWindow.IsShown);
        Add(menu, shown ? "Hide widgets" : "Show widgets", false, delegate
        {
            if (shown) WidgetWindow.Tell(WidgetWindow.Hide);
            else if (WidgetWindow.All().Count > 0) WidgetWindow.Tell(WidgetWindow.Show);
            else OpenAll();
        });
        bool locked = WidgetSettings.Load().Locked;
        Add(menu, "Lock place and size", locked, delegate
        {
            WidgetSettings.Update(delegate(WidgetSettings s) { s.Locked = !locked; });
            WidgetWindow.Tell(WidgetWindow.Refresh);
        });
        menu.Items.Add(new ToolStripSeparator());
        foreach (string[] entry in WidgetSettings.Widgets)
        {
            string[] widget = entry;
            IntPtr window = WidgetWindow.Find(widget[0]);
            Add(menu, widget[0], window != IntPtr.Zero, delegate
            {
                if (window != IntPtr.Zero) WidgetWindow.Close(window);
                else Open(widget[1]);
            });
        }
        menu.Items.Add(new ToolStripSeparator());
        Add(menu, "Open all", false, OpenAll);
        Add(menu, "Close all", false, delegate
        {
            foreach (IntPtr window in WidgetWindow.All()) WidgetWindow.Close(window);
            Application.Exit();
        });
    }

    private static void Add(ContextMenuStrip menu, string text, bool ticked, Action action)
    {
        ToolStripMenuItem item = new ToolStripMenuItem(text);
        item.Checked = ticked;
        item.Click += delegate
        {
            try { action(); }
            catch (Exception error) { MessageBox.Show(error.Message, "Desktop widgets", MessageBoxButtons.OK, MessageBoxIcon.Error); }
        };
        menu.Items.Add(item);
    }

    private static void OpenAll()
    {
        WidgetWindow.Tell(WidgetWindow.Show);
        foreach (string[] widget in WidgetSettings.Widgets)
            if (WidgetWindow.Find(widget[0]) == IntPtr.Zero) Open(widget[1]);
    }

    private static void Open(string script)
    {
        using (Process.Start(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "WidgetLauncher.exe"), script)) { }
    }

    // Four small tiles.
    private static Icon Draw()
    {
        using (Bitmap picture = new Bitmap(32, 32))
        using (Graphics canvas = Graphics.FromImage(picture))
        using (Brush green = new SolidBrush(Color.FromArgb(0xB8, 0xE8, 0x96)))
        using (Brush blue = new SolidBrush(Color.FromArgb(0x9C, 0xD0, 0xF0)))
        {
            canvas.FillRectangle(green, 2, 4, 13, 11);
            canvas.FillRectangle(blue, 17, 4, 13, 11);
            canvas.FillRectangle(blue, 2, 17, 13, 11);
            canvas.FillRectangle(green, 17, 17, 13, 11);
            return Icon.FromHandle(picture.GetHicon());
        }
    }
}
