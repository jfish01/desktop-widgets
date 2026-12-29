using System;
using System.ComponentModel;
using System.Runtime.InteropServices;

public static class WidgetWindow
{
    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SetWindowPos(IntPtr window, IntPtr insertAfter,
        int x, int y, int width, int height, uint flags);

    public static void Move(IntPtr window, int x, int y)
    {
        const uint keepSize = 0x0001;
        const uint keepZOrder = 0x0004;
        const uint noActivate = 0x0010;
        if (!SetWindowPos(window, IntPtr.Zero, x, y, 0, 0, keepSize | keepZOrder | noActivate))
            throw new Win32Exception(Marshal.GetLastWin32Error());
    }
}
