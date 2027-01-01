using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

public sealed class ProjectRow
{
    public string Id { get; set; }
    public string Name { get; set; }
    public bool Root { get; set; }
    public int Done { get; set; }
    public int Check { get; set; }
    public int Total { get; set; }

    // The same rounding as the Build Tracker: half goes up.
    public int Percent { get { return Total == 0 ? 0 : (int)Math.Floor(100.0 * Done / Total + 0.5); } }
    public string PercentText { get { return Total == 0 ? "" : Percent + "%"; } }
    public string Detail
    {
        get
        {
            if (Total == 0) return "No releases yet";
            return Done + " of " + Total + " done" + (Check > 0 ? ", " + Check + " to check" : "");
        }
    }
    public string Summary { get { return Name + ", " + (Total == 0 ? "" : Percent + "%, ") + Detail; } }
}

// Counts the releases in the saved files of a Build Tracker, as its Overview page does.
// Each build has its data in builds/ID/data. One build can keep its data in the root folders and its first list in plan.js.
public static class ProjectCount
{
    private static readonly JavaScriptSerializer Json = new JavaScriptSerializer { MaxJsonLength = int.MaxValue, RecursionLimit = 200 };

    public static List<ProjectRow> Read(string folder)
    {
        List<ProjectRow> rows = new List<ProjectRow>();
        string builds = Path.Combine(folder, "builds"), own = Path.Combine(folder, "own.js"), rootId = null;
        Dictionary<string, Dictionary<string, object>> saved = Documents(builds, "");
        if (File.Exists(own))
        {
            string text = File.ReadAllText(own);
            rootId = Value(text, "id");
            if (rootId == null) throw new InvalidDataException("The build in own.js has no id.");
            Dictionary<string, object> change;
            saved.TryGetValue(rootId, out change);
            if (Shown(change))
            {
                ProjectRow row = Count(rootId, Text(change, "name") ?? Value(text, "name") ?? rootId, FirstPlan(Path.Combine(folder, "plan.js")),
                    Documents(Path.Combine(folder, "plan"), ""), Documents(Path.Combine(folder, "progress"), ""));
                row.Root = true;
                rows.Add(row);
            }
        }
        foreach (KeyValuePair<string, Dictionary<string, object>> build in saved.Where(b => b.Key != rootId && Shown(b.Value))
            .OrderBy(b => Text(b.Value, "addedAt") ?? "", StringComparer.Ordinal).ThenBy(b => b.Key, StringComparer.Ordinal))
        {
            string data = Path.Combine(builds, build.Key, "data");
            rows.Add(Count(build.Key, Text(build.Value, "name") ?? build.Key, new Dictionary<string, string>(), Documents(data, "plan."), Documents(data, "progress.")));
        }
        return rows;
    }

    private static bool Shown(Dictionary<string, object> build)
    {
        return build == null || !(True(build, "archived") || True(build, "example"));
    }

    private static ProjectRow Count(string id, string name, Dictionary<string, string> releases,
        Dictionary<string, Dictionary<string, object>> plan, Dictionary<string, Dictionary<string, object>> progress)
    {
        foreach (KeyValuePair<string, Dictionary<string, object>> change in plan)
        {
            string status = Text(change.Value, "status");
            if (True(change.Value, "deleted")) releases.Remove(change.Key);
            else if (releases.ContainsKey(change.Key)) { if (status != null) releases[change.Key] = status; }
            else if (change.Value.ContainsKey("title") && change.Value["title"] is string) releases[change.Key] = status;
        }
        ProjectRow row = new ProjectRow { Id = id, Name = name, Total = releases.Count };
        foreach (KeyValuePair<string, string> release in releases)
        {
            Dictionary<string, object> state;
            string status = (progress.TryGetValue(release.Key, out state) ? Text(state, "status") : null) ?? release.Value;
            if (status == "Done") row.Done++;
            else if (status == "Needs your check") row.Check++;
        }
        return row;
    }

    private static Dictionary<string, Dictionary<string, object>> Documents(string folder, string start)
    {
        Dictionary<string, Dictionary<string, object>> found = new Dictionary<string, Dictionary<string, object>>();
        if (!Directory.Exists(folder)) return found;
        foreach (string file in Directory.GetFiles(folder, "*.json"))
        {
            string name = Path.GetFileNameWithoutExtension(file);
            if (!name.StartsWith(start, StringComparison.Ordinal)) continue;
            Dictionary<string, object> data = Json.DeserializeObject(File.ReadAllText(file)) as Dictionary<string, object>;
            if (data != null) found[name.Substring(start.Length)] = data;
        }
        return found;
    }

    // The list in "window.PLAN = [...]". It is data only and never runs as a program.
    private static Dictionary<string, string> FirstPlan(string path)
    {
        Dictionary<string, string> found = new Dictionary<string, string>();
        if (!File.Exists(path)) return found;
        string text = File.ReadAllText(path);
        Match start = Regex.Match(text, @"window\.PLAN\s*=\s*\[");
        if (!start.Success) throw new InvalidDataException("The list in plan.js has an unknown form.");
        int first = start.Index + start.Length - 1, depth = 0;
        bool quoted = false;
        for (int at = first; at < text.Length; at++)
        {
            char c = text[at];
            if (quoted) { if (c == '\\') at++; else if (c == '"') quoted = false; }
            else if (c == '"') quoted = true;
            else if (c == '[' || c == '{') depth++;
            else if ((c == ']' || c == '}') && --depth == 0)
            {
                foreach (object entry in (object[])Json.DeserializeObject(text.Substring(first, at - first + 1)))
                {
                    Dictionary<string, object> release = (Dictionary<string, object>)entry;
                    found[Convert.ToString(release["id"])] = Text(release, "status");
                }
                return found;
            }
        }
        throw new InvalidDataException("The list in plan.js is not complete.");
    }

    private static string Value(string script, string name)
    {
        Match match = Regex.Match(script, @"\b" + name + @":\s*(['""])(?<text>.+?)\1");
        return match.Success ? match.Groups["text"].Value : null;
    }

    private static string Text(Dictionary<string, object> data, string name)
    {
        object value;
        return data != null && data.TryGetValue(name, out value) && value is string && (string)value != "" ? (string)value : null;
    }

    private static bool True(Dictionary<string, object> data, string name)
    {
        object value;
        return data.TryGetValue(name, out value) && value is bool && (bool)value;
    }

    // Checks the report of Claude Code, one JSON record for each line: every list must be there, complete and without an error.
    public static void Verify(string report, string folder)
    {
        HashSet<string> complete = new HashSet<string>();
        bool ended = false;
        foreach (string line in report.Split('\n'))
        {
            if (line.Trim().Length == 0 || line[0] != '{') continue;
            Dictionary<string, object> record = (Dictionary<string, object>)Json.DeserializeObject(line);
            if (Text(record, "type") == "result")
            {
                if (True(record, "is_error")) throw new InvalidOperationException("Claude Code could not read the tracker. Check your Claude Code sign-in.");
                ended = true;
            }
            object message, content;
            if (!record.TryGetValue("message", out message) || !(message is Dictionary<string, object>)) continue;
            if (!((Dictionary<string, object>)message).TryGetValue("content", out content) || !(content is object[])) continue;
            foreach (Dictionary<string, object> part in ((object[])content).OfType<Dictionary<string, object>>())
            {
                if (Text(part, "type") != "tool_result" || True(part, "is_error")) continue;
                Match saved = Regex.Match(Flat(part), @"^(?:(?<count>\d+)|No) documents?\b[^""]* collection ""(?<name>[^""]+)""");
                if (!saved.Success) continue;
                string name = saved.Groups["name"].Value, path = Path.Combine(folder, name.Replace('/', '\\'));
                int count = saved.Groups["count"].Success ? int.Parse(saved.Groups["count"].Value) : 0;
                int files = Directory.Exists(path) ? Directory.GetFiles(path, "*.json").Length : 0;
                // 1000 is the largest page, so there can be more.
                if (files == count && count < 1000) complete.Add(name);
            }
        }
        List<string> needed = new List<string> { "builds" };
        if (File.Exists(Path.Combine(folder, "own.js"))) { needed.Add("plan"); needed.Add("progress"); }
        foreach (KeyValuePair<string, Dictionary<string, object>> build in Documents(Path.Combine(folder, "builds"), ""))
            if (Shown(build.Value)) needed.Add("builds/" + build.Key + "/data");
        if (!ended || !needed.All(complete.Contains)) throw new InvalidOperationException("The tracker was not read completely. The next sync tries again.");
    }

    private static string Flat(Dictionary<string, object> part)
    {
        object content;
        if (!part.TryGetValue("content", out content)) return "";
        object[] list = content as object[];
        if (list == null) return content as string ?? "";
        return string.Join("\n", list.OfType<Dictionary<string, object>>().Select(c => Text(c, "text") ?? "").ToArray());
    }
}
