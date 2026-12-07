using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net;
using System.Reflection;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Threading;
using Microsoft.Win32;

namespace Sept734
{
    // L'application : traduction fidèle d'Installateur.ps1 (mêmes noms de fonctions, en français).
    // Les opérations longues tournent sur le fil de l'interface et la font respirer (Rafraichir), comme avant.
    public static partial class Appli
    {
        public static readonly CultureInfo Inv = CultureInfo.InvariantCulture;
        public static readonly CultureInfo Fr = CultureInfo.GetCultureInfo("fr-FR");
        public static readonly UTF8Encoding Utf8SansBom = new UTF8Encoding(false);
        public static readonly UTF8Encoding Utf8Bom = new UTF8Encoding(true);

        public static string AppData => Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
        public static string LocalAppData => Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        public static string Temp => Path.GetTempPath();

        public static readonly string DossierParam = Path.Combine(AppData, "InstallateurPacksGFX");
        public static readonly string FichierConfigCache = Path.Combine(DossierParam, "config-distante.json");
        public static readonly string FichierParam = Path.Combine(DossierParam, "parametres.json");
        public static readonly string FichierReglages = Path.Combine(AppData, @"CitizenFX\gta5_settings.xml");
        public static readonly string DossierSauvRegl = Path.Combine(DossierParam, "sauvegardes-reglages");
        public static readonly string DossierTelechargements = Path.Combine(LocalAppData, @"7734\telechargements");
        public static readonly string DossierArchives = Path.Combine(LocalAppData, @"7734\packs-gardes");
        public static readonly string DossierCacheImages = Path.Combine(LocalAppData, @"7734\images");
        public const string NomEtat = "_packs_graphiques";
        public const int MaxArchives = 3;
        public const long EspaceMinArchives = 15L << 30;
        public const long Go = 1L << 30, Mo = 1L << 20, Ko = 1L << 10;

        public sealed class DossierCache { public string Nom, Libelle, Desc; }
        public static readonly DossierCache[] DossiersCache =
        {
            new DossierCache { Nom = "cache", Libelle = "Cache général", Desc = "Fichiers temporaires de FiveM" },
            new DossierCache { Nom = "server-cache", Libelle = "Cache des serveurs", Desc = "Ressources téléchargées des serveurs" },
            new DossierCache { Nom = "server-cache-priv", Libelle = "Cache serveurs (privé)", Desc = "Textures, véhicules et maps des serveurs" },
        };

        // État global (les $Script: d'avant)
        public static Window Fenetre;
        public static bool Occupe;
        public static bool DemandeArret, ArretPossible;
        public static long TestCoupureApres;
        public static JObj Config;
        public static string TexteConfig;
        public static bool ConfigDuCache;
        public static string CheminFiveM;
        public static string VersionApp;
        public static string NomOperation;

        // Interface de progression (carte de progression)
        public static TextBox UiLog;
        public static ProgressBar UiBarre;
        public static TextBlock UiStatut, UiEta;

        // ---------------------------------------------------------------- Ressources embarquées
        public static Stream Ressource(string nom) => Assembly.GetExecutingAssembly().GetManifestResourceStream(nom);
        public static bool RessourceExiste(string nom) => Assembly.GetExecutingAssembly().GetManifestResourceInfo(nom) != null;
        public static string TexteRessource(string nom)
        {
            using (var s = Ressource(nom)) { if (s == null) return null; using (var r = new StreamReader(s, Encoding.UTF8)) return r.ReadToEnd(); }
        }

        // ---------------------------------------------------------------- Utilitaires
        public static void Rafraichir()
        {
            Fenetre?.Dispatcher.Invoke(new Action(() => { }), DispatcherPriority.Background);
        }

        public static void Journal(string message)
        {
            string ligne = $"[{DateTime.Now:HH:mm:ss}] {message}";
            if (UiLog != null) { UiLog.AppendText(ligne + "\r\n"); UiLog.ScrollToEnd(); Rafraichir(); }
            else Debug.WriteLine(ligne);
        }

        public static void Progression(double pourcent, string texte, string eta = "")
        {
            if (UiBarre == null) return;
            UiBarre.Value = Math.Max(0, Math.Min(100, pourcent));
            if (!string.IsNullOrEmpty(texte)) UiStatut.Text = texte;
            if (UiEta != null) UiEta.Text = eta ?? "";
            if (C.BtnArreter != null) C.BtnArreter.Visibility = ArretPossible ? Visibility.Visible : Visibility.Collapsed;
            Rafraichir();
        }

        public static string FormatDuree(double s)
        {
            if (s < 0 || double.IsInfinity(s) || double.IsNaN(s)) return "";
            if (s < 45) return "Moins d'une minute restante";
            if (s < 3600) return $"Environ {Math.Max(1, Math.Round(s / 60))} min restantes";
            double h = Math.Floor(s / 3600), m = Math.Round((s % 3600) / 60);
            return $"Environ {h} h {m:00} restantes";
        }

        public static string FormatTaille(double o)
        {
            if (o >= Go) return (o / Go).ToString("N2", Fr) + " Go";
            if (o >= Mo) return (o / Mo).ToString("N1", Fr) + " Mo";
            return (o / Ko).ToString("N0", Fr) + " Ko";
        }

        public static bool ValeurEgale(string a, string b)
        {
            if (double.TryParse(a, NumberStyles.Float, Inv, out var da) && double.TryParse(b, NumberStyles.Float, Inv, out var db)) return Math.Abs(da - db) < 0.001;
            return string.Equals(a, b, StringComparison.OrdinalIgnoreCase);
        }

        public static string DriveId(string lien)
        {
            if (string.IsNullOrEmpty(lien)) return null;
            if (lien.Contains("/folders/")) throw new Exception("Le lien est un DOSSIER Google Drive. Il faut le lien d'un FICHIER (.zip) partagé.");
            var m = Regex.Match(lien, "/d/([a-zA-Z0-9_-]{10,})"); if (m.Success) return m.Groups[1].Value;
            m = Regex.Match(lien, "[?&]id=([a-zA-Z0-9_-]{10,})"); if (m.Success) return m.Groups[1].Value;
            if (Regex.IsMatch(lien, "^[a-zA-Z0-9_-]{10,}$")) return lien;
            return null;
        }

        public static string DriveIdSur(string lien) { try { return DriveId(lien); } catch { return null; } }

        public static string ChaineSure(string s) => s ?? "";

        // ---------------------------------------------------------------- Réglages de l'application
        public static JObj Parametres()
        {
            try { if (File.Exists(FichierParam)) return Json.ParseObj(File.ReadAllText(FichierParam, Encoding.UTF8)); } catch { }
            return null;
        }

        public static void SetParametre(string nom, object valeur)
        {
            Directory.CreateDirectory(DossierParam);
            var p = Parametres() ?? new JObj();
            p[nom] = valeur;
            File.WriteAllText(FichierParam, Json.Ecrire(p), Utf8Bom);
        }

        // ---------------------------------------------------------------- Web
        static Appli()
        {
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
        }

        public static string TexteWeb(string url, int delaiMs = 5000)
        {
            var req = (HttpWebRequest)WebRequest.Create(url);
            req.UserAgent = "7734-PacksGFX";
            req.Accept = "application/vnd.github+json, application/json, */*";
            req.Timeout = delaiMs; req.ReadWriteTimeout = delaiMs;
            using (var resp = req.GetResponse())
            using (var r = new StreamReader(resp.GetResponseStream(), Encoding.UTF8)) return r.ReadToEnd();
        }

        public sealed class MiseAJour { public string Version, Url, Notes; public long Taille; }

        public static MiseAJour MiseAJourDisponible(string depot, string versionActuelle)
        {
            if (string.IsNullOrEmpty(depot) || string.IsNullOrEmpty(versionActuelle)) return null;
            JObj r;
            try { r = Json.ParseObj(TexteWeb($"https://api.github.com/repos/{depot}/releases/latest", 5000)); } catch { return null; }
            string v = r.S("tag_name").TrimStart('v', 'V');
            try { if (new Version(v) <= new Version(versionActuelle)) return null; } catch { return null; }
            var asset = r.Objets("assets").FirstOrDefault(a => Regex.IsMatch(a.S("name"), @"Setup.*\.exe$", RegexOptions.IgnoreCase));
            if (asset == null) return null;
            return new MiseAJour { Version = v, Url = asset.S("browser_download_url"), Taille = (long)asset.N("size"), Notes = r.S("body") };
        }

        public static void ReceiveFichier(string url, string destination, string libelle)
        {
            var req = (HttpWebRequest)WebRequest.Create(url);
            req.UserAgent = "7734-PacksGFX";
            req.Timeout = 30000; req.ReadWriteTimeout = 60000;
            long total, recu = 0;
            using (var resp = req.GetResponse())
            {
                total = resp.ContentLength;
                using (var entree = resp.GetResponseStream())
                using (var sortie = File.Create(destination))
                {
                    var tampon = new byte[131072]; int n;
                    var chrono = Stopwatch.StartNew(); long dernier = -1000;
                    while ((n = entree.Read(tampon, 0, tampon.Length)) > 0)
                    {
                        sortie.Write(tampon, 0, n); recu += n;
                        if (total > 0 && chrono.ElapsedMilliseconds - dernier >= 100)
                        {
                            dernier = chrono.ElapsedMilliseconds;
                            Progression(recu * 100.0 / total, $"{libelle}  ·  {FormatTaille(recu)} sur {FormatTaille(total)}");
                        }
                    }
                }
            }
            if (total > 0 && recu != total) throw new Exception("Téléchargement incomplet, réessayez.");
        }

        // ---------------------------------------------------------------- Configuration (packs.json)
        public static JObj ChargerConfig()
        {
            var config = Json.ParseObj(TexteRessource("packs.json") ?? throw new Exception("Fichier packs.json introuvable."));
            if (config.B("config_distante"))
            {
                // Dernière config reçue : ouverture immédiate, rafraîchie en arrière-plan une fois la fenêtre affichée
                try
                {
                    if (File.Exists(FichierConfigCache))
                    {
                        string texte = File.ReadAllText(FichierConfigCache, Encoding.UTF8);
                        var distante = ConfigDistante(texte, config);
                        if (distante != null) { TexteConfig = texte; ConfigDuCache = true; return distante; }
                    }
                }
                catch { }
                try
                {
                    string texte = TexteWeb(UrlConfigDistante(config), 4000);
                    var distante = ConfigDistante(texte, config);
                    if (distante != null) { TexteConfig = texte; SaveConfigCache(texte); return distante; }
                }
                catch { }
            }
            return config;
        }

        public static void SaveConfigCache(string texte)
        {
            try { Directory.CreateDirectory(DossierParam); File.WriteAllText(FichierConfigCache, texte, Utf8SansBom); } catch { }
        }

        public static string UrlConfigDistante(JObj config)
        {
            string url = config.S("config_distante");
            if (url == "") return null;
            string id = DriveIdSur(url);
            if (id != null && url.Contains("google.com")) url = $"https://drive.usercontent.google.com/download?id={id}&export=download";
            return url + (url.Contains("?") ? "&" : "?") + "t=" + DateTime.UtcNow.Ticks;
        }

        public static JObj ConfigDistante(string texte, JObj locale)
        {
            var distante = Json.ParseObj(texte);
            if (!distante.B("packs")) return null;
            foreach (var k in new[] { "depot_github", "config_distante", "serveur" })
                if (locale.B(k) && !distante.B(k)) distante[k] = locale[k];
            return distante;
        }

        // ---------------------------------------------------------------- FiveM et GTA V
        public static string ResoudreCheminFiveM(string chemin)
        {
            if (string.IsNullOrEmpty(chemin)) return null;
            chemin = chemin.TrimEnd('\\');
            if (Directory.Exists(Path.Combine(chemin, "citizen"))) return chemin;
            string sous = Path.Combine(chemin, "FiveM.app");
            if (Directory.Exists(Path.Combine(sous, "citizen"))) return sous;
            return null;
        }

        public static string TrouverCheminFiveM()
        {
            var p = Parametres();
            if (p != null && p.B("chemin_fivem")) { var r = ResoudreCheminFiveM(p.S("chemin_fivem")); if (r != null) return r; }
            return ResoudreCheminFiveM(Path.Combine(LocalAppData, @"FiveM\FiveM.app"));
        }

        public static bool FiveMLance() => Process.GetProcesses().Any(p => { try { return p.ProcessName.StartsWith("FiveM", StringComparison.OrdinalIgnoreCase); } catch { return false; } });

        public static void VerifierFiveMFerme()
        {
            if (FiveMLance()) throw new Exception("FiveM est ouvert. Fermez complètement FiveM puis réessayez.");
        }

        public static string ResoudreCheminGta(string chemin)
        {
            if (string.IsNullOrEmpty(chemin)) return null;
            chemin = chemin.TrimEnd('\\');
            foreach (var exe in new[] { "GTA5.exe", "PlayGTAV.exe" }) if (File.Exists(Path.Combine(chemin, exe))) return chemin;
            return null;
        }

        public static string TrouverCheminGta(string fiveM)
        {
            var param = Parametres();
            if (param != null && param.B("chemin_gta")) { var p = ResoudreCheminGta(param.S("chemin_gta")); if (p != null) return p; }
            if (!string.IsNullOrEmpty(fiveM))
            {
                string ini = Path.Combine(fiveM, "CitizenFX.ini");
                if (File.Exists(ini))
                {
                    foreach (var l in File.ReadAllLines(ini, Encoding.UTF8))
                    {
                        var m = Regex.Match(l, @"^\s*IVPath\s*=\s*(.+?)\s*$");
                        if (m.Success && Directory.Exists(m.Groups[1].Value)) return m.Groups[1].Value.TrimEnd('\\');
                    }
                }
            }
            try
            {
                using (var k = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\WOW6432Node\Rockstar Games\Grand Theft Auto V"))
                {
                    var p = k?.GetValue("InstallFolder") as string;
                    if (!string.IsNullOrEmpty(p) && Directory.Exists(p)) return p.TrimEnd('\\');
                }
            }
            catch { }
            return null;
        }

        public static bool TestEcriture(string dossier)
        {
            try
            {
                string f = Path.Combine(dossier, ".packgfx_test_" + Guid.NewGuid().ToString("N"));
                File.WriteAllText(f, "x"); File.Delete(f);
                return true;
            }
            catch { return false; }
        }

        // Le dossier de GTA V est souvent dans Program Files : il faut alors les droits administrateur
        public static void VerifierEcriture(string dossier)
        {
            if (!string.IsNullOrEmpty(dossier) && Directory.Exists(dossier) && !TestEcriture(dossier)) throw new Exception("ADMIN_REQUIS");
        }

        public static long EspaceLibre(string chemin)
        {
            try { return new DriveInfo(Path.GetPathRoot(Path.GetFullPath(chemin))).AvailableFreeSpace; } catch { return long.MaxValue; }
        }

        public static void VerifierEspaceLibre(string dossier, double octets, string usage)
        {
            var lecteur = new DriveInfo(Path.GetPathRoot(Path.GetFullPath(dossier)));
            if (lecteur.AvailableFreeSpace < octets)
                throw new Exception($"Espace disque insuffisant sur {lecteur.Name} pour {usage} : il faut {FormatTaille(octets)}, il reste {FormatTaille(lecteur.AvailableFreeSpace)}. Libérez de la place (le nettoyage du cache peut aider) puis réessayez.");
        }

        public static string MaintenantTexte() => DateTime.Now.ToString("dd/MM/yyyy HH:mm", Inv);
    }
}
