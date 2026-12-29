using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;

internal static class PowerNative
{
    [DllImport("powrprof.dll")]
    internal static extern uint PowerGetActiveScheme(IntPtr root, out IntPtr scheme);

    [DllImport("powrprof.dll")]
    internal static extern uint PowerReadFriendlyName(IntPtr root, ref Guid scheme,
        IntPtr subgroup, IntPtr setting, [Out] byte[] buffer, ref uint size);

    [DllImport("powrprof.dll")]
    internal static extern uint PowerReadACValueIndex(IntPtr root, ref Guid scheme,
        ref Guid subgroup, ref Guid setting, out uint value);

    [DllImport("powrprof.dll")]
    internal static extern uint PowerReadDCValueIndex(IntPtr root, ref Guid scheme,
        ref Guid subgroup, ref Guid setting, out uint value);

    [DllImport("powrprof.dll")]
    internal static extern uint PowerWriteACValueIndex(IntPtr root, ref Guid scheme,
        ref Guid subgroup, ref Guid setting, uint value);

    [DllImport("powrprof.dll")]
    internal static extern uint PowerWriteDCValueIndex(IntPtr root, ref Guid scheme,
        ref Guid subgroup, ref Guid setting, uint value);

    [DllImport("powrprof.dll")]
    internal static extern uint PowerSetActiveScheme(IntPtr root, ref Guid scheme);

    [DllImport("powrprof.dll")]
    [return: MarshalAs(UnmanagedType.U1)]
    internal static extern bool IsPwrHibernateAllowed();

    [DllImport("kernel32.dll")]
    internal static extern IntPtr LocalFree(IntPtr memory);
}

public sealed class PowerPlanChange
{
    public PowerPlanChange(Guid subgroup, Guid setting, bool pluggedIn, uint previous, uint value)
    {
        Subgroup = subgroup;
        Setting = setting;
        PluggedIn = pluggedIn;
        Previous = previous;
        Value = value;
    }

    public Guid Subgroup { get; private set; }
    public Guid Setting { get; private set; }
    public bool PluggedIn { get; private set; }
    public uint Previous { get; private set; }
    public uint Value { get; private set; }
}

public static class WidgetPowerPlan
{
    private static readonly IntPtr Root = IntPtr.Zero;

    public static Guid Active()
    {
        IntPtr pointer;
        Check(PowerNative.PowerGetActiveScheme(Root, out pointer));
        try
        {
            return (Guid)Marshal.PtrToStructure(pointer, typeof(Guid));
        }
        finally
        {
            PowerNative.LocalFree(pointer);
        }
    }

    public static string Name(Guid scheme)
    {
        uint size = 0;
        uint result = PowerNative.PowerReadFriendlyName(Root, ref scheme, Root, Root, null, ref size);
        if (result != 234)
            Check(result);

        byte[] buffer = new byte[size];
        Check(PowerNative.PowerReadFriendlyName(Root, ref scheme, Root, Root, buffer, ref size));
        return System.Text.Encoding.Unicode.GetString(buffer, 0, (int)size).TrimEnd('\0');
    }

    public static bool HibernateAvailable()
    {
        return PowerNative.IsPwrHibernateAllowed();
    }

    public static uint Read(Guid scheme, Guid subgroup, Guid setting, bool pluggedIn)
    {
        uint value;
        uint error = pluggedIn
            ? PowerNative.PowerReadACValueIndex(Root, ref scheme, ref subgroup, ref setting, out value)
            : PowerNative.PowerReadDCValueIndex(Root, ref scheme, ref subgroup, ref setting, out value);
        Check(error);
        return value;
    }

    public static void Apply(Guid scheme, PowerPlanChange[] changes)
    {
        if (changes.Length == 0)
            return;

        AssertActive(scheme);
        foreach (PowerPlanChange change in changes)
        {
            if (Read(scheme, change.Subgroup, change.Setting, change.PluggedIn) != change.Previous)
                throw new InvalidOperationException("Windows changed these settings. Review the current values and try again.");
        }

        var written = new List<PowerPlanChange>();
        try
        {
            foreach (PowerPlanChange change in changes)
            {
                Write(scheme, change, change.Value);
                written.Add(change);
            }

            AssertActive(scheme);
            Check(PowerNative.PowerSetActiveScheme(Root, ref scheme));
        }
        catch
        {
            bool restored = true;
            foreach (PowerPlanChange change in written)
            {
                try
                {
                    if (Read(scheme, change.Subgroup, change.Setting, change.PluggedIn) == change.Value)
                        Write(scheme, change, change.Previous);
                }
                catch (Win32Exception)
                {
                    restored = false;
                }
            }

            if (!restored)
                throw new InvalidOperationException("Windows could not restore all settings. Review the current values.");
            throw;
        }
    }

    private static void Write(Guid scheme, PowerPlanChange change, uint value)
    {
        Guid subgroup = change.Subgroup;
        Guid setting = change.Setting;
        uint error = change.PluggedIn
            ? PowerNative.PowerWriteACValueIndex(Root, ref scheme, ref subgroup, ref setting, value)
            : PowerNative.PowerWriteDCValueIndex(Root, ref scheme, ref subgroup, ref setting, value);
        Check(error);
    }

    private static void AssertActive(Guid scheme)
    {
        if (Active() != scheme)
            throw new InvalidOperationException("Windows switched power plans. Review the current plan and try again.");
    }

    private static void Check(uint error)
    {
        if (error != 0)
            throw new Win32Exception((int)error);
    }
}
