using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;

// Decides when a usage warning is new. A warning comes one time, and again only after the usage was below its percentage.
// The last level of each limit is saved, so a restart does not repeat a warning.
public sealed class UsageAlerts
{
    private readonly string path;
    private readonly SortedDictionary<string, int> levels = new SortedDictionary<string, int>(StringComparer.Ordinal);

    public UsageAlerts(string file)
    {
        path = file;
        string[] lines;
        try { lines = File.ReadAllLines(path); }
        catch (IOException) { return; }
        foreach (string line in lines)
        {
            int split = line.IndexOf('='), level;
            if (split > 0 && int.TryParse(line.Substring(split + 1), NumberStyles.Integer, CultureInfo.InvariantCulture, out level)) levels[line.Substring(0, split)] = level;
        }
    }

    // 0 for nothing new, 1 for the first warning and 2 for the final one.
    public int Check(WidgetSettings settings, string limit, double used)
    {
        int level = settings.FinalOn && used >= settings.FinalPercent ? 2 : settings.WarnOn && used >= settings.WarnPercent ? 1 : 0, last;
        levels.TryGetValue(limit, out last);
        if (level == last) return 0;
        levels[limit] = level;
        Save();
        return level > last ? level : 0;
    }

    private void Save()
    {
        List<string> lines = new List<string>();
        foreach (KeyValuePair<string, int> level in levels) lines.Add(level.Key + "=" + level.Value.ToString(CultureInfo.InvariantCulture));
        Directory.CreateDirectory(Path.GetDirectoryName(path));
        File.WriteAllLines(path, lines.ToArray());
    }
}
