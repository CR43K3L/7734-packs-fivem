using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("Installation de 7734")]
[assembly: AssemblyProduct("7734 - Packs graphiques FiveM")]
[assembly: AssemblyCompany("7734")]

static class SetupLanceur
{
    [STAThread]
    static int Main(string[] args)
    {
        bool desinstaller = args.Any(a => a.Equals("/uninstall", StringComparison.OrdinalIgnoreCase));
        bool silencieux = args.Any(a => a.Equals("/silent", StringComparison.OrdinalIgnoreCase));
        bool depuisTemp = args.Any(a => a.Equals("/temp", StringComparison.OrdinalIgnoreCase));
        string moi = Application.ExecutablePath;

        // Un désinstalleur ne peut pas supprimer son propre dossier : il se relance depuis une copie temporaire
        if (desinstaller && !depuisTemp)
        {
            string copie = Path.Combine(Path.GetTempPath(), "Desinstaller-7734-" + Guid.NewGuid().ToString("N") + ".exe");
            File.Copy(moi, copie, true);
            Process.Start(copie, string.Join(" ", args) + " /temp");
            return 0;
        }

        int code = 1;
        using (Mutex verrou = new Mutex(false, @"Local\Setup7734PacksGFX"))
        {
            bool obtenu = false;
            try { obtenu = verrou.WaitOne(5000); } catch (AbandonedMutexException) { obtenu = true; }
            if (!obtenu)
            {
                MessageBox.Show("L'installation de 7734 est déjà en cours.", "7734", MessageBoxButtons.OK, MessageBoxIcon.Information);
                return 0;
            }
            try { code = Lancer(desinstaller, silencieux, moi); }
            finally { verrou.ReleaseMutex(); }
        }

        if (depuisTemp)
        {
            // La copie temporaire du désinstalleur se supprime elle-même juste après
            ProcessStartInfo del = new ProcessStartInfo("cmd.exe", "/c ping 127.0.0.1 -n 3 > nul & del /f /q \"" + moi + "\"");
            del.CreateNoWindow = true; del.UseShellExecute = false;
            try { Process.Start(del); } catch { }
        }
        return code;
    }

    static int Lancer(bool desinstaller, bool silencieux, string moi)
    {
        string dossier = Path.Combine(Path.GetTempPath(), "Setup7734_" + Guid.NewGuid().ToString("N"));
        try
        {
            Directory.CreateDirectory(dossier);
            Assembly asm = Assembly.GetExecutingAssembly();
            foreach (string nom in asm.GetManifestResourceNames())
            {
                using (Stream s = asm.GetManifestResourceStream(nom))
                using (FileStream f = File.Create(Path.Combine(dossier, nom)))
                {
                    s.CopyTo(f);
                }
            }
            string ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), @"WindowsPowerShell\v1.0\powershell.exe");
            string arguments = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + Path.Combine(dossier, "Setup.ps1") + "\"";
            if (desinstaller) arguments += " -Desinstaller";
            if (silencieux) arguments += " -Silencieux";
            ProcessStartInfo psi = new ProcessStartInfo(ps, arguments);
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.WorkingDirectory = dossier;
            psi.EnvironmentVariables["PACKGFX_SETUP"] = moi;
            int code;
            using (Process p = Process.Start(psi))
            {
                p.WaitForExit();
                code = p.ExitCode;
            }
            if (code == 10)
            {
                // Code 10 = "ouvrir 7734" : lancé ici, depuis son dossier d'installation, indépendamment du setup
                string dossierApp = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Programs\7734");
                ProcessStartInfo app = new ProcessStartInfo(Path.Combine(dossierApp, "7734.exe"));
                app.UseShellExecute = true;
                app.WorkingDirectory = dossierApp;
                try { Process.Start(app); } catch { }
                code = 0;
            }
            return code;
        }
        catch (Exception ex)
        {
            MessageBox.Show("Impossible de lancer l'installation : " + ex.Message, "7734", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
        finally
        {
            for (int i = 0; i < 10 && Directory.Exists(dossier); i++)
            {
                try { Directory.Delete(dossier, true); } catch { Thread.Sleep(300); }
            }
        }
    }
}
