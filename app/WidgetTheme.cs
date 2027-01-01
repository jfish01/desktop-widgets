using System;
using System.Collections.Generic;
using System.Windows;
using System.Windows.Media;

// The themes and accent colors. The layouts use the names below, for example {DynamicResource Panel}.
public static class WidgetTheme
{
    // Top and Detail are the two ends of the background.
    private static readonly Dictionary<string, string> Themes = new Dictionary<string, string>
    {
        { "Graphite", @"
            Top=303538 Detail=181C1E Text=EDF0F2 TextSoft=D6DEDF TextMuted=BBC7CC TextFaint=A8B4B7
            Outline=657176 Divider=405660 IconBack=20272A IconLine=59666B Panel=212729 Button=2B3135
            ButtonLine=464F54 Track=40494D Field=22272A FieldLine=434C50 Hover=7999BF Focus=A7CAFF
            Grip=97ADB1 Selected=2C4262 Highlight=345479 Selection=5B8FCB Info=ABC8EB Warning=FFD3A0" },
        { "Midnight", @"
            Top=1D2A44 Detail=0E1526 Text=EAF0FF TextSoft=D3DCF2 TextMuted=B7C4E0 TextFaint=A3B3D4
            Outline=4D6390 Divider=33466F IconBack=131C31 IconLine=4D6390 Panel=162036 Button=22304E
            ButtonLine=3C4F78 Track=34466C Field=141D32 FieldLine=3A4C74 Hover=7C9BDB Focus=A7CAFF
            Grip=8FA5CF Selected=2A3F6B Highlight=34508A Selection=5B8FCB Info=ABC8EB Warning=FFD3A0" },
        { "Plum", @"
            Top=3A2B42 Detail=1D1522 Text=F5EDF8 TextSoft=E2D5E7 TextMuted=CDBBD5 TextFaint=C0AECA
            Outline=7B6388 Divider=574463 IconBack=261C2B IconLine=6E587A Panel=2B2031 Button=392B41
            ButtonLine=594765 Track=513F5C Field=281E2D FieldLine=554361 Hover=B08BC4 Focus=DDB8F2
            Grip=B39CBF Selected=4D3560 Highlight=5F4276 Selection=8A62A8 Info=D9C2EA Warning=FFD3A0" },
        { "Light", @"
            Top=FFFFFF Detail=E9EEF0 Text=1B2225 TextSoft=2F3B40 TextMuted=46545A TextFaint=4F5D63
            Outline=8B999F Divider=C2CCD0 IconBack=F4F7F8 IconLine=A3B0B5 Panel=E3E9EC Button=F6F8F9
            ButtonLine=AAB6BB Track=BFC9CD Field=FFFFFF FieldLine=A3B0B5 Hover=3E74B5 Focus=1F5FAE
            Grip=62737A Selected=CFE0F5 Highlight=BDD5F1 Selection=7FB0E8 Info=1B5588 Warning=8A4B00" }
    };

    // Accent colors and status colors for the dark themes and for the light theme.
    private const string OnDark = @"
        Green=B8E896 Blue=9ED4EC Gold=F4D48B Orange=F0B28F Violet=D3B4F5
        StatusDone=B8E896 StatusBackground=9ED4EC StatusWait=F4D48B StatusFailed=FF8F80
        BarDone=86C46A BarRest=EBD893";
    private const string OnLight = @"
        Green=356A16 Blue=155F80 Gold=755200 Orange=93400F Violet=6A3A9C
        StatusDone=356A16 StatusBackground=155F80 StatusWait=755200 StatusFailed=B3261E
        BarDone=5FA544 BarRest=F0DA86";

    public static readonly string[] ThemeChoices = { "Graphite", "Midnight", "Plum", "Light" };
    public static readonly string[] AccentChoices = { "Green", "Blue", "Gold", "Orange", "Violet" };

    // Every name that a layout can use.
    public static readonly string[] Names = MakeNames();

    private static string[] MakeNames()
    {
        ResourceDictionary all = new ResourceDictionary();
        Apply(all, "Graphite", WidgetSettings.OriginalAccent);
        string[] names = new string[all.Count];
        all.Keys.CopyTo(names, 0);
        return names;
    }

    public static bool IsDark(string theme) { return theme != "Light"; }

    private static Dictionary<string, Color> Read(string text)
    {
        Dictionary<string, Color> colors = new Dictionary<string, Color>();
        foreach (string entry in text.Split(new[] { ' ', '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries))
        {
            string[] parts = entry.Split('=');
            colors[parts[0]] = (Color)ColorConverter.ConvertFromString("#" + parts[1]);
        }
        return colors;
    }

    // The color of an accent in a theme, for the color buttons in the settings window.
    public static Brush AccentBrush(string theme, string accent)
    {
        return Solid(Read(IsDark(theme) ? OnDark : OnLight)[accent]);
    }

    // Puts all colors of a theme in a window. An unknown theme or accent gives the first look.
    public static void Apply(ResourceDictionary target, string theme, string accent) { Apply(target, theme, accent, 100); }

    // The opacity is for the background only, so the text stays easy to read.
    public static void Apply(ResourceDictionary target, string theme, string accent, int opacity)
    {
        if (!Themes.ContainsKey(theme)) theme = ThemeChoices[0];
        bool dark = IsDark(theme);
        Dictionary<string, Color> colors = Read(Themes[theme]), extra = Read(dark ? OnDark : OnLight);

        foreach (KeyValuePair<string, Color> color in colors) target[color.Key] = Solid(color.Value);
        foreach (KeyValuePair<string, Color> color in extra)
            if (color.Key.StartsWith("Status", StringComparison.Ordinal) || color.Key.StartsWith("Bar", StringComparison.Ordinal)) target[color.Key] = Solid(color.Value);

        LinearGradientBrush back = new LinearGradientBrush(colors["Top"], colors["Detail"], 90);
        back.Opacity = opacity / 100.0;
        back.Freeze();
        target["Back"] = back;
        SolidColorBrush panel = new SolidColorBrush(colors["Panel"]);
        panel.Opacity = opacity / 100.0;
        panel.Freeze();
        target["Panel"] = panel;

        bool own = Array.IndexOf(AccentChoices, accent) >= 0;
        target["AccentGreen"] = Solid(extra[own ? accent : "Green"]);
        target["AccentBlue"] = Solid(extra[own ? accent : "Blue"]);
        target["AccentOrange"] = Solid(extra[own ? accent : "Orange"]);
        target["AccentFill"] = Solid(own || !dark ? extra[own ? accent : "Green"] : Color.FromRgb(0xB8, 0xDE, 0x9C));
        target["AccentFillText"] = Solid(!dark ? Colors.White : own ? Color.FromRgb(0x1B, 0x22, 0x25) : Color.FromRgb(0x1B, 0x2C, 0x18));
    }

    private static Brush Solid(Color color)
    {
        SolidColorBrush brush = new SolidColorBrush(color);
        brush.Freeze();
        return brush;
    }
}
