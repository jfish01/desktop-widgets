using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.ComponentModel;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;

public sealed class CommandRow : INotifyPropertyChanged
{
    private bool open;
    internal long Started, Ended;
    internal long? Duration;
    internal string Session = "";

    public event PropertyChangedEventHandler PropertyChanged;

    public string Id { get; internal set; }
    public string Source { get; internal set; }
    public string Project { get; internal set; }
    public string Title { get; internal set; }
    public string Command { get; internal set; }
    public string Output { get; internal set; }
    public string State { get; internal set; }
    public string Time { get; internal set; }
    public string Length { get { return CommandLog.Length(RunTime); } }
    internal long RunTime { get { return Duration ?? Math.Max(0, Ended - Started); } }
    public string Summary { get { return Source + ", " + Project + ", " + State + ", " + Time + ". " + Title; } }

    public bool Open
    {
        get { return open; }
        set { open = value; Notify("Open"); }
    }

    internal void Notify(string property)
    {
        PropertyChangedEventHandler handler = PropertyChanged;
        if (handler != null) handler(this, new PropertyChangedEventArgs(property));
    }
}

// Reads the log that CommandHook writes and keeps the rows of the widget up to date.
public sealed class CommandLog
{
    private const int MaxRows = 50;
    private static readonly TimeSpan LongestRun = TimeSpan.FromHours(2);
    private readonly string path;
    private long seenLength = -1;
    private DateTime seenWrite;
    private readonly long opened = (long)(DateTime.UtcNow - Epoch).TotalMilliseconds;
    private readonly HashSet<string> taken = new HashSet<string>();

    public ObservableCollection<CommandRow> Rows { get; private set; }
    public int Running { get { return Rows.Count(row => row.State == "Running"); } }

    public CommandLog(string path)
    {
        this.path = path;
        Rows = new ObservableCollection<CommandRow>();
    }

    public void Update(DateTime now)
    {
        var file = new FileInfo(path);
        long length = file.Exists ? file.Length : 0;
        DateTime write = file.Exists ? file.LastWriteTimeUtc : DateTime.MinValue;
        if (length != seenLength || write != seenWrite)
        {
            Load(length == 0 ? "" : ReadAll());
            seenLength = length;
            seenWrite = write;
        }
        long time = (long)(now.ToUniversalTime() - Epoch).TotalMilliseconds;
        foreach (CommandRow row in Rows)
        {
            if (row.State == "Running" && time - row.Started > LongestRun.TotalMilliseconds) row.State = "No result";
            string text = TimeText(row, time, now);
            if (text == row.Time) continue;
            row.Time = text;
            row.Notify("Time");
            row.Notify("State");
            row.Notify("Summary");
        }
    }

    // The commands that ran this long and ended after the widget opened. Each command comes one time.
    public List<CommandRow> TakeLong(int minutes)
    {
        List<CommandRow> ended = Rows.Where(row => (row.State == "Done" || row.State == "Failed" || row.State == "Finished") &&
            row.Ended >= opened && taken.Add(row.Id)).ToList();
        return ended.Where(row => row.RunTime >= minutes * 60000L).ToList();
    }

    public void Clear()
    {
        for (int attempt = 0; ; attempt++)
        {
            try
            {
                if (File.Exists(path))
                    using (var file = new FileStream(path, FileMode.Open, FileAccess.Write, FileShare.Read)) file.SetLength(0);
                return;
            }
            catch (IOException) { if (attempt == 50) throw; Thread.Sleep(20); }
        }
    }

    private static DateTime Epoch { get { return new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc); } }

    private string ReadAll()
    {
        using (var file = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
        using (var reader = new StreamReader(file, new UTF8Encoding(false))) return reader.ReadToEnd();
    }

    private void Load(string text)
    {
        var json = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
        var found = new Dictionary<string, CommandRow>();
        foreach (string line in text.Split('\n'))
        {
            if (line.Length == 0) continue;
            // A damaged or half-written line must not hide the other commands.
            try { Read(found, (Dictionary<string, object>)json.DeserializeObject(line)); } catch { }
        }

        // Running commands first, then the newest.
        List<CommandRow> wanted = found.Values.OrderByDescending(row => row.State == "Running")
            .ThenByDescending(row => row.Started).Take(MaxRows).ToList();
        var old = Rows.ToDictionary(row => row.Id);
        for (int index = 0; index < wanted.Count; index++)
        {
            CommandRow row = wanted[index], current;
            if (old.TryGetValue(row.Id, out current)) wanted[index] = Copy(row, current);
        }
        foreach (CommandRow row in Rows.Where(row => !wanted.Contains(row)).ToList()) Rows.Remove(row);
        for (int index = 0; index < wanted.Count; index++)
        {
            int place = Rows.IndexOf(wanted[index]);
            if (place < 0) Rows.Insert(index, wanted[index]);
            else if (place != index) Rows.Move(place, index);
        }
    }

    private static void Read(Dictionary<string, CommandRow> found, Dictionary<string, object> data)
    {
        string kind = Text(data, "event"), session = Text(data, "session");
        long time = Convert.ToInt64(data["time"]);
        if (kind == "stop")
        {
            // The turn ended, so a command with no result was refused or stopped.
            foreach (CommandRow open in found.Values)
                if (open.State == "Running" && open.Session == session) open.State = "No result";
            return;
        }
        string id = Text(data, "source") + Text(data, "id");
        CommandRow row;
        if (!found.TryGetValue(id, out row))
        {
            row = new CommandRow { Id = id, Session = session, Started = time, State = "Running", Output = "" };
            found[id] = row;
        }
        row.Source = Text(data, "source");
        row.Project = Text(data, "project");
        row.Command = Text(data, "command");
        string title = Text(data, "description");
        row.Title = Regex.Replace(title == "" ? row.Command : title, @"\s+", " ").Trim();
        // The two hooks run on their own, so the start can arrive after the end.
        if (kind == "start") { row.Started = Math.Min(row.Started, time); return; }
        row.State = Text(data, "state");
        row.Output = Text(data, "output").Trim();
        row.Ended = time;
        object duration;
        if (data.TryGetValue("duration", out duration) && duration != null) row.Duration = Convert.ToInt64(duration);
        if (row.Duration.HasValue) row.Started = Math.Min(row.Started, time - row.Duration.Value);
    }

    private static CommandRow Copy(CommandRow from, CommandRow to)
    {
        bool changed = to.State != from.State || to.Title != from.Title || to.Output != from.Output;
        to.State = from.State; to.Title = from.Title; to.Command = from.Command; to.Output = from.Output;
        to.Project = from.Project; to.Started = from.Started; to.Ended = from.Ended; to.Duration = from.Duration;
        if (changed) { to.Time = null; foreach (string name in new[] { "State", "Title", "Command", "Output" }) to.Notify(name); }
        return to;
    }

    private static string TimeText(CommandRow row, long now, DateTime today)
    {
        if (row.State == "Running") return Length(Math.Max(0, now - row.Started));
        DateTime start = Epoch.AddMilliseconds(row.Started).ToLocalTime();
        string clock = start.Date == today.ToLocalTime().Date ? start.ToString("h:mm tt") : start.ToString("MMM d h:mm tt");
        if (row.State == "No result" || row.State == "Background") return row.State + "  " + clock;
        return (row.State == "Failed" ? "Failed  " : "") + Length(row.RunTime) + "  " + clock;
    }

    internal static string Length(long milliseconds)
    {
        TimeSpan span = TimeSpan.FromMilliseconds(milliseconds);
        if (span.TotalHours >= 1) return string.Format("{0}:{1:00}:{2:00}", (int)span.TotalHours, span.Minutes, span.Seconds);
        return string.Format("{0}:{1:00}", span.Minutes, span.Seconds);
    }

    private static string Text(Dictionary<string, object> data, string name)
    {
        object value;
        return data.TryGetValue(name, out value) ? value as string ?? "" : "";
    }
}
