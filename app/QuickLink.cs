using System.ComponentModel;

public sealed class QuickLink : INotifyPropertyChanged
{
    private string name = "";
    private string path = "";

    public event PropertyChangedEventHandler PropertyChanged;

    public int Number { get; set; }
    public string Kind { get; set; }
    public string Title { get; set; }
    public string Detail { get; set; }
    public string NameLabel { get { return "Name of link " + Number; } }
    public string PathLabel { get { return "Path of link " + Number; } }

    public string Name
    {
        get { return name; }
        set { name = value ?? ""; Notify("Name"); }
    }

    public string Path
    {
        get { return path; }
        set { path = value ?? ""; Notify("Path"); }
    }

    private void Notify(string property)
    {
        PropertyChangedEventHandler handler = PropertyChanged;
        if (handler != null) handler(this, new PropertyChangedEventArgs(property));
    }
}
