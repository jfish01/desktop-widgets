public sealed class QuotaDisplayRow
{
    public QuotaDisplayRow(string window, string percentageText, string resetText, double barValue, object accent)
    {
        Window = window;
        PercentageText = percentageText;
        ResetText = resetText;
        BarValue = barValue;
        Accent = accent;
    }

    public string Window { get; private set; }
    public string PercentageText { get; private set; }
    public string ResetText { get; private set; }
    public double BarValue { get; private set; }
    public object Accent { get; private set; }
}
