using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;

// All coordinates here are real screen pixels, on every monitor and at every scaling.
public static class WidgetWindow
{
    [StructLayout(LayoutKind.Sequential)]
    private struct Rect { public int Left, Top, Right, Bottom; }

    [StructLayout(LayoutKind.Sequential)]
    private struct Point { public int X, Y; }

    [StructLayout(LayoutKind.Sequential)]
    private struct MonitorInfo { public int Size; public Rect Monitor, Work; public uint Flags; }

    private delegate bool MonitorCallback(IntPtr monitor, IntPtr context, IntPtr area, IntPtr data);

    [DllImport("user32.dll")]
    private static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SetWindowPos(IntPtr window, IntPtr insertAfter,
        int x, int y, int width, int height, uint flags);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GetWindowRect(IntPtr window, out Rect area);

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool IsIconic(IntPtr window);

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool EnumDisplayMonitors(IntPtr context, IntPtr clip, MonitorCallback callback, IntPtr data);

    [DllImport("user32.dll")]
    private static extern IntPtr MonitorFromPoint(Point point, uint flags);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GetMonitorInfo(IntPtr monitor, ref MonitorInfo info);

    private static T InPixels<T>(Func<T> action)
    {
        IntPtr previous = SetThreadDpiAwarenessContext(new IntPtr(-4)); // per monitor, version 2
        try { return action(); }
        finally { if (previous != IntPtr.Zero) SetThreadDpiAwarenessContext(previous); }
    }

    private static MonitorInfo Describe(IntPtr monitor)
    {
        MonitorInfo info = new MonitorInfo();
        info.Size = Marshal.SizeOf(typeof(MonitorInfo));
        if (!GetMonitorInfo(monitor, ref info)) throw new Win32Exception(Marshal.GetLastWin32Error());
        return info;
    }

    // Names the connected screens by place and size, for example "0,0,1920,1080 1920,0,1920,1080".
    public static string Setup()
    {
        return InPixels(delegate
        {
            List<string> screens = new List<string>();
            EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, delegate(IntPtr monitor, IntPtr context, IntPtr area, IntPtr data)
            {
                Rect r = Describe(monitor).Monitor;
                screens.Add(r.Left + "," + r.Top + "," + (r.Right - r.Left) + "," + (r.Bottom - r.Top));
                return true;
            }, IntPtr.Zero);
            screens.Sort(StringComparer.Ordinal);
            return string.Join(" ", screens.ToArray());
        });
    }

    // Left, top, width and height. Null while the window is minimized, because it has no real position then.
    public static int[] Bounds(IntPtr window)
    {
        if (IsIconic(window)) return null;
        return InPixels(delegate
        {
            Rect r;
            if (!GetWindowRect(window, out r)) throw new Win32Exception(Marshal.GetLastWin32Error());
            return new int[] { r.Left, r.Top, r.Right - r.Left, r.Bottom - r.Top };
        });
    }

    // Left, top, width and height of the free area on the screen nearest to a point.
    public static int[] WorkArea(int x, int y)
    {
        return InPixels(delegate
        {
            Point point = new Point();
            point.X = x;
            point.Y = y;
            Rect r = Describe(MonitorFromPoint(point, 2)).Work;
            return new int[] { r.Left, r.Top, r.Right - r.Left, r.Bottom - r.Top };
        });
    }

    public static void Move(IntPtr window, int x, int y)
    {
        const uint keepSize = 0x0001;
        const uint keepZOrder = 0x0004;
        const uint noActivate = 0x0010;
        InPixels(delegate
        {
            if (!SetWindowPos(window, IntPtr.Zero, x, y, 0, 0, keepSize | keepZOrder | noActivate))
                throw new Win32Exception(Marshal.GetLastWin32Error());
            return true;
        });
    }
}
