using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("7734 - Packs graphiques FiveM")]
[assembly: AssemblyProduct("7734 - Packs graphiques FiveM")]
[assembly: AssemblyCompany("7734")]

static class Lanceur
{
    [STAThread]
    static int Main()
    {
        // Une seule fenêtre à la fois (deux installations en parallèle abîmeraient les fichiers).
        // On attend quelques secondes : lors d'une relance en administrateur, l'ancienne fenêtre est en train de se fermer.
        Mutex verrou;
        try { verrou = new Mutex(false, @"Local\Installateur7734PacksGFX"); }
        catch (UnauthorizedAccessException)
        {
            // Le verrou appartient à une instance lancée en administrateur
            DejaOuverte();
            return 0;
        }
        using (verrou)
        {
            bool obtenu = false;
            try { obtenu = verrou.WaitOne(8000); }
            catch (AbandonedMutexException) { obtenu = true; }
            if (!obtenu) { DejaOuverte(); return 0; }
            try { return Lancer(); }
            finally { verrou.ReleaseMutex(); }
        }
    }

    static void DejaOuverte()
    {
        MessageBox.Show("L'application 7734 est déjà ouverte.", "7734",
                        MessageBoxButtons.OK, MessageBoxIcon.Information);
    }

    static int Lancer()
    {
        string racine = Path.Combine(Path.GetTempPath(), "InstallateurPacksGFX_app");
        string dossier = Path.Combine(racine, Guid.NewGuid().ToString("N"));
        try
        {
            NettoyerAnciens(racine);

            // Extrait les ressources (script, packs.json, logo, images) dans un dossier propre à ce lancement
            Directory.CreateDirectory(dossier);
            Assembly asm = Assembly.GetExecutingAssembly();
            foreach (string nom in asm.GetManifestResourceNames())
            {
                string cible = Path.Combine(dossier, nom.Replace('/', '\\'));
                Directory.CreateDirectory(Path.GetDirectoryName(cible));
                using (Stream s = asm.GetManifestResourceStream(nom))
                using (FileStream f = File.Create(cible))
                {
                    s.CopyTo(f);
                }
            }
            string script = Path.Combine(dossier, "Installateur.ps1");

            string ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System),
                                     @"WindowsPowerShell\v1.0\powershell.exe");
            ProcessStartInfo psi = new ProcessStartInfo(ps,
                "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + script + "\"");
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.WorkingDirectory = dossier;
            // Permet au script de se relancer en administrateur via cet .exe
            psi.EnvironmentVariables["PACKGFX_EXE"] = Application.ExecutablePath;
            using (Process p = Process.Start(psi))
            {
                p.WaitForExit();
                return p.ExitCode;
            }
        }
        catch (Exception ex)
        {
            MessageBox.Show("Impossible de lancer l'installateur : " + ex.Message, "Erreur",
                            MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
        finally
        {
            // PowerShell peut garder ses fichiers ouverts un court instant après sa fermeture
            for (int i = 0; i < 10 && Directory.Exists(dossier); i++)
            {
                try { Directory.Delete(dossier, true); } catch { Thread.Sleep(300); }
            }
        }
    }

    static void NettoyerAnciens(string racine)
    {
        // Supprime les dossiers laissés par d'anciens lancements (et l'ancien format à plat)
        if (!Directory.Exists(racine)) return;
        foreach (string d in Directory.GetDirectories(racine))
        {
            try { Directory.Delete(d, true); } catch { }
        }
        foreach (string f in Directory.GetFiles(racine))
        {
            try { File.Delete(f); } catch { }
        }
    }
}
