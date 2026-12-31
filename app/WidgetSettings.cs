using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;
using System.Threading;

// The one set of settings that all widgets share: one size, one lock and one place for each widget.
// Places and sizes are real screen pixels, measured from the top left of the main screen.
// They do not depend on the other screens, so docking and undocking cannot change them.
public sealed class WidgetSettings
{
    // The size of every widget before scaling. The proportions are always the same.
    public const double DesignWidth = 450, DesignHeight = 273;
    public const int DefaultWidth = 422, SmallestWidth = 338;

    // Title and script of each widget, in menu order.
    public static readonly string[][] Widgets =
    {
        new[] { "Usage Monitor", "UsageMonitor.ps1" },
        new[] { "Command Feed", "CommandFeed.ps1" },
        new[] { "Power settings", "PowerWidget.ps1" },
        new[] { "AI Usage", "QuotaWidget.ps1" },
        new[] { "Quick Files", "QuickFiles.ps1" }
    };

    public int Width = DefaultWidth;
    public bool Locked = true;
    public readonly SortedDictionary<string, int[]> Places = new SortedDictionary<string, int[]>(StringComparer.Ordinal);

    public WidgetSettings()
    {
        Places["Usage Monitor"] = new[] { 982, 8 };
        Places["Command Feed"] = new[] { 982, 276 };
        Places["Power settings"] = new[] { 1428, 8 };
        Places["AI Usage"] = new[] { 1428, 276 };
        Places["Quick Files"] = new[] { 1428, 544 };
    }

    public int Height { get { return HeightFor(Width); } }
    public static int HeightFor(int width) { return (int)Math.Round(width * DesignHeight / DesignWidth); }

    // Not in AppData: Windows can give a packaged app, such as the Claude app, a private copy of new AppData folders.
    // The variable lets tests use their own settings and leave the open widgets alone.
    public static string Folder
    {
        get
        {
            string test = Environment.GetEnvironmentVariable("DESKTOP_WIDGETS_FOLDER");
            return string.IsNullOrEmpty(test)
                ? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".desktop-widgets")
                : test;
        }
    }

    public static string FilePath { get { return Path.Combine(Folder, "settings.txt"); } }

    // Marks what belongs together: widgets with the same settings folder.
    public static string Channel { get { return "DesktopWidgets:" + Folder.ToLowerInvariant().Replace('\\', '/'); } }

    // A missing file or an unreadable line gives the default value.
    public static WidgetSettings Load()
    {
        WidgetSettings settings = new WidgetSettings();
        string[] lines;
        try { lines = File.ReadAllLines(FilePath); }
        catch (FileNotFoundException) { return settings; }
        catch (DirectoryNotFoundException) { return settings; }

        foreach (string line in lines)
        {
            int split = line.IndexOf('=');
            if (split < 1) continue;
            string name = line.Substring(0, split).Trim(), value = line.Substring(split + 1).Trim();
            int number, second;
            if (name == "Width")
            {
                if (Number(value, out number) && number >= SmallestWidth && number <= 4000) settings.Width = number;
            }
            else if (name == "Locked") settings.Locked = value != "no";
            else
            {
                string[] parts = value.Split(',');
                if (parts.Length == 2 && Number(parts[0], out number) && Number(parts[1], out second))
                    settings.Places[name] = new[] { number, second };
            }
        }
        return settings;
    }

    private static bool Number(string text, out int value)
    {
        return int.TryParse(text, NumberStyles.Integer, CultureInfo.InvariantCulture, out value) && Math.Abs((long)value) < 100000;
    }

    // Reads, changes and writes as one step, because each widget is its own program.
    public static void Update(Action<WidgetSettings> change)
    {
        using (Mutex mutex = new Mutex(false, Channel + ":settings"))
        {
            bool owned;
            try { owned = mutex.WaitOne(3000); }
            catch (AbandonedMutexException) { owned = true; }
            if (!owned) throw new TimeoutException("The widget settings are in use.");
            string temporary = null;
            try
            {
                WidgetSettings settings = Load();
                change(settings);
                StringBuilder text = new StringBuilder();
                text.AppendLine("Width=" + settings.Width.ToString(CultureInfo.InvariantCulture));
                text.AppendLine("Locked=" + (settings.Locked ? "yes" : "no"));
                foreach (KeyValuePair<string, int[]> place in settings.Places)
                    text.AppendLine(string.Format(CultureInfo.InvariantCulture, "{0}={1},{2}", place.Key, place.Value[0], place.Value[1]));
                Directory.CreateDirectory(Folder);
                temporary = Path.Combine(Folder, Guid.NewGuid() + ".tmp");
                File.WriteAllText(temporary, text.ToString());
                if (File.Exists(FilePath)) File.Replace(temporary, FilePath, null);
                else File.Move(temporary, FilePath);
            }
            finally
            {
                if (temporary != null && File.Exists(temporary)) File.Delete(temporary);
                mutex.ReleaseMutex();
            }
        }
    }

    // Left, top, right and bottom of all widgets together.
    private int[] Extent()
    {
        int[] e = { int.MaxValue, int.MaxValue, int.MinValue, int.MinValue };
        foreach (int[] p in Places.Values)
        {
            e[0] = Math.Min(e[0], p[0]);
            e[1] = Math.Min(e[1], p[1]);
            e[2] = Math.Max(e[2], p[0] + Width);
            e[3] = Math.Max(e[3], p[1] + Height);
        }
        return e;
    }

    // Makes the whole layout larger or smaller, spaces included, so widgets do not overlap. The area is left, top, width, height.
    public void Resize(int width, int[] area)
    {
        int[] e = Extent();
        double largest = Width * Math.Min((double)area[2] / (e[2] - e[0]), (double)area[3] / (e[3] - e[1]));
        double target = Math.Min(Math.Max(width, SmallestWidth), largest);
        double factor = target / Width;
        foreach (int[] p in Places.Values)
        {
            p[0] = e[0] + (int)Math.Round((p[0] - e[0]) * factor);
            p[1] = e[1] + (int)Math.Round((p[1] - e[1]) * factor);
        }
        Width = (int)Math.Floor(target);
        MoveInto(area);
    }

    // For a main screen that is too small for the saved layout. The result is used but not saved.
    public void Fit(int[] area)
    {
        int[] e = Extent();
        if (e[2] - e[0] > area[2] || e[3] - e[1] > area[3])
        {
            double factor = Math.Min((double)area[2] / (e[2] - e[0]), (double)area[3] / (e[3] - e[1]));
            foreach (int[] p in Places.Values)
            {
                p[0] = e[0] + (int)Math.Floor((p[0] - e[0]) * factor);
                p[1] = e[1] + (int)Math.Floor((p[1] - e[1]) * factor);
            }
            Width = (int)Math.Floor(Width * factor);
        }
        MoveInto(area);
    }

    private void MoveInto(int[] area)
    {
        int[] e = Extent();
        int x = Math.Max(area[0] - e[0], Math.Min(0, area[0] + area[2] - e[2]));
        int y = Math.Max(area[1] - e[1], Math.Min(0, area[1] + area[3] - e[3]));
        foreach (int[] p in Places.Values) { p[0] += x; p[1] += y; }
    }

    // Keeps one widget on the main screen after a drag.
    public void Place(string name, int x, int y, int[] area)
    {
        Places[name] = new[]
        {
            Math.Max(area[0], Math.Min(x, area[0] + area[2] - Width)),
            Math.Max(area[1], Math.Min(y, area[1] + area[3] - Height))
        };
    }
}
