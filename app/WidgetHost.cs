using System;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Threading;

// Makes a WPF window behave as a desktop widget with the shared settings.
// The window needs a WidgetScale transform, a DragArea, a LockWidget check box and a ResizeGrip. A CloseButton turns the widget off.
public sealed class WidgetHost
{
    [StructLayout(LayoutKind.Sequential)]
    private struct WindowPosition { public IntPtr Window, InsertAfter; public int X, Y, Width, Height; public uint Flags; }

    private delegate void EventCallback(IntPtr hook, uint type, IntPtr window, int item, int child, uint thread, uint time);

    [DllImport("user32.dll")]
    private static extern IntPtr SetWinEventHook(uint first, uint last, IntPtr module, EventCallback callback, uint process, uint thread, uint flags);
    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool UnhookWinEvent(IntPtr hook);

    private readonly Window window;
    private readonly ScaleTransform scale;
    private readonly FrameworkElement dragArea;
    private readonly CheckBox lockBox;
    private readonly Thumb grip;
    private readonly DispatcherTimer timer = new DispatcherTimer();
    private readonly DispatcherTimer soon = new DispatcherTimer();
    private readonly EventCallback callback; // Kept here, or Windows would call a deleted delegate.
    private WidgetSettings settings = new WidgetSettings();
    private string look, lastText; // To see what changed.

    public WidgetSettings Settings { get { return settings; } }

    // The settings are different, for example the theme or an option of this widget.
    public event EventHandler Changed;
    private IntPtr handle, hook;
    private uint message;
    private bool placing;   // This program moves the window.
    private bool dragging;  // The user moves or resizes the window.
    private int checksLeft;
    private double correction = 1;
    private int[] startMouse;
    private int startWidth, newWidth;

    public WidgetHost(Window widget)
    {
        window = widget;
        scale = (ScaleTransform)window.FindName("WidgetScale");
        dragArea = (FrameworkElement)window.FindName("DragArea");
        lockBox = (CheckBox)window.FindName("LockWidget");
        grip = (Thumb)window.FindName("ResizeGrip");
        callback = delegate { CheckSoon(); };

        window.SizeToContent = SizeToContent.Manual;
        window.WindowStartupLocation = WindowStartupLocation.Manual;
        window.ShowInTaskbar = false;
        window.ShowActivated = false;
        window.Topmost = false;

        dragArea.MouseLeftButtonDown += delegate(object sender, MouseButtonEventArgs e) { Try(delegate { Drag(e); }); };
        lockBox.Click += delegate { Try(ToggleLock); };
        grip.DragStarted += delegate { Try(StartResize); };
        grip.DragDelta += delegate { Try(ContinueResize); };
        grip.DragCompleted += delegate { Try(EndResize); };
        Button close = window.FindName("CloseButton") as Button;
        if (close != null) close.Click += delegate
        {
            Try(delegate { WidgetControl.TurnOff(window.Title); });
            window.Close();
        };
        WidgetMenu.Attach(window);
        // The colors must be there before the window is drawn.
        ShowLook();
        Try(delegate { settings = WidgetSettings.Load(); });
        ShowLook();
        timer.Interval = TimeSpan.FromSeconds(1);
        timer.Tick += delegate { Try(Apply); };
        soon.Interval = TimeSpan.FromMilliseconds(80);
        soon.Tick += delegate
        {
            if (--checksLeft <= 0) soon.Stop();
            Try(KeepOnDesktop);
        };
        window.SourceInitialized += delegate { Try(Start); };
        window.ContentRendered += delegate { Try(Apply); };
        window.Closed += delegate
        {
            timer.Stop();
            soon.Stop();
            if (hook != IntPtr.Zero) UnhookWinEvent(hook);
        };
    }

    // An error in an event would close the whole widget. The next check tries again.
    private static void Try(Action action)
    {
        try { action(); }
        catch (Exception error) { System.Diagnostics.Trace.WriteLine("Widget: " + error.Message); }
    }

    private void Start()
    {
        handle = new WindowInteropHelper(window).Handle;
        message = WidgetWindow.Message;
        HwndSource.FromHwnd(handle).AddHook(OnMessage);
        WidgetWindow.Mark(handle);
        // Any change of the active window, which includes "Show desktop".
        hook = SetWinEventHook(3, 3, IntPtr.Zero, callback, 0, 0, 0);
        timer.Start();
        Apply();
    }

    private void CheckSoon()
    {
        checksLeft = 8;
        soon.Start();
    }

    private void KeepOnDesktop()
    {
        if (dragging || !WidgetWindow.IsShown(handle)) return;
        placing = true;
        try { WidgetWindow.KeepOnDesktop(handle); }
        finally { placing = false; }
    }

    // Puts the widget at its saved place and size. Runs every second, so it also repairs what Windows changed during sleep.
    public void Apply()
    {
        if (dragging || handle == IntPtr.Zero) return;
        settings = WidgetSettings.Load();
        ShowLock();
        ShowLook();
        ShowChange();
        settings.Fit(WidgetWindow.MainArea());
        KeepOnDesktop();
        int[] place;
        if (!settings.Places.TryGetValue(window.Title, out place)) return;
        placing = true;
        try
        {
            SetWidth(settings.Width);
            int[] now = WidgetWindow.Bounds(handle);
            if (now[0] != place[0] || now[1] != place[1]) WidgetWindow.Move(handle, place[0], place[1]);
        }
        finally { placing = false; }
    }

    private void ShowLook()
    {
        string now = settings.Theme + "|" + settings.AccentOf(window.Title) + "|" + settings.Opacity;
        if (now != look)
        {
            WidgetTheme.Apply(window.Resources, settings.Theme, settings.AccentOf(window.Title), settings.Opacity);
            look = now;
        }
    }

    private void ShowChange()
    {
        string text = settings.ToText();
        if (text == lastText) return;
        lastText = text;
        // An error in the widget must not stop the placing of the window.
        if (Changed != null) Try(delegate { Changed(this, EventArgs.Empty); });
    }

    private void SetWidth(int pixels)
    {
        for (int attempt = 0; attempt < 2; attempt++)
        {
            double dpi = HwndSource.FromHwnd(handle).CompositionTarget.TransformToDevice.M11;
            double factor = pixels / dpi / correction / WidgetSettings.DesignWidth;
            if (Math.Abs(scale.ScaleX - factor) > 0.0001 || Math.Abs(window.Height - WidgetSettings.DesignHeight * factor) > 0.01)
            {
                scale.ScaleX = scale.ScaleY = factor;
                window.Width = WidgetSettings.DesignWidth * factor;
                window.Height = WidgetSettings.DesignHeight * factor;
                window.UpdateLayout();
            }
            // Windows can stretch the window after the screen scaling changes. Measure, and correct for that.
            double stretch = (double)WidgetWindow.Bounds(handle)[2] / pixels;
            if (Math.Abs(stretch - 1) < 0.01) return;
            correction *= stretch;
        }
    }

    private void ShowLock()
    {
        lockBox.IsChecked = settings.Locked;
        grip.Visibility = settings.Locked ? Visibility.Collapsed : Visibility.Visible;
        dragArea.Cursor = settings.Locked ? null : Cursors.SizeAll;
    }

    private void ToggleLock()
    {
        bool locked = lockBox.IsChecked == true;
        WidgetControl.SetLocked(locked);
    }

    private void Drag(MouseButtonEventArgs e)
    {
        if (settings.Locked || e.ButtonState != MouseButtonState.Pressed) return;
        dragging = true;
        try { window.DragMove(); }
        finally { dragging = false; }
        SaveHere();
    }

    // Saves the present place, for example after a drag.
    public void SaveHere()
    {
        int[] now = WidgetWindow.Bounds(handle), area = WidgetWindow.MainArea();
        WidgetSettings.Update(delegate(WidgetSettings s)
        {
            s.Fit(area);
            int[] place = s.SnapTo(window.Title, now[0], now[1]);
            s.Place(window.Title, place[0], place[1], area);
        });
        WidgetWindow.Tell(WidgetWindow.Refresh);
    }

    private void StartResize()
    {
        if (settings.Locked) return;
        dragging = true;
        startMouse = WidgetWindow.Mouse();
        startWidth = newWidth = WidgetWindow.Bounds(handle)[2];
    }

    private void ContinueResize()
    {
        if (!dragging) return;
        // Project the mouse movement onto the window's diagonal to keep its proportions.
        const double aspect = WidgetSettings.DesignHeight / WidgetSettings.DesignWidth;
        int[] mouse = WidgetWindow.Mouse(), area = WidgetWindow.MainArea();
        double change = (mouse[0] - startMouse[0] + aspect * (mouse[1] - startMouse[1])) / (1 + aspect * aspect);
        // The largest size at which all widgets still fit.
        WidgetSettings trial = WidgetSettings.Load();
        trial.Fit(area);
        trial.Resize(startWidth + (int)change, area);
        newWidth = trial.Width;
        placing = true;
        try { SetWidth(newWidth); }
        finally { placing = false; }
    }

    private void EndResize()
    {
        if (!dragging) return;
        dragging = false;
        if (newWidth != startWidth) ResizeAll(newWidth);
    }

    public static void ResizeAll(int width)
    {
        int[] area = WidgetWindow.MainArea();
        WidgetSettings.Update(delegate(WidgetSettings s) { s.Fit(area); s.Resize(width, area); });
        WidgetWindow.Tell(WidgetWindow.Refresh);
    }

    // For the size slider. All steps start from the layout before the first step, so the places do not drift.
    public sealed class Sizer
    {
        private WidgetSettings start;
        private string last;

        public static int Largest()
        {
            int[] area = WidgetWindow.MainArea();
            WidgetSettings trial = WidgetSettings.Load();
            trial.Fit(area);
            trial.Resize(int.MaxValue, area);
            return trial.Width;
        }

        public void Set(int width)
        {
            int[] area = WidgetWindow.MainArea();
            WidgetSettings.Update(delegate(WidgetSettings s)
            {
                s.Fit(area);
                if (start == null || Layout(s) != last)
                {
                    // Another program changed the layout since the last step.
                    start = WidgetSettings.Load();
                    start.Fit(area);
                }
                s.Width = start.Width;
                foreach (string name in start.Places.Keys) s.Places[name] = (int[])start.Places[name].Clone();
                if (width != start.Width) s.Resize(width, area);
                last = Layout(s);
            });
            WidgetWindow.Tell(WidgetWindow.Refresh);
        }

        private static string Layout(WidgetSettings s)
        {
            string text = s.Width.ToString();
            foreach (string name in s.Places.Keys) text += "|" + name + s.Places[name][0] + "," + s.Places[name][1];
            return text;
        }
    }

    private IntPtr OnMessage(IntPtr target, int type, IntPtr first, IntPtr second, ref bool handled)
    {
        const int positionChanging = 0x46, displayChange = 0x7E;
        const uint noMove = 0x2, noZOrder = 0x4;
        if (type == positionChanging && !placing)
        {
            // Only this program and the user move a widget. A click does not raise it, and Windows does not shift it.
            WindowPosition position = (WindowPosition)Marshal.PtrToStructure(second, typeof(WindowPosition));
            position.Flags |= dragging ? noZOrder : noZOrder | noMove;
            Marshal.StructureToPtr(position, second, false);
        }
        else if (type == displayChange) window.Dispatcher.BeginInvoke(new Action(delegate { Try(Apply); }));
        else if (type == (int)message)
        {
            handled = true;
            int request = first.ToInt32();
            window.Dispatcher.BeginInvoke(new Action(delegate
            {
                Try(delegate
                {
                    if (request != WidgetWindow.Refresh) WidgetWindow.SetShown(handle, request == WidgetWindow.Show);
                    Apply();
                });
            }));
        }
        return IntPtr.Zero;
    }
}
