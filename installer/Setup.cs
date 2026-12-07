// Installer for "Photos: phone <-> PC". Built with the csc.exe that ships with Windows (C# 5).
// Run without arguments to install, with /uninstall to remove.
// Language: Russian on a Russian-language Windows, English everywhere else.
using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Net;
using System.Reflection;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("Photos: phone <-> PC")]
[assembly: AssemblyProduct("Photos: phone <-> PC")]
[assembly: AssemblyDescription("Send photos between Windows and a phone over Wi-Fi in original quality")]
[assembly: AssemblyVersion("1.0.0.0")]
[assembly: AssemblyFileVersion("1.0.0.0")]

class Text
{
    public string AppName, StartFolder, ToPhone, FromPhone;
    public string AskInstall, Done, AskUninstall, Removed, Failed;
    public string DescTo, DescFrom, DescSendTo, DescMenuTo;
}

static class Setup
{
    const string UninstallKey = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\PhonePhotosTransfer";
    static readonly string[] Payload = { "send.ps1", "phone.html", "pc.html", "app.ico" };
    // shortcut names used by any version, so reinstall/uninstall cleans all of them
    static readonly string[] AllShortcutNames = { "На iPhone.lnk", "С iPhone.lnk", "На телефон.lnk", "С телефона.lnk", "To phone.lnk", "From phone.lnk" };
    static readonly string[] AllStartFolders = { "Фото телефон-ПК", "Photos phone-PC" };

    static Text T;
    static bool Quiet;

    static bool Ask(string msg)
    {
        return Quiet || MessageBox.Show(msg, T.AppName, MessageBoxButtons.OKCancel, MessageBoxIcon.Question) == DialogResult.OK;
    }
    static void Info(string msg)
    {
        if (!Quiet) MessageBox.Show(msg, T.AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
    }

    static Text MakeText()
    {
        string lang = CultureInfo.CurrentUICulture.TwoLetterISOLanguageName;
        bool ru = false; // always English
        var t = new Text();
        if (ru)
        {
            t.AppName = "Фото: телефон ⇄ ПК";
            t.StartFolder = "Фото телефон-ПК";
            t.ToPhone = "На телефон.lnk";
            t.FromPhone = "С телефона.lnk";
            t.AskInstall =
                "Установить «{0}»?\n\n" +
                "Программа передаёт фото и видео между этим компьютером и телефоном (iPhone или Android) по Wi-Fi, без потери качества.\n" +
                "На рабочем столе появятся два значка: «На телефон» и «С телефона».\n\n" +
                "Права администратора не нужны.";
            t.Done =
                "Готово!\n\n" +
                "С КОМПЬЮТЕРА НА ТЕЛЕФОН\n" +
                "Перетащите фото на значок «На телефон» на рабочем столе\n" +
                "(или правый клик → Показать дополнительные параметры → Отправить → На телефон).\n" +
                "Наведите камеру телефона на QR-код и нажмите на ссылку.\n" +
                "iPhone: нажмите и удерживайте фото → «Сохранить в Фото».\n" +
                "Android: «Скачать все».\n\n" +
                "С ТЕЛЕФОНА НА КОМПЬЮТЕР\n" +
                "Откройте значок «С телефона», отсканируйте QR-код,\n" +
                "нажмите «Выбрать фото и отправить». Фото попадут в Изображения → «С телефона».\n\n" +
                "Важно: телефон и компьютер должны быть в одной Wi-Fi сети.\n" +
                "При первом запуске Windows спросит доступ к сети — нажмите «Разрешить».\n\n" +
                "Удалить: Параметры → Приложения → «{0}».";
            t.AskUninstall = "Удалить «{0}»?\n\nПолученные с телефона фото (в папке «Изображения») останутся.";
            t.Removed = "Удалено.";
            t.Failed = "Не получилось: ";
            t.DescTo = "Перетащите сюда фото, чтобы отправить их на телефон";
            t.DescFrom = "Принять фото с телефона на компьютер";
            t.DescSendTo = "Отправить на телефон";
            t.DescMenuTo = "Выбрать фото и отправить на телефон";
        }
        else
        {
            t.AppName = "Photos: phone ⇄ PC";
            t.StartFolder = "Photos phone-PC";
            t.ToPhone = "To phone.lnk";
            t.FromPhone = "From phone.lnk";
            t.AskInstall =
                "Install “{0}”?\n\n" +
                "It sends photos and videos between this computer and a phone (iPhone or Android) over Wi-Fi, in original quality.\n" +
                "Two icons will appear on the desktop: “To phone” and “From phone”.\n\n" +
                "No administrator rights needed.";
            t.Done =
                "All set!\n\n" +
                "COMPUTER → PHONE\n" +
                "Drag photos onto the “To phone” icon on the desktop\n" +
                "(or right-click → Show more options → Send to → To phone).\n" +
                "Point the phone camera at the QR code and tap the link.\n" +
                "iPhone: touch and hold a photo → “Save to Photos”.\n" +
                "Android: “Download all”.\n\n" +
                "PHONE → COMPUTER\n" +
                "Open the “From phone” icon, scan the QR code,\n" +
                "tap “Choose photos and send”. Photos land in Pictures → “From phone”.\n\n" +
                "Important: the phone and the computer must be on the same Wi-Fi.\n" +
                "On first use Windows asks about network access — click “Allow”.\n\n" +
                "To uninstall: Settings → Apps → “{0}”.";
            t.AskUninstall = "Uninstall “{0}”?\n\nPhotos received from the phone (in the Pictures folder) are kept.";
            t.Removed = "Uninstalled.";
            t.Failed = "Something went wrong: ";
            t.DescTo = "Drop photos here to send them to your phone";
            t.DescFrom = "Receive photos from your phone";
            t.DescSendTo = "Send to phone";
            t.DescMenuTo = "Choose photos and send them to your phone";
        }
        return t;
    }

    static string InstallDir
    {
        get { return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", "PhonePhotos"); }
    }
    static string Programs { get { return Environment.GetFolderPath(Environment.SpecialFolder.Programs); } }
    static string Desktop { get { return Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory); } }
    static string SendTo { get { return Environment.GetFolderPath(Environment.SpecialFolder.SendTo); } }

    [STAThread]
    static void Main(string[] args)
    {
        Application.EnableVisualStyles();
        T = MakeText();
        bool uninstall = false;
        foreach (string a in args)
        {
            string x = a.Trim().ToLowerInvariant();
            if (x == "/uninstall") uninstall = true;
            if (x == "/quiet") Quiet = true;
        }
        try
        {
            if (uninstall) Uninstall(); else Install();
        }
        catch (Exception e)
        {
            MessageBox.Show(T.Failed + e.Message, T.AppName, MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
    }

    static void Install()
    {
        if (!Ask(string.Format(T.AskInstall, T.AppName))) return;

        StopServer();
        RemoveShortcuts();
        string dir = InstallDir;
        Directory.CreateDirectory(dir);
        var asm = Assembly.GetExecutingAssembly();
        foreach (string name in Payload)
        {
            using (Stream src = asm.GetManifestResourceStream(name))
            using (FileStream dst = File.Create(Path.Combine(dir, name)))
            {
                src.CopyTo(dst);
            }
        }
        string uninstaller = Path.Combine(dir, "uninstall.exe");
        if (!string.Equals(Path.GetFullPath(Application.ExecutablePath), Path.GetFullPath(uninstaller), StringComparison.OrdinalIgnoreCase))
            File.Copy(Application.ExecutablePath, uninstaller, true);

        string script = Path.Combine(dir, "send.ps1");
        string icon = Path.Combine(dir, "app.ico");
        string toArgs = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\"";
        string fromArgs = toArgs + " --receive";
        string menu = Path.Combine(Programs, T.StartFolder);

        Directory.CreateDirectory(menu);
        MakeShortcut(Path.Combine(Desktop, T.ToPhone), toArgs, icon, T.DescTo);
        MakeShortcut(Path.Combine(Desktop, T.FromPhone), fromArgs, icon, T.DescFrom);
        MakeShortcut(Path.Combine(SendTo, T.ToPhone), toArgs, icon, T.DescSendTo);
        MakeShortcut(Path.Combine(menu, T.ToPhone), toArgs, icon, T.DescMenuTo);
        MakeShortcut(Path.Combine(menu, T.FromPhone), fromArgs, icon, T.DescFrom);

        using (RegistryKey k = Registry.CurrentUser.CreateSubKey(UninstallKey))
        {
            k.SetValue("DisplayName", T.AppName);
            k.SetValue("DisplayVersion", "1.0");
            k.SetValue("Publisher", T.AppName);
            k.SetValue("DisplayIcon", icon);
            k.SetValue("InstallLocation", dir);
            k.SetValue("UninstallString", "\"" + uninstaller + "\" /uninstall");
            k.SetValue("NoModify", 1, RegistryValueKind.DWord);
            k.SetValue("NoRepair", 1, RegistryValueKind.DWord);
            k.SetValue("EstimatedSize", 100, RegistryValueKind.DWord);
        }

        Info(string.Format(T.Done, T.AppName));
    }

    static void Uninstall()
    {
        if (!Ask(string.Format(T.AskUninstall, T.AppName))) return;

        StopServer();
        RemoveShortcuts();
        Registry.CurrentUser.DeleteSubKeyTree(UninstallKey, false);

        string dir = InstallDir;
        foreach (string name in Payload)
        {
            string p = Path.Combine(dir, name);
            if (File.Exists(p)) File.Delete(p);
        }
        // uninstall.exe may be the running file: remove the folder a moment after we exit
        var psi = new ProcessStartInfo("cmd.exe", "/c ping 127.0.0.1 -n 3 > nul & rmdir /s /q \"" + dir + "\"");
        psi.WindowStyle = ProcessWindowStyle.Hidden;
        psi.CreateNoWindow = true;
        psi.UseShellExecute = false;
        Process.Start(psi);

        Info(T.Removed);
    }

    // removes only shortcuts that point at powershell (ours), never a user's own file with the same name
    static void RemoveShortcuts()
    {
        foreach (string folder in new[] { Desktop, SendTo })
            foreach (string name in AllShortcutNames)
                DeleteIfOurs(Path.Combine(folder, name));
        foreach (string sub in AllStartFolders)
        {
            string menu = Path.Combine(Programs, sub);
            if (!Directory.Exists(menu)) continue;
            foreach (string name in AllShortcutNames) DeleteIfOurs(Path.Combine(menu, name));
            if (Directory.GetFileSystemEntries(menu).Length == 0) Directory.Delete(menu);
        }
    }

    static void DeleteIfOurs(string path)
    {
        if (!File.Exists(path)) return;
        try
        {
            Type shellType = Type.GetTypeFromProgID("WScript.Shell");
            dynamic shell = Activator.CreateInstance(shellType);
            dynamic lnk = shell.CreateShortcut(path);
            string target = (string)lnk.TargetPath;
            string args = (string)lnk.Arguments;
            if (target.EndsWith("powershell.exe", StringComparison.OrdinalIgnoreCase) && args.Contains("send.ps1"))
                File.Delete(path);
        }
        catch { }
    }

    static void StopServer()
    {
        try
        {
            var req = (HttpWebRequest)WebRequest.Create("http://127.0.0.1:8765/stop");
            req.Timeout = 1500;
            using (req.GetResponse()) { }
        }
        catch { }
    }

    static void MakeShortcut(string path, string args, string icon, string description)
    {
        Type shellType = Type.GetTypeFromProgID("WScript.Shell");
        dynamic shell = Activator.CreateInstance(shellType);
        dynamic lnk = shell.CreateShortcut(path);
        lnk.TargetPath = Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe");
        lnk.Arguments = args;
        lnk.WorkingDirectory = InstallDir;
        lnk.IconLocation = icon + ",0";
        lnk.Description = description;
        lnk.WindowStyle = 7;
        lnk.Save();
    }
}
