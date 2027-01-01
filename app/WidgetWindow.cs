using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;

// Windows calls for the widgets and their tray menu.
// All coordinates here are real screen pixels, on every monitor and at every scaling.
public static class WidgetWindow
{
    public const int Refresh = 0, Hide = 1, Show = 2;

    [StructLayout(LayoutKind.Sequential)]
    private struct Rect { public int Left, Top, Right, Bottom; }

    [StructLayout(LayoutKind.Sequential)]
    private struct Point { public int X, Y; }

    [StructLayout(LayoutKind.Sequential)]
    private struct MonitorInfo { public int Size; public Rect Monitor, Work; public uint Flags; }

    private delegate bool WindowCallback(IntPtr window, IntPtr data);

    [DllImport("user32.dll")]
    private static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SetWindowPos(IntPtr window, IntPtr insertAfter, int x, int y, int width, int height, uint flags);
    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GetWindowRect(IntPtr window, out Rect area);
    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool IsIconic(IntPtr window);
    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool IsWindowVisible(IntPtr window);
    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool ShowWindow(IntPtr window, int command);
    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SetForegroundWindow(IntPtr window);
    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GetCursorPos(out Point point);
    [DllImport("user32.dll")]
    private static extern IntPtr MonitorFromPoint(Point point, uint flags);
    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GetMonitorInfo(IntPtr monitor, ref MonitorInfo info);
    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool EnumWindows(WindowCallback callback, IntPtr data);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string type, string title);
    [DllImport("user32.dll")]
    private static extern IntPtr GetWindow(IntPtr window, uint direction);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowText(IntPtr window, StringBuilder text, int length);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SetProp(IntPtr window, string name, IntPtr value);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr GetProp(IntPtr window, string name);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern uint RegisterWindowMessage(string name);
    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool PostMessage(IntPtr window, uint message, IntPtr first, IntPtr second);
    // 32-bit styles, so the plain version is correct in 64-bit programs too.
    [DllImport("user32.dll", EntryPoint = "GetWindowLongW")]
    private static extern int GetStyle(IntPtr window, int index);
    [DllImport("user32.dll", EntryPoint = "SetWindowLongW")]
    private static extern int SetStyle(IntPtr window, int index, int value);
    [DllImport("dwmapi.dll")]
    private static extern int DwmGetWindowAttribute(IntPtr window, int attribute, out int value, int size);

    private static T InPixels<T>(Func<T> action)
    {
        IntPtr previous = SetThreadDpiAwarenessContext(new IntPtr(-4)); // per monitor, version 2
        try { return action(); }
        finally { if (previous != IntPtr.Zero) SetThreadDpiAwarenessContext(previous); }
    }

    // Left, top, width and height.
    public static int[] Bounds(IntPtr window)
    {
        return InPixels(delegate
        {
            Rect r;
            if (!GetWindowRect(window, out r)) throw new Win32Exception(Marshal.GetLastWin32Error());
            return new[] { r.Left, r.Top, r.Right - r.Left, r.Bottom - r.Top };
        });
    }

    // Left, top, width and height of the main screen without the taskbar.
    public static int[] MainArea()
    {
        return InPixels(delegate
        {
            MonitorInfo info = new MonitorInfo();
            info.Size = Marshal.SizeOf(typeof(MonitorInfo));
            if (!GetMonitorInfo(MonitorFromPoint(new Point(), 1), ref info)) throw new Win32Exception(Marshal.GetLastWin32Error());
            Rect r = info.Work;
            return new[] { r.Left, r.Top, r.Right - r.Left, r.Bottom - r.Top };
        });
    }

    public static int[] Mouse()
    {
        return InPixels(delegate { Point p; GetCursorPos(out p); return new[] { p.X, p.Y }; });
    }

    private const uint NoSize = 0x1, NoMove = 0x2, NoZOrder = 0x4, NoActivate = 0x10;

    public static void Move(IntPtr window, int x, int y)
    {
        InPixels(delegate
        {
            if (!SetWindowPos(window, IntPtr.Zero, x, y, 0, 0, NoSize | NoZOrder | NoActivate))
                throw new Win32Exception(Marshal.GetLastWin32Error());
            return true;
        });
    }

    public static uint Message { get { return RegisterWindowMessage(WidgetSettings.Channel); } }

    // Makes the window a widget: not in Alt+Tab, Task View or the taskbar.
    public static void Mark(IntPtr window)
    {
        const int extended = -20, toolWindow = 0x80, appWindow = 0x40000;
        SetStyle(window, extended, (GetStyle(window, extended) | toolWindow) & ~appWindow);
        SetProp(window, WidgetSettings.Channel, new IntPtr(1));
    }

    // The settings window is not a widget, so it has its own mark.
    private static string SettingsMark { get { return WidgetSettings.Channel + ":settings-window"; } }

    public static void MarkSettings(IntPtr window) { SetProp(window, SettingsMark, new IntPtr(1)); }

    // Brings the settings window to the front and shows one widget in it. False when the window is not open.
    public static bool ShowSettings(int widget)
    {
        IntPtr found = IntPtr.Zero;
        string mark = SettingsMark;
        EnumWindows(delegate(IntPtr window, IntPtr data)
        {
            if (GetProp(window, mark) == IntPtr.Zero) return true;
            found = window;
            return false;
        }, IntPtr.Zero);
        if (found == IntPtr.Zero) return false;
        PostMessage(found, Message, new IntPtr(widget), IntPtr.Zero);
        if (IsIconic(found)) ShowWindow(found, 9);
        SetForegroundWindow(found);
        return true;
    }

    public static string Title(IntPtr window)
    {
        StringBuilder text = new StringBuilder(200);
        GetWindowText(window, text, text.Capacity);
        return text.ToString();
    }

    public static List<IntPtr> All()
    {
        List<IntPtr> found = new List<IntPtr>();
        string channel = WidgetSettings.Channel;
        EnumWindows(delegate(IntPtr window, IntPtr data)
        {
            if (GetProp(window, channel) != IntPtr.Zero) found.Add(window);
            return true;
        }, IntPtr.Zero);
        return found;
    }

    public static IntPtr Find(string title)
    {
        return All().Find(delegate(IntPtr window) { return Title(window) == title; });
    }

    public static bool IsShown(IntPtr window) { return IsWindowVisible(window); }

    public static void Tell(int request)
    {
        foreach (IntPtr window in All()) PostMessage(window, Message, new IntPtr(request), IntPtr.Zero);
    }

    public static void Close(IntPtr window) { PostMessage(window, 0x0010, IntPtr.Zero, IntPtr.Zero); }

    public static void SetShown(IntPtr window, bool shown) { ShowWindow(window, shown ? 4 : 0); }

    // The window with the desktop icons. Windows raises it above everything for "Show desktop".
    public static IntPtr Desktop()
    {
        IntPtr found = IntPtr.Zero;
        EnumWindows(delegate(IntPtr window, IntPtr data)
        {
            if (FindWindowEx(window, IntPtr.Zero, "SHELLDLL_DefView", null) == IntPtr.Zero) return true;
            found = window;
            return false;
        }, IntPtr.Zero);
        return found;
    }

    // Keeps the window just above the desktop: behind every app, but still visible after "Show desktop".
    public static void KeepOnDesktop(IntPtr window)
    {
        const uint next = 2, previous = 3;
        if (IsIconic(window)) ShowWindow(window, 4);
        IntPtr desktop = Desktop();
        if (desktop == IntPtr.Zero) return;

        string channel = WidgetSettings.Channel;
        bool appBelow = false;
        IntPtr below = GetWindow(window, next);
        while (below != IntPtr.Zero && below != desktop)
        {
            if (!appBelow && IsWindowVisible(below) && !IsIconic(below) && GetProp(below, channel) == IntPtr.Zero && !IsCloaked(below))
                appBelow = true;
            below = GetWindow(below, next);
        }
        const uint flags = NoSize | NoMove | NoActivate;
        if (below == IntPtr.Zero) SetWindowPos(window, GetWindow(desktop, previous), 0, 0, 0, 0, flags); // No window above it means the top.
        else if (appBelow) SetWindowPos(window, new IntPtr(1), 0, 0, 0, 0, flags);
    }

    // Windows on another virtual desktop count as visible but are cloaked.
    private static bool IsCloaked(IntPtr window)
    {
        int cloaked;
        return DwmGetWindowAttribute(window, 14, out cloaked, 4) == 0 && cloaked != 0;
    }
}
