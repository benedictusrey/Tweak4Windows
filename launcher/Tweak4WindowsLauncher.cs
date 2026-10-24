using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

internal static class Tweak4WindowsLauncher
{
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int MessageBox(IntPtr hWnd, string text, string caption, uint type);

    [STAThread]
    private static int Main(string[] args)
    {
        try
        {
            string baseDir = AppDomain.CurrentDomain.BaseDirectory;
            string scriptPath = Path.Combine(baseDir, "Tweak4Windows.ps1");
            string xamlPath = Path.Combine(baseDir, "Tweak4Windows.xaml");

            if (!File.Exists(scriptPath) || !File.Exists(xamlPath))
            {
                MessageBox(IntPtr.Zero,
                    "Tweak4Windows could not find its application files.\r\n\r\n" +
                    "Keep Tweak4Windows.exe in the same folder as Tweak4Windows.ps1, " +
                    "Tweak4Windows.xaml, and the lib and assets folders.\r\n\r\n" +
                    "Use the portable ZIP as a complete folder; do not copy only the EXE.",
                    "Tweak4Windows", 0x10);
                return 1;
            }

            string powershellPath = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.System),
                @"WindowsPowerShell\v1.0\powershell.exe");
            if (!File.Exists(powershellPath))
            {
                string windowsPath = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
                powershellPath = Path.Combine(windowsPath, @"System32\WindowsPowerShell\v1.0\powershell.exe");
            }
            if (!File.Exists(powershellPath))
            {
                powershellPath = "powershell.exe";
            }

            StringBuilder arguments = new StringBuilder();
            arguments.Append("-NoLogo -NoProfile -ExecutionPolicy Bypass -STA -File ");
            arguments.Append(QuoteArgument(scriptPath));
            foreach (string argument in args)
            {
                arguments.Append(' ');
                arguments.Append(QuoteArgument(argument));
            }

            ProcessStartInfo startInfo = new ProcessStartInfo();
            startInfo.FileName = powershellPath;
            startInfo.Arguments = arguments.ToString();
            startInfo.WorkingDirectory = baseDir;
            startInfo.UseShellExecute = false;
            startInfo.CreateNoWindow = (args.Length == 0);
            Process.Start(startInfo);
            return 0;
        }
        catch (Exception exception)
        {
            MessageBox(IntPtr.Zero,
                "Tweak4Windows could not start.\r\n\r\n" + exception.Message,
                "Tweak4Windows", 0x10);
            return 1;
        }
    }

    private static string QuoteArgument(string value)
    {
        if (string.IsNullOrEmpty(value)) { return "\"\""; }
        bool needsQuotes = value.IndexOfAny(new char[] { ' ', '\t', '"' }) >= 0;
        if (!needsQuotes) { return value; }

        StringBuilder quoted = new StringBuilder();
        quoted.Append('"');
        int backslashes = 0;
        foreach (char character in value)
        {
            if (character == '\\')
            {
                backslashes++;
                continue;
            }
            if (character == '"')
            {
                quoted.Append('\\', backslashes * 2 + 1);
                quoted.Append('"');
                backslashes = 0;
                continue;
            }
            if (backslashes > 0)
            {
                quoted.Append('\\', backslashes);
                backslashes = 0;
            }
            quoted.Append(character);
        }
        if (backslashes > 0)
        {
            quoted.Append('\\', backslashes * 2);
        }
        quoted.Append('"');
        return quoted.ToString();
    }
}
