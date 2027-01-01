using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

// The one set of settings that all widgets share: one size, one lock, one look and one place for each widget.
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
        new[] { "Quick Files", "QuickFiles.ps1" },
        new[] { NewWidget, "ProjectsWidget.ps1" }
    };
    // Settings files from before this widget have no place for it. Fit then looks for a free place.
    private const string NewWidget = "Projects";
    private bool placeMissing;

    public int Width = DefaultWidth;
    public bool Locked = true;
    // A dragged widget lines up with the widgets near it.
    public bool Snap = true;
    public const int SnapDistance = 16, SnapSpace = 12;

    // The look. WidgetTheme.cs knows the names and uses the first look for a name that it does not know.
    public const string SameAccent = "", OriginalAccent = "Original";
    public string Theme = "Graphite", Accent = OriginalAccent;
    public int Opacity = 100;
    public const int SmallestOpacity = 40;
    // Only widgets with their own accent color are in this list.
    public readonly SortedDictionary<string, string> Accents = new SortedDictionary<string, string>(StringComparer.Ordinal);

    // The widgets that the user turned off. They keep their place.
    public readonly List<string> Off = new List<string>();

    // Options of one widget.
    public static readonly int[] UpdateChoices = { 2, 5, 10 };
    public static readonly string[] QuotaChoices = { "Both", "Claude", "Codex" };
    public int UpdateSeconds = 2;
    public string QuotaShow = "Both";
    public static readonly int[] SyncChoices = { 15, 60, 240, 1440 };
    public int SyncMinutes = 60;
    public string TrackerUrl = "";

    // Windows notifications. The two percentages are for Claude and for Codex.
    public bool WarnOn = true, FinalOn = true, CommandOn = true;
    public int WarnPercent = 80, FinalPercent = 95, CommandMinutes = 5;
    public const int SmallestPercent = 50, LongestCommand = 60;

    // The size of the settings window.
    public const int WindowWidth = 400, WindowHeight = 600, SmallestWindowWidth = 340, SmallestWindowHeight = 380;
    public int[] Window = { WindowWidth, WindowHeight };

    public readonly SortedDictionary<string, int[]> Places = new SortedDictionary<string, int[]>(StringComparer.Ordinal);

    public WidgetSettings()
    {
        Places["Usage Monitor"] = new[] { 982, 8 };
        Places["Command Feed"] = new[] { 982, 276 };
        Places["Power settings"] = new[] { 1428, 8 };
        Places["AI Usage"] = new[] { 1428, 276 };
        Places["Quick Files"] = new[] { 1428, 544 };
        Places[NewWidget] = new[] { 982, 544 };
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

        settings.placeMissing = true;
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
            else if (name == "Snap") settings.Snap = value != "no";
            else if (name == "AlertWarn") settings.WarnOn = value != "no";
            else if (name == "AlertFinal") settings.FinalOn = value != "no";
            else if (name == "AlertCommand") settings.CommandOn = value != "no";
            else if (name == "AlertWarnPercent")
            {
                if (Number(value, out number) && number >= SmallestPercent && number < 100) settings.WarnPercent = number;
            }
            else if (name == "AlertFinalPercent")
            {
                if (Number(value, out number) && number > SmallestPercent && number <= 100) settings.FinalPercent = number;
            }
            else if (name == "AlertCommandMinutes")
            {
                if (Number(value, out number) && number >= 1 && number <= LongestCommand) settings.CommandMinutes = number;
            }
            else if (name == "SyncMinutes")
            {
                if (Number(value, out number) && Array.IndexOf(SyncChoices, number) >= 0) settings.SyncMinutes = number;
            }
            else if (name == "TrackerUrl") settings.TrackerUrl = value;
            else if (name == "SettingsWindow")
            {
                string[] parts = value.Split(',');
                if (parts.Length == 2 && Number(parts[0], out number) && Number(parts[1], out second) &&
                    number >= SmallestWindowWidth && second >= SmallestWindowHeight) settings.Window = new[] { number, second };
            }
            else if (name == "Theme") settings.Theme = value;
            else if (name == "Accent") settings.Accent = value;
            else if (name.StartsWith("Accent.", StringComparison.Ordinal)) settings.SetAccent(name.Substring(7), value);
            else if (name == "Opacity")
            {
                if (Number(value, out number) && number >= SmallestOpacity && number <= 100) settings.Opacity = number;
            }
            else if (name == "Off")
            {
                foreach (string[] widget in Widgets)
                    if (Array.IndexOf(value.Split('|'), widget[0]) >= 0) settings.SetOn(widget[0], false);
            }
            else if (name == "UpdateSeconds")
            {
                if (Number(value, out number) && Array.IndexOf(UpdateChoices, number) >= 0) settings.UpdateSeconds = number;
            }
            else if (name == "QuotaShow")
            {
                if (Array.IndexOf(QuotaChoices, value) >= 0) settings.QuotaShow = value;
            }
            else
            {
                string[] parts = value.Split(',');
                if (parts.Length == 2 && Number(parts[0], out number) && Number(parts[1], out second))
                {
                    settings.Places[name] = new[] { number, second };
                    if (name == NewWidget) settings.placeMissing = false;
                }
            }
        }
        if (settings.WarnPercent >= settings.FinalPercent) settings.WarnPercent = settings.FinalPercent - 1;
        return settings;
    }

    // The contents of the settings file. Equal text means equal settings.
    public string ToText()
    {
        StringBuilder text = new StringBuilder();
        text.AppendLine("Width=" + Width.ToString(CultureInfo.InvariantCulture));
        text.AppendLine("Locked=" + (Locked ? "yes" : "no"));
        text.AppendLine("Theme=" + Theme);
        text.AppendLine("Accent=" + Accent);
        text.AppendLine("Opacity=" + Opacity.ToString(CultureInfo.InvariantCulture));
        text.AppendLine("Off=" + string.Join("|", Off.ToArray()));
        text.AppendLine("UpdateSeconds=" + UpdateSeconds.ToString(CultureInfo.InvariantCulture));
        text.AppendLine("QuotaShow=" + QuotaShow);
        text.AppendLine("Snap=" + (Snap ? "yes" : "no"));
        text.AppendLine("AlertWarn=" + (WarnOn ? "yes" : "no"));
        text.AppendLine("AlertFinal=" + (FinalOn ? "yes" : "no"));
        text.AppendLine("AlertCommand=" + (CommandOn ? "yes" : "no"));
        text.AppendLine("AlertWarnPercent=" + WarnPercent.ToString(CultureInfo.InvariantCulture));
        text.AppendLine("AlertFinalPercent=" + FinalPercent.ToString(CultureInfo.InvariantCulture));
        text.AppendLine("AlertCommandMinutes=" + CommandMinutes.ToString(CultureInfo.InvariantCulture));
        text.AppendLine("SyncMinutes=" + SyncMinutes.ToString(CultureInfo.InvariantCulture));
        text.AppendLine("TrackerUrl=" + TrackerUrl);
        text.AppendLine(string.Format(CultureInfo.InvariantCulture, "SettingsWindow={0},{1}", Window[0], Window[1]));
        foreach (KeyValuePair<string, string> accent in Accents) text.AppendLine("Accent." + accent.Key + "=" + accent.Value);
        foreach (KeyValuePair<string, int[]> place in Places)
            if (!placeMissing || place.Key != NewWidget)
                text.AppendLine(string.Format(CultureInfo.InvariantCulture, "{0}={1},{2}", place.Key, place.Value[0], place.Value[1]));
        return text.ToString();
    }

    public void SetOn(string title, bool on)
    {
        Off.Remove(title);
        if (!on) Off.Add(title);
    }

    public void SetAccent(string title, string accent)
    {
        if (string.IsNullOrEmpty(accent)) Accents.Remove(title);
        else Accents[title] = accent;
    }

    // The accent of one widget: its own, or the one for all widgets.
    public string AccentOf(string title)
    {
        string own;
        return title != null && Accents.TryGetValue(title, out own) ? own : Accent;
    }

    public void ResetLook()
    {
        WidgetSettings first = new WidgetSettings();
        Theme = first.Theme;
        Accent = first.Accent;
        Opacity = first.Opacity;
        Accents.Clear();
    }

    // The address of a Build Tracker artifact. It becomes part of a prompt and is opened in the browser, so nothing else is accepted.
    public static bool IsTracker(string url)
    {
        return Regex.IsMatch(url ?? "", @"^https://claude\.ai/(code/)?artifact/[A-Za-z0-9-]{10,60}\z");
    }

    // The first warning is always below the final one. The value that the user changes wins.
    public void SetWarnPercent(int percent)
    {
        WarnPercent = Math.Max(SmallestPercent, Math.Min(99, percent));
        FinalPercent = Math.Max(FinalPercent, WarnPercent + 1);
    }

    public void SetFinalPercent(int percent)
    {
        FinalPercent = Math.Max(SmallestPercent + 1, Math.Min(100, percent));
        WarnPercent = Math.Min(WarnPercent, FinalPercent - 1);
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
                Directory.CreateDirectory(Folder);
                temporary = Path.Combine(Folder, Guid.NewGuid() + ".tmp");
                File.WriteAllText(temporary, settings.ToText());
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
        if (placeMissing)
        {
            Places[NewWidget] = FreePlace(area);
            placeMissing = false;
        }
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

    // Below Command Feed, or else the first free place. The other widgets do not move.
    private int[] FreePlace(int[] area)
    {
        int[] feed = Places["Command Feed"], top = Places["Usage Monitor"];
        int space = feed[1] - top[1] - Height;
        int[] below = { feed[0], feed[1] + Height + (space >= 0 && space <= 40 ? space : SnapSpace) };
        if (IsFree(below, area)) return below;
        for (int x = area[0] + area[2] - Width; x >= area[0]; x -= 8)
            for (int y = area[1]; y <= area[1] + area[3] - Height; y += 8)
                if (IsFree(new[] { x, y }, area)) return new[] { x, y };
        // No free place: on top of another widget, but inside the main screen, so the layout keeps its size.
        return new[] { area[0], area[1] };
    }

    private bool IsFree(int[] place, int[] area)
    {
        if (place[0] < area[0] || place[1] < area[1] || place[0] + Width > area[0] + area[2] || place[1] + Height > area[1] + area[3]) return false;
        foreach (KeyValuePair<string, int[]> other in Places)
            if (other.Key != NewWidget && Math.Abs(other.Value[0] - place[0]) < Width && Math.Abs(other.Value[1] - place[1]) < Height) return false;
        return true;
    }

    // Lines up a widget with the edges of the widgets near it, or leaves the usual space next to them.
    public int[] SnapTo(string name, int x, int y)
    {
        if (!Snap) return new[] { x, y };
        // The spaces between the widgets have the same scale as the widgets.
        int space = (int)Math.Round((double)SnapSpace * Width / DefaultWidth);
        int[] best = { x, y }, distance = { SnapDistance + 1, SnapDistance + 1 }, from = { x, y }, size = { Width, Height };
        foreach (KeyValuePair<string, int[]> other in Places)
        {
            if (other.Key == name || Off.Contains(other.Key)) continue;
            for (int side = 0; side < 2; side++)
            {
                int place = other.Value[side], step = size[side] + space;
                foreach (int target in new[] { place, place - step, place + step })
                {
                    int away = Math.Abs(target - from[side]);
                    if (away >= distance[side]) continue;
                    distance[side] = away;
                    best[side] = target;
                }
            }
        }
        return best;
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
