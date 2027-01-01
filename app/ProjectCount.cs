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

// Counts the releases in the saved lists of a Build Tracker, as its Overview page does.
// Each build has its data in builds/ID/data. One build can keep its data in the root collections and its first list in plan.js.
// The index is a JSON file that says where each list is and how many documents it has. A list that is missing or not complete is an error.
public static class ProjectCount
{
    private static readonly JavaScriptSerializer Json = new JavaScriptSerializer { MaxJsonLength = int.MaxValue, RecursionLimit = 200 };
    private const int LargestPage = 1000;

    public static Dictionary<string, object> Index(string path)
    {
        Dictionary<string, object> index = Json.DeserializeObject(File.ReadAllText(path)) as Dictionary<string, object>;
        if (index == null) throw new InvalidDataException("The index file has an unknown form.");
        return index;
    }

    public static List<ProjectRow> Read(Dictionary<string, object> index)
    {
        List<ProjectRow> rows = new List<ProjectRow>();
        string rootId = null, own = Script(index, "own.js");
        Dictionary<string, Dictionary<string, object>> builds = Documents(index, "builds", "");
        if (own != null)
        {
            rootId = Value(own, "id");
            if (rootId == null) throw new InvalidDataException("The build in own.js has no id.");
            Dictionary<string, object> change;
            builds.TryGetValue(rootId, out change);
            if (Shown(change))
            {
                ProjectRow row = Count(rootId, Text(change, "name") ?? Value(own, "name") ?? rootId, FirstPlan(Script(index, "plan.js")),
                    Documents(index, "plan", ""), Documents(index, "progress", ""));
                row.Root = true;
                rows.Add(row);
            }
        }
        foreach (KeyValuePair<string, Dictionary<string, object>> build in builds.Where(b => b.Key != rootId && Shown(b.Value))
            .OrderBy(b => Text(b.Value, "addedAt") ?? "", StringComparer.Ordinal).ThenBy(b => b.Key, StringComparer.Ordinal))
        {
            string data = "builds/" + build.Key + "/data";
            rows.Add(Count(build.Key, Text(build.Value, "name") ?? build.Key, new Dictionary<string, string>(), Documents(index, data, "plan."), Documents(index, data, "progress.")));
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

    // One list: a file with one JSON record for each document.
    private static Dictionary<string, Dictionary<string, object>> Documents(Dictionary<string, object> index, string collection, string start)
    {
        Dictionary<string, Dictionary<string, object>> found = new Dictionary<string, Dictionary<string, object>>();
        object value;
        Dictionary<string, object> list = index.TryGetValue(collection, out value) ? value as Dictionary<string, object> : null;
        if (list == null || !list.TryGetValue("count", out value) || !(value is int)) throw new InvalidDataException("The list " + collection + " is missing.");
        int count = (int)value, lines = 0;
        // A full page can have a next page.
        if (count >= LargestPage) throw new InvalidDataException("The list " + collection + " is too long.");
        if (count == 0) return found;
        foreach (string line in File.ReadAllLines(Text(list, "file") ?? ""))
        {
            if (line.Trim().Length == 0) continue;
            Dictionary<string, object> document = Json.DeserializeObject(line) as Dictionary<string, object>;
            string id = Text(document, "id");
            if (id == null) continue;
            lines++;
            Dictionary<string, object> data = document.TryGetValue("data", out value) ? value as Dictionary<string, object> : null;
            if (!id.StartsWith(start, StringComparison.Ordinal)) continue;
            if (data == null) throw new InvalidDataException("A document in " + collection + " has no data.");
            found[id.Substring(start.Length)] = data;
        }
        if (lines != count) throw new InvalidDataException("The list " + collection + " is not complete.");
        return found;
    }

    // The text of a script file, or null when the index says that the tracker does not have it.
    private static string Script(Dictionary<string, object> index, string name)
    {
        object file;
        if (!index.TryGetValue(name, out file)) throw new InvalidDataException("The file " + name + " is missing.");
        return file == null ? null : File.ReadAllText((string)file);
    }

    // The list in "window.PLAN = [...]". It is data only and never runs as a program.
    private static Dictionary<string, string> FirstPlan(string text)
    {
        Dictionary<string, string> found = new Dictionary<string, string>();
        if (text == null) return found;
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
}
