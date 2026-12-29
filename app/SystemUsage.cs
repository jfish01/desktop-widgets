using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Linq;
using System.Runtime.InteropServices;

public sealed class UsageSnapshot
{
    public double? CpuPercent { get; internal set; }
    public ulong UsedMemory { get; internal set; }
    public ulong TotalMemory { get; internal set; }
    public AppUsage[] TopCpu { get; internal set; }
    public AppUsage[] TopMemory { get; internal set; }
}

public sealed class AppUsage
{
    public string Name { get; internal set; }
    public double CpuPercent { get; internal set; }
    public long WorkingSet { get; internal set; }
    internal bool HasCpuSample { get; set; }
}

public sealed class SystemUsage
{
    [StructLayout(LayoutKind.Sequential)]
    private struct MemoryStatus
    {
        public uint Length, Load;
        public ulong TotalPhysical, AvailablePhysical, TotalPageFile, AvailablePageFile;
        public ulong TotalVirtual, AvailableVirtual, AvailableExtendedVirtual;
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GlobalMemoryStatusEx(ref MemoryStatus status);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GetSystemTimes(out long idle, out long kernel, out long user);

    private sealed class ProcessTime
    {
        internal long Started, Cpu;
    }

    private static readonly Dictionary<string, string> AppNames = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
    {
        { "chrome", "Google Chrome" }, { "msedge", "Microsoft Edge" }, { "firefox", "Firefox" },
        { "explorer", "File Explorer" }, { "dwm", "Desktop Window Manager" }, { "Teams", "Microsoft Teams" },
        { "ms-teams", "Microsoft Teams" }, { "Code", "Visual Studio Code" }, { "SearchHost", "Windows Search" },
        { "WINWORD", "Microsoft Word" }, { "EXCEL", "Microsoft Excel" }, { "OUTLOOK", "Microsoft Outlook" },
        { "svchost", "Service Host" }, { "pwsh", "PowerShell" }, { "powershell", "Windows PowerShell" }
    };

    private Dictionary<int, ProcessTime> previous = new Dictionary<int, ProcessTime>();
    private long previousSystem, previousIdle;

    public UsageSnapshot Read()
    {
        long idle, kernel, user;
        if (!GetSystemTimes(out idle, out kernel, out user))
            throw new Win32Exception(Marshal.GetLastWin32Error());

        var memory = new MemoryStatus { Length = (uint)Marshal.SizeOf(typeof(MemoryStatus)) };
        if (!GlobalMemoryStatusEx(ref memory))
            throw new Win32Exception(Marshal.GetLastWin32Error());

        long totalSystem = kernel + user;
        long systemDelta = previousSystem == 0 ? 0 : totalSystem - previousSystem;
        var current = new Dictionary<int, ProcessTime>();
        var apps = new Dictionary<string, AppUsage>(StringComparer.OrdinalIgnoreCase);

        foreach (Process process in Process.GetProcesses())
        {
            using (process)
            {
                if (process.Id == 0)
                    continue;

                string name;
                long workingSet;
                try
                {
                    if (!AppNames.TryGetValue(process.ProcessName, out name))
                        name = process.ProcessName;
                    workingSet = process.WorkingSet64;
                }
                catch (InvalidOperationException)
                {
                    continue;
                }
                catch (Win32Exception)
                {
                    continue;
                }

                AppUsage app;
                if (!apps.TryGetValue(name, out app))
                {
                    app = new AppUsage { Name = name };
                    apps.Add(name, app);
                }
                app.WorkingSet += workingSet;

                try
                {
                    var sample = new ProcessTime
                    {
                        Started = process.StartTime.Ticks,
                        Cpu = process.TotalProcessorTime.Ticks
                    };
                    current[process.Id] = sample;
                    ProcessTime old;
                    if (systemDelta > 0 && previous.TryGetValue(process.Id, out old) &&
                        old.Started == sample.Started && sample.Cpu >= old.Cpu)
                    {
                        app.CpuPercent += 100.0 * (sample.Cpu - old.Cpu) / systemDelta;
                        app.HasCpuSample = true;
                    }
                }
                catch (InvalidOperationException)
                {
                    // The process exited between enumeration and sampling.
                }
                catch (Win32Exception)
                {
                    // Keep its RAM sample if Windows restricts access to its CPU time.
                }
            }
        }

        double? cpu = null;
        if (systemDelta > 0)
            cpu = Math.Min(100, Math.Max(0, 100.0 * (systemDelta - (idle - previousIdle)) / systemDelta));
        previous = current;
        previousSystem = totalSystem;
        previousIdle = idle;

        return new UsageSnapshot
        {
            CpuPercent = cpu,
            UsedMemory = memory.TotalPhysical - memory.AvailablePhysical,
            TotalMemory = memory.TotalPhysical,
            TopCpu = apps.Values.Where(app => app.HasCpuSample)
                .OrderByDescending(app => app.CpuPercent).ThenBy(app => app.Name).Take(5).ToArray(),
            TopMemory = apps.Values.Where(app => app.WorkingSet > 0)
                .OrderByDescending(app => app.WorkingSet).ThenBy(app => app.Name).Take(5).ToArray()
        };
    }
}
