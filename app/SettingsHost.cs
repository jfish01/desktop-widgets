using System;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;

// What the settings window needs from Windows: one window at a time, its own taskbar icon and a title bar in the color of the theme.
public sealed class SettingsHost
{
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    private static extern int SetCurrentProcessExplicitAppUserModelID(string id);
    [DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr window, int attribute, ref int value, int size);

    private readonly Window window;
    private IntPtr handle;
    private bool dark = true;

    // Another program asks for the widget with this number in WidgetSettings.Widgets.
    public event Action<int> WidgetAsked;

    public SettingsHost(Window settingsWindow)
    {
        window = settingsWindow;
        // Without this, the taskbar shows the window as PowerShell.
        SetCurrentProcessExplicitAppUserModelID("DesktopWidgets.Settings");
        window.Icon = Draw();
        window.SourceInitialized += delegate
        {
            handle = new WindowInteropHelper(window).Handle;
            WidgetWindow.MarkSettings(handle);
            HwndSource.FromHwnd(handle).AddHook(OnMessage);
            SetDark(dark);
        };
    }

    public void SetDark(bool value)
    {
        dark = value;
        int number = dark ? 1 : 0;
        // Older versions of Windows do not know this. They keep the normal title bar.
        if (handle != IntPtr.Zero) DwmSetWindowAttribute(handle, 20, ref number, 4);
    }

    private IntPtr OnMessage(IntPtr target, int type, IntPtr first, IntPtr second, ref bool handled)
    {
        if (type != (int)WidgetWindow.Message) return IntPtr.Zero;
        handled = true;
        int widget = first.ToInt32();
        if (WidgetAsked != null && widget >= 0 && widget < WidgetSettings.Widgets.Length) WidgetAsked(widget);
        return IntPtr.Zero;
    }

    // The same four tiles as the icon near the clock.
    private static ImageSource Draw()
    {
        Brush green = new SolidColorBrush(Color.FromRgb(0xB8, 0xE8, 0x96)), blue = new SolidColorBrush(Color.FromRgb(0x9C, 0xD0, 0xF0));
        DrawingVisual visual = new DrawingVisual();
        using (DrawingContext canvas = visual.RenderOpen())
        {
            canvas.DrawRectangle(green, null, new Rect(2, 4, 13, 11));
            canvas.DrawRectangle(blue, null, new Rect(17, 4, 13, 11));
            canvas.DrawRectangle(blue, null, new Rect(2, 17, 13, 11));
            canvas.DrawRectangle(green, null, new Rect(17, 17, 13, 11));
        }
        RenderTargetBitmap picture = new RenderTargetBitmap(32, 32, 96, 96, PixelFormats.Pbgra32);
        picture.Render(visual);
        return picture;
    }
}
