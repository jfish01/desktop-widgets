using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;

// Claude Code and Codex run this program before and after each shell command. It adds one line to a local log.
// It must never disturb the command: it prints nothing, always returns 0 and ignores every error.
public static class CommandHook
{
    private const int MaxLog = 512 * 1024;
    private const int MaxCommand = 4000;
    private const int MaxOutput = 1500;
    private static readonly TimeSpan RegexLimit = TimeSpan.FromMilliseconds(500);

    public static int Main(string[] arguments)
    {
        try
        {
            string source = arguments.Length > 0 && arguments[0] == "codex" ? "Codex" : "Claude";
            string folder = arguments.Length > 1 ? arguments[1] : AppDomain.CurrentDomain.BaseDirectory;

            string input;
            using (var reader = new StreamReader(Console.OpenStandardInput(), new UTF8Encoding(false)))
                input = reader.ReadToEnd();
            string line = CreateRecord(source, input, DateTime.UtcNow);
            string log = Path.Combine(folder, "events.jsonl");
            if (line != null && (!File.Exists(Path.Combine(folder, "paused")) || EndsShownCommand(log, line))) Append(log, line);
        }
        catch { }
        return 0;
    }

    public static string CreateRecord(string source, string input, DateTime now)
    {
        var json = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
        var data = json.DeserializeObject(input) as Dictionary<string, object>;
        if (data == null) return null;

        string name = Text(data, "hook_event_name");
        var record = new Dictionary<string, object>();
        record["time"] = (long)(now - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalMilliseconds;
        record["source"] = source;
        record["session"] = Text(data, "session_id");
        if (name == "Stop")
        {
            record["event"] = "stop";
            return json.Serialize(record);
        }

        string tool = Text(data, "tool_name");
        string id = Text(data, "tool_use_id");
        var toolInput = Value(data, "tool_input") as Dictionary<string, object>;
        if ((tool != "Bash" && tool != "PowerShell") || toolInput == null || id == "") return null;
        string command = Text(toolInput, "command");
        record["id"] = id;
        record["project"] = ProjectName(source, Text(data, "cwd"));
        record["command"] = Shorten(Mask(Shorten(command, MaxCommand * 2)), MaxCommand);
        record["description"] = Shorten(Mask(Shorten(Text(toolInput, "description"), 600)), 300);

        if (name == "PreToolUse")
        {
            record["event"] = "start";
            return json.Serialize(record);
        }
        if (name != "PostToolUse" && name != "PostToolUseFailure") return null;

        record["event"] = "end";
        string state = name == "PostToolUseFailure" ? "Failed" : "Done";
        string output = name == "PostToolUseFailure" ? Text(data, "error") : OutputText(Value(data, "tool_response"));
        if (Value(data, "duration_ms") != null) record["duration"] = Convert.ToInt64(Value(data, "duration_ms"));
        if (Value(toolInput, "run_in_background") is bool && (bool)Value(toolInput, "run_in_background") && state == "Done")
            state = "Background";
        if (source == "Codex")
        {
            // Codex does not give hooks the exit code, but it writes the code to its own session log.
            Dictionary<string, object> item = FindCodexResult(Text(data, "transcript_path"), id, command);
            object code = item == null ? null : Value(item, "exit_code");
            state = code == null ? "Finished" : Convert.ToInt32(code) == 0 ? "Done" : "Failed";
            var duration = item == null ? null : Value(item, "duration") as Dictionary<string, object>;
            if (duration != null)
                record["duration"] = Convert.ToInt64(duration["secs"]) * 1000 + Convert.ToInt64(duration["nanos"]) / 1000000;
        }
        record["state"] = state;
        record["output"] = Shorten(Mask(Shorten(output, 20000)), MaxOutput);
        return json.Serialize(record);
    }

    // Hides text that looks like a key or password. This is a safety net: it cannot recognize every secret.
    public static string Mask(string text)
    {
        if (string.IsNullOrEmpty(text)) return "";
        const string hidden = "[hidden]";
        const RegexOptions options = RegexOptions.IgnoreCase | RegexOptions.CultureInvariant;
        try
        {
            text = Regex.Replace(text, @"-----BEGIN [A-Z ]*PRIVATE KEY-----.*?(-----END [A-Z ]*PRIVATE KEY-----|$)", hidden, options | RegexOptions.Singleline, RegexLimit);
            text = Regex.Replace(text, @"(\b[a-z][a-z0-9+.-]*://[^\s/:@'""]*:)[^\s/@'""]+(?=@)", "$1" + hidden, options, RegexLimit);
            text = Regex.Replace(text, @"\b(Bearer|Basic)\s+[A-Za-z0-9+/=._~-]{8,}", "$1 " + hidden, options, RegexLimit);
            text = Regex.Replace(text, @"\b(sk-[\w-]{16,}|sk_(live|test)_\w{10,}|gh[pousr]_\w{20,}|github_pat_\w{20,}|glpat-[\w-]{16,}|xox[a-z]-[\w-]{10,}|AKIA[0-9A-Z]{16}|AIza[\w-]{30,}|npm_\w{30,}|eyJ[\w-]{8,}\.[\w-]{8,}(\.[\w-]*)?)", hidden, options, RegexLimit);
            // name=value, "name": "value", --name value, $env:NAME = 'value'
            const string names = @"[\w-]*(password|passwd|passphrase|pwd|secret|token|api[_-]?key|access[_-]?key|private[_-]?key|client[_-]?key|credential|connectionstring)[\w-]*";
            const string value = @"(""[^""\r\n]*""|'[^'\r\n]*'|[^\s""',;&|)}\]]+)";
            text = Regex.Replace(text, @"(\b" + names + @"[""']?\s*[:=]\s*)(?!\[hidden\])" + value, "$1" + hidden, options, RegexLimit);
            text = Regex.Replace(text, @"((?<!\S)--?" + names + @"\s+)(?![-\[])" + value, "$1" + hidden, options, RegexLimit);
            // Long random text with small letters, capitals and digits. Paths and commit IDs do not match.
            text = Regex.Replace(text, @"(?<![\w/\\.+-])(?=[\w+-]*[a-z])(?=[\w+-]*[A-Z])(?=[\w+-]*\d)[\w+-]{36,}={0,2}(?![\w/\\.])", hidden, RegexOptions.CultureInvariant, RegexLimit);
            return text;
        }
        catch (RegexMatchTimeoutException) { return hidden; }
    }

    public static string ProjectName(string source, string folder)
    {
        string project = source == "Claude" ? Environment.GetEnvironmentVariable("CLAUDE_PROJECT_DIR") : null;
        string path = (string.IsNullOrEmpty(project) ? folder : project).Replace('/', '\\');
        int worktree = path.IndexOf(@"\.claude\worktrees\", StringComparison.OrdinalIgnoreCase);
        if (worktree < 0) worktree = path.IndexOf(@"\.codex\worktrees\", StringComparison.OrdinalIgnoreCase);
        if (worktree > 0) path = path.Substring(0, worktree);
        path = path.TrimEnd('\\');
        return path.Substring(path.LastIndexOf('\\') + 1);
    }

    public static Dictionary<string, object> FindCodexResult(string transcript, string id, string command)
    {
        if (transcript == "") return null;
        var json = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
        // Codex can write the result just after it starts this hook.
        for (int attempt = 0; attempt < 8; attempt++)
        {
            if (attempt > 0) Thread.Sleep(200);
            try
            {
                string[] lines = ReadEnd(transcript, 1024 * 1024).Split('\n');
                for (int index = lines.Length - 1; index >= 0; index--)
                {
                    if (lines[index].IndexOf("\"type\":\"CommandExecution\"", StringComparison.Ordinal) < 0) continue;
                    Dictionary<string, object> item;
                    try
                    {
                        var entry = (Dictionary<string, object>)json.DeserializeObject(lines[index]);
                        item = Value((Dictionary<string, object>)entry["payload"], "item") as Dictionary<string, object>;
                    }
                    catch { continue; }
                    if (item == null || Value(item, "exit_code") == null) continue;
                    if (Text(item, "id") == id) return item;
                    var parts = Value(item, "command") as object[];
                    if (command != "" && parts != null && parts.Length > 0 && (parts[parts.Length - 1] as string) == command
                        && IsRecent(json, lines[index])) return item;
                }
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
        return null;
    }

    // The same command can run many times, so only a result from the last seconds belongs to this hook call.
    private static bool IsRecent(JavaScriptSerializer json, string line)
    {
        DateTime written;
        var entry = (Dictionary<string, object>)json.DeserializeObject(line);
        return DateTime.TryParse(Text(entry, "timestamp"), System.Globalization.CultureInfo.InvariantCulture,
            System.Globalization.DateTimeStyles.AdjustToUniversal, out written)
            && Math.Abs((DateTime.UtcNow - written).TotalSeconds) < 10;
    }

    public static string ReadEnd(string path, int limit)
    {
        using (var file = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
        {
            file.Seek(-Math.Min(limit, file.Length), SeekOrigin.End);
            using (var reader = new StreamReader(file, new UTF8Encoding(false))) return reader.ReadToEnd();
        }
    }

    // While the feed is paused, a command that it already shows can still end.
    public static bool EndsShownCommand(string log, string line)
    {
        var record = (Dictionary<string, object>)new JavaScriptSerializer().DeserializeObject(line);
        string id = Text(record, "id");
        if (Text(record, "event") == "start" || !File.Exists(log)) return false;
        return Text(record, "event") == "stop" || ReadEnd(log, MaxLog * 2).Contains("\"id\":\"" + id + "\"");
    }

    // Several commands can end at the same time, so each writer waits for its turn.
    public static void Append(string path, string line)
    {
        byte[] bytes = new UTF8Encoding(false).GetBytes(line + "\n");
        for (int attempt = 0; attempt < 100; attempt++)
        {
            try
            {
                using (var file = new FileStream(path, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.Read))
                {
                    if (file.Length > MaxLog) KeepNewest(file);
                    file.Seek(0, SeekOrigin.End);
                    file.Write(bytes, 0, bytes.Length);
                    return;
                }
            }
            catch (IOException) { Thread.Sleep(20); }
        }
    }

    private static void KeepNewest(FileStream file)
    {
        var rest = new byte[MaxLog / 2];
        file.Seek(-rest.Length, SeekOrigin.End);
        int count = 0, read;
        while (count < rest.Length && (read = file.Read(rest, count, rest.Length - count)) > 0) count += read;
        int start = Array.IndexOf(rest, (byte)'\n', 0, count) + 1;
        file.SetLength(0);
        file.Write(rest, start, count - start);
    }

    private static string OutputText(object response)
    {
        var fields = response as Dictionary<string, object>;
        if (fields == null) return response as string ?? "";
        string output = Text(fields, "stdout");
        string errors = Text(fields, "stderr");
        return output + (output != "" && errors != "" ? "\n" : "") + errors;
    }

    private static object Value(Dictionary<string, object> data, string name)
    {
        object value;
        return data.TryGetValue(name, out value) ? value : null;
    }

    private static string Text(Dictionary<string, object> data, string name)
    {
        return Value(data, name) as string ?? "";
    }

    private static string Shorten(string text, int limit)
    {
        return text.Length <= limit ? text : text.Substring(0, limit) + " ...";
    }
}
