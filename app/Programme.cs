using System;
using System.IO;
using System.IO.Pipes;
using System.Linq;
using System.Security;
using System.Security.AccessControl;
using System.Security.Principal;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Markup;
using System.Windows.Threading;

namespace Sept734
{
    public static class Programme
    {
        const string NomMutex = @"Local\Installateur7734PacksGFX";
        const string NomTube = "Installateur7734PacksGFX";

        // /demarrage : lancé par Windows à l'ouverture de session (tâche planifiée), l'appli reste dans la zone de notification
        public static bool AuDemarrage;
        // /capture <fichier.png> [page] : rend la fenêtre dans un PNG puis quitte (vérification visuelle)
        public static string Capture, CapturePage;

        [STAThread]
        public static int Main(string[] args)
        {
            AuDemarrage = args.Any(a => a.Equals("/demarrage", StringComparison.OrdinalIgnoreCase));
            int ic = Array.FindIndex(args, a => a.Equals("/capture", StringComparison.OrdinalIgnoreCase));
            if (ic >= 0 && ic + 1 < args.Length) { Capture = args[ic + 1]; if (ic + 2 < args.Length) CapturePage = args[ic + 2]; }
            using (var mutex = new Mutex(true, NomMutex, out bool premier))
            {
                if (!premier && Capture == null)
                {
                    // Déjà ouverte (souvent cachée dans la zone de notification) : on lui demande de se montrer
                    if (!AuDemarrage) DemanderAffichage();
                    return 0;
                }
                try { BarreDesTaches.DefinirIdentite("7734.PacksGFX"); } catch { }
                var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
                app.DispatcherUnhandledException += (s, e) =>
                {
                    Appli.JournalErreur(e.Exception);
                    MessageBox.Show("Erreur inattendue : " + e.Exception.Message, "7734", MessageBoxButton.OK, MessageBoxImage.Error);
                    e.Handled = true;
                };
                EcouterDemandesAffichage(app.Dispatcher);
                app.Startup += (s, e) =>
                {
                    try { Interface.Demarrer(); }
                    catch (Exception ex)
                    {
                        Appli.JournalErreur(ex);
                        MessageBox.Show("7734 n'a pas pu démarrer : " + ex.Message, "7734", MessageBoxButton.OK, MessageBoxImage.Error);
                        app.Shutdown(1);
                    }
                };
                return app.Run();
            }
        }

        // ---- Une seule instance : la seconde envoie « montrer » à la première par un tube nommé
        static void DemanderAffichage()
        {
            try
            {
                using (var t = new NamedPipeClientStream(".", NomTube, PipeDirection.Out))
                {
                    t.Connect(1500);
                    var b = Encoding.UTF8.GetBytes("montrer");
                    t.Write(b, 0, b.Length);
                }
            }
            catch { }
        }

        static void EcouterDemandesAffichage(Dispatcher d)
        {
            var th = new Thread(() =>
            {
                while (true)
                {
                    try
                    {
                        using (var t = NouveauTube())
                        {
                            t.WaitForConnection();
                            var b = new byte[64];
                            int n = t.Read(b, 0, b.Length);
                            string cmd = Encoding.UTF8.GetString(b, 0, n);
                            // « quitter » / « desinstaller » : envoyés par 7734 Setup (non administrateur) avant de remplacer ou retirer l'appli
                            if (cmd == "montrer") d.BeginInvoke(new Action(Interface.Montrer));
                            else if (cmd == "quitter") d.BeginInvoke(new Action(() => Interface.QuitterPourSetup(false)));
                            else if (cmd == "desinstaller") d.BeginInvoke(new Action(() => Interface.QuitterPourSetup(true)));
                        }
                    }
                    catch { Thread.Sleep(500); }
                }
            }) { IsBackground = true, Name = "Tube 7734" };
            th.Start();
        }

        // L'appli tourne en administrateur : sans règle explicite, le setup (lancé sans droits) ne pourrait pas lui écrire
        static NamedPipeServerStream NouveauTube()
        {
            try
            {
                var sec = new PipeSecurity();
                var moi = WindowsIdentity.GetCurrent().User;
                sec.AddAccessRule(new PipeAccessRule(moi, PipeAccessRights.FullControl, AccessControlType.Allow));
                sec.AddAccessRule(new PipeAccessRule(new SecurityIdentifier(WellKnownSidType.LocalSystemSid, null), PipeAccessRights.FullControl, AccessControlType.Allow));
                return new NamedPipeServerStream(NomTube, PipeDirection.In, 1, PipeTransmissionMode.Byte, PipeOptions.None, 0, 0, sec);
            }
            catch { return new NamedPipeServerStream(NomTube, PipeDirection.In, 1); }
        }

        // Fenêtre principale depuis Fenetre.xaml (couleur d'accent et titre de packs.json)
        public static Window ChargerFenetre(string accent, string titre)
        {
            string xaml = Appli.TexteRessource("Fenetre.xaml") ?? throw new Exception("Interface introuvable (Fenetre.xaml).");
            xaml = xaml.Replace("__ACCENT__", accent).Replace("__TITRE__", SecurityElement.Escape(titre)).Replace("{StaticResource Accent}", "{DynamicResource Accent}");
            return (Window)XamlReader.Parse(xaml);
        }
    }
}
