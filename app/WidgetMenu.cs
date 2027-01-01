using System;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Markup;

// The menu for a right-click on a widget.
public static class WidgetMenu
{
    // The colors come from the theme: see WidgetTheme.cs.
    private const string Style = @"<ResourceDictionary xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'>
  <Style TargetType='ContextMenu'>
    <Setter Property='Foreground' Value='{DynamicResource Text}'/>
    <Setter Property='FontFamily' Value='Segoe UI'/>
    <Setter Property='FontSize' Value='13'/>
    <Setter Property='HasDropShadow' Value='True'/>
    <Setter Property='Template'><Setter.Value>
      <ControlTemplate TargetType='ContextMenu'>
        <Border Background='{DynamicResource Field}' BorderBrush='{DynamicResource Outline}' BorderThickness='1' CornerRadius='6' Padding='4' MinWidth='190'>
          <ItemsPresenter KeyboardNavigation.DirectionalNavigation='Cycle'/>
        </Border>
      </ControlTemplate>
    </Setter.Value></Setter>
  </Style>
  <Style TargetType='MenuItem'>
    <Setter Property='Foreground' Value='{DynamicResource Text}'/>
    <Setter Property='Template'><Setter.Value>
      <ControlTemplate TargetType='MenuItem'>
        <Border x:Name='Face' Background='Transparent' CornerRadius='4' Padding='6,5,14,5'>
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition Width='20'/><ColumnDefinition Width='*'/></Grid.ColumnDefinitions>
            <Path x:Name='Tick' Data='M 1 5 L 4.5 8.5 L 11 1' Stroke='{DynamicResource Text}' StrokeThickness='1.6'
                  HorizontalAlignment='Left' VerticalAlignment='Center' Visibility='Hidden'/>
            <ContentPresenter Grid.Column='1' ContentSource='Header' VerticalAlignment='Center'/>
          </Grid>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property='IsChecked' Value='True'><Setter TargetName='Tick' Property='Visibility' Value='Visible'/></Trigger>
          <Trigger Property='IsHighlighted' Value='True'><Setter TargetName='Face' Property='Background' Value='{DynamicResource Highlight}'/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value></Setter>
  </Style>
  <Style x:Key='{x:Static MenuItem.SeparatorStyleKey}' TargetType='Separator'>
    <Setter Property='Template'><Setter.Value>
      <ControlTemplate TargetType='Separator'><Border Height='1' Margin='6,4' Background='{DynamicResource Divider}'/></ControlTemplate>
    </Setter.Value></Setter>
  </Style>
</ResourceDictionary>";

    public static void Attach(Window window)
    {
        ContextMenu menu = new ContextMenu();
        menu.Resources = (ResourceDictionary)XamlReader.Parse(Style);
        menu.Style = (Style)menu.Resources[typeof(ContextMenu)];
        window.ContextMenu = menu;
        Fill(menu, window);
        window.ContextMenuOpening += delegate { Fill(menu, window); };
    }

    private static void Fill(ContextMenu menu, Window window)
    {
        string title = window.Title;
        // A menu is not part of the window, so it needs its own copy of the colors.
        foreach (string name in WidgetTheme.Names)
            if (window.Resources.Contains(name)) menu.Resources[name] = window.Resources[name];
        menu.Items.Clear();
        Add(menu, title + (title.EndsWith("settings", StringComparison.Ordinal) ? " options" : " settings"), false, delegate { WidgetControl.OpenSettings(title); });
        Add(menu, "Turn off", false, delegate { WidgetControl.TurnOff(title); });
        menu.Items.Add(new Separator());
        foreach (string[] entry in WidgetSettings.Widgets)
        {
            string other = entry[0];
            Add(menu, other, WidgetControl.IsOpen(other), delegate { WidgetControl.Toggle(other); });
        }
        menu.Items.Add(new Separator());
        Add(menu, "All settings", false, delegate { WidgetControl.OpenSettings(null); });
    }

    private static void Add(ContextMenu menu, string text, bool ticked, Action action)
    {
        MenuItem item = new MenuItem();
        item.Header = text;
        item.IsChecked = ticked;
        item.Click += delegate
        {
            try { action(); }
            catch (Exception error) { MessageBox.Show(error.Message, "Desktop widgets", MessageBoxButton.OK, MessageBoxImage.Error); }
        };
        menu.Items.Add(item);
    }
}
