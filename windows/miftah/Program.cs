// «مفتاح الإعلانات» لويندوز: يفتح اللوحة في نافذة تطبيق مستقلة من Edge (أو Chrome)
// تسجيل الدخول بجوجل يعمل فيها لأنها متصفح حقيقي، وتصل التحديثات فورًا من الموقع.
using System;
using System.Diagnostics;
using System.IO;
using System.Windows.Forms;
using Microsoft.Win32;

static class Program
{
    const string Url = "https://www.almaateeq.com/miftah/";

    [STAThread]
    static void Main()
    {
        var data = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "MiftahAds", "Profile");
        var args = $"--app={Url} --user-data-dir=\"{data}\" --window-size=480,900 --no-first-run --no-default-browser-check";
        foreach (var exe in new[] { "msedge.exe", "chrome.exe" })
        {
            var path = Find(exe);
            if (path == null) continue;
            try { Process.Start(new ProcessStartInfo(path, args) { UseShellExecute = false }); return; } catch { }
        }
        try { Process.Start(new ProcessStartInfo(Url) { UseShellExecute = true }); }
        catch { MessageBox.Show("افتح هذا الرابط في متصفحك:\n" + Url, "مفتاح الإعلانات"); }
    }

    static string Find(string exe)
    {
        foreach (var root in new[] { Registry.CurrentUser, Registry.LocalMachine })
        {
            try
            {
                using (var k = root.OpenSubKey(@"SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\" + exe))
                {
                    var v = k?.GetValue(null) as string;
                    if (!string.IsNullOrEmpty(v) && File.Exists(v.Trim('"'))) return v.Trim('"');
                }
            }
            catch { }
        }
        var pf = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86);
        var guess = exe == "msedge.exe" ? Path.Combine(pf, @"Microsoft\Edge\Application\msedge.exe") : Path.Combine(pf, @"Google\Chrome\Application\chrome.exe");
        return File.Exists(guess) ? guess : null;
    }
}
