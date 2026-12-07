using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;

namespace Sept734
{
    // Moteur d'installation : couches (sauvegardes), téléchargement Drive avec reprise, extraction, plan, installation
    public static partial class Appli
    {
        // ---------------------------------------------------------------- Couches d'installation (sauvegardes)
        // Chaque installation (pack ou mise à jour) est une "couche" avec sa propre sauvegarde des fichiers remplacés.
        // On les annule dans l'ordre inverse pour revenir exactement à l'état précédent.
        public sealed class Couche { public string Dossier; public JObj Etat; }

        public static List<Couche> Couches(string fiveM)
        {
            var res = new List<Couche>();
            if (string.IsNullOrEmpty(fiveM)) return res;
            string dEtat = Path.Combine(fiveM, NomEtat);
            // Migration de l'ancien format (une seule installation)
            string ancien = Path.Combine(dEtat, "installe.json");
            if (File.Exists(ancien))
            {
                string d = Path.Combine(dEtat, @"couches\0001");
                Directory.CreateDirectory(d);
                File.Move(ancien, Path.Combine(d, "installe.json"));
                string s = Path.Combine(dEtat, "sauvegarde");
                if (Directory.Exists(s)) Directory.Move(s, Path.Combine(d, "sauvegarde"));
            }
            string dc = Path.Combine(dEtat, "couches");
            if (!Directory.Exists(dc)) return res;
            foreach (var d in Directory.GetDirectories(dc).OrderBy(x => Path.GetFileName(x), StringComparer.OrdinalIgnoreCase))
            {
                string f = Path.Combine(d, "installe.json");
                if (File.Exists(f)) res.Add(new Couche { Dossier = d, Etat = Json.ParseObj(File.ReadAllText(f, Encoding.UTF8)) });
            }
            return res;
        }

        static string CheminCouche(string fiveM, JObj etat, string rel)
        {
            // Les fichiers destinés au dossier de GTA V sont notés "@gta\..." dans la sauvegarde
            if (rel.StartsWith(@"@gta\")) return Path.Combine(etat.S("chemin_gta"), rel.Substring(5));
            return Path.Combine(fiveM, rel);
        }

        static void SupprimerFichier(string p)
        {
            File.SetAttributes(p, FileAttributes.Normal);
            File.Delete(p);
        }

        public static void RestaurerCouche(string fiveM, string dossierCouche, JObj etat)
        {
            if (etat.B("chemin_gta")) VerifierEcriture(etat.S("chemin_gta"));
            string dSauv = Path.Combine(dossierCouche, "sauvegarde");
            var dossiers = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var o in etat.A("ajoutes"))
            {
                string rel = Json.Texte(o); if (rel == "") continue;
                string p = CheminCouche(fiveM, etat, rel);
                if (File.Exists(p)) SupprimerFichier(p);
                dossiers.Add(Path.GetDirectoryName(p));
            }
            foreach (var o in etat.A("remplaces"))
            {
                string rel = Json.Texte(o); if (rel == "") continue;
                string src = Path.Combine(dSauv, rel), dst = CheminCouche(fiveM, etat, rel);
                if (File.Exists(src))
                {
                    Directory.CreateDirectory(Path.GetDirectoryName(dst));
                    if (File.Exists(dst)) SupprimerFichier(dst);
                    // Déplacement (instantané sur le même disque) : la sauvegarde est supprimée juste après
                    File.Move(src, dst);
                }
            }
            // Supprime les dossiers devenus vides créés par l'installation
            string racineF = Path.GetFullPath(fiveM).TrimEnd('\\');
            string racineG = etat.B("chemin_gta") ? Path.GetFullPath(etat.S("chemin_gta")).TrimEnd('\\') : null;
            foreach (var d in dossiers.OrderByDescending(x => x.Length))
            {
                string racine = racineG != null && d.StartsWith(racineG + "\\", StringComparison.OrdinalIgnoreCase) ? racineG : racineF;
                string cur = d;
                while (!string.IsNullOrEmpty(cur) && cur.Length > racine.Length && Directory.Exists(cur) && Directory.GetFileSystemEntries(cur).Length == 0)
                {
                    Directory.Delete(cur);
                    cur = Path.GetDirectoryName(cur);
                }
            }
            Directory.Delete(dossierCouche, true);
        }

        public static void VerifierCouchesModifiables(string fiveM)
        {
            foreach (var c in Couches(fiveM)) if (c.Etat.B("chemin_gta")) VerifierEcriture(c.Etat.S("chemin_gta"));
        }

        public static bool RetirerDerniereCouche(string fiveM)
        {
            var couches = Couches(fiveM);
            if (couches.Count == 0) return false;
            var c = couches[couches.Count - 1];
            Journal($"Annulation de « {c.Etat.S("nom")} »…");
            RestaurerCouche(fiveM, c.Dossier, c.Etat);
            if (Couches(fiveM).Count == 0)
            {
                string dEtat = Path.Combine(fiveM, NomEtat);
                if (Directory.Exists(dEtat)) Directory.Delete(dEtat, true);
            }
            Journal($"« {c.Etat.S("nom")} » annulé, fichiers précédents restaurés.");
            return true;
        }

        public static void RetirerToutesCouches(string fiveM)
        {
            VerifierCouchesModifiables(fiveM);
            while (RetirerDerniereCouche(fiveM)) { }
        }

        static string NouveauDossierCouche(string fiveM)
        {
            string dCouches = Path.Combine(fiveM, NomEtat, "couches");
            Directory.CreateDirectory(dCouches);
            int max = 0;
            foreach (var d in Directory.GetDirectories(dCouches)) if (int.TryParse(Path.GetFileName(d), out int n) && n > max) max = n;
            return Path.Combine(dCouches, (max + 1).ToString("D4"));
        }

        // ---------------------------------------------------------------- Téléchargement (Google Drive, avec reprise)
        public static void VerifierPasArret()
        {
            if (DemandeArret) throw new OperationCanceledException("ARRET_DEMANDE");
        }

        public static void ReceiveFichierDrive(string lien, string destination)
        {
            // Les octets reçus sont gardés dans "<Destination>.part" : coupure réseau = nouvelle tentative,
            // appli fermée = la prochaine installation reprend
            string id = DriveId(lien) ?? throw new Exception($"Lien Google Drive invalide : {lien}");
            string partiel = destination + ".part";
            int coupures = 0;
            while (true)
            {
                try { ReceiveMorceauDrive(id, partiel); break; }
                catch (Exception ex) when (ex is WebException || ex is IOException)
                {
                    coupures++;
                    if (coupures > 5) throw new Exception("La connexion a coupé plusieurs fois. Relancez l'installation : le téléchargement reprendra là où il s'est arrêté.");
                    Journal($"Connexion interrompue ({ex.Message}). Reprise dans 3 s ({coupures}/5)…");
                    Progression(0, "Connexion interrompue, reprise automatique…");
                    var fin = DateTime.Now.AddSeconds(3);
                    while (DateTime.Now < fin) { Rafraichir(); VerifierPasArret(); System.Threading.Thread.Sleep(100); }
                }
            }
            if (File.Exists(destination)) File.Delete(destination);
            File.Move(partiel, destination);
        }

        public static void ReceiveMorceauDrive(string id, string partiel)
        {
            long deja = File.Exists(partiel) ? new FileInfo(partiel).Length : 0L;
            var cookies = new CookieContainer();
            string url = $"https://drive.usercontent.google.com/download?id={id}&export=download&confirm=t";
            for (int essai = 0; essai < 3; essai++)
            {
                var req = (HttpWebRequest)WebRequest.Create(url);
                req.CookieContainer = cookies;
                req.UserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64)";
                req.Timeout = 60000; req.ReadWriteTimeout = 120000;
                if (deja > 0) req.AddRange(deja);   // reprise : seulement la suite du fichier
                HttpWebResponse resp;
                try { resp = (HttpWebResponse)req.GetResponse(); }
                catch (WebException wex) when (wex.Response is HttpWebResponse r)
                {
                    int code = (int)r.StatusCode; r.Close();
                    if (code == 416) return;   // rien à reprendre : le fichier est déjà complet
                    // Refus de Google (fichier introuvable, non partagé...) : inutile de réessayer
                    throw new Exception($"Google Drive a refusé le téléchargement (code {code}). Fichier introuvable ou non partagé ?");
                }

                if ((resp.ContentType ?? "").StartsWith("text/html", StringComparison.OrdinalIgnoreCase))
                {
                    // Page d'avertissement Google Drive (gros fichier / analyse antivirus) : on soumet le formulaire
                    string html;
                    using (var lec = new StreamReader(resp.GetResponseStream())) html = lec.ReadToEnd();
                    resp.Close();
                    var form = Regex.Match(html, "<form[^>]*id=\"download-form\"[^>]*action=\"([^\"]+)\"", RegexOptions.IgnoreCase);
                    if (!form.Success) form = Regex.Match(html, "<form[^>]*action=\"([^\"]+)\"", RegexOptions.IgnoreCase);
                    if (!form.Success) throw new Exception("Google Drive n'a pas fourni le fichier. Vérifiez que le partage est « Tous les utilisateurs disposant du lien ». Le quota de téléchargement du fichier est peut-être dépassé : réessayez plus tard.");
                    string action = WebUtility.HtmlDecode(form.Groups[1].Value);
                    if (action.StartsWith("/")) action = "https://drive.usercontent.google.com" + action;
                    var prm = new List<string>();
                    foreach (Match tag in Regex.Matches(html, "<input[^>]*>", RegexOptions.IgnoreCase))
                    {
                        string t = tag.Value;
                        if (!t.Contains("type=\"hidden\"")) continue;
                        var n = Regex.Match(t, "name=\"([^\"]*)\""); var v = Regex.Match(t, "value=\"([^\"]*)\"");
                        if (n.Success) prm.Add(Uri.EscapeDataString(n.Groups[1].Value) + "=" + Uri.EscapeDataString(v.Success ? WebUtility.HtmlDecode(v.Groups[1].Value) : ""));
                    }
                    url = action + "?" + string.Join("&", prm);
                    continue;
                }

                long total; FileMode mode;
                if ((int)resp.StatusCode == 206)
                {
                    total = deja + resp.ContentLength; mode = FileMode.Append;
                    Journal($"Reprise du téléchargement à {FormatTaille(deja)} sur {FormatTaille(total)}");
                }
                else { deja = 0; total = resp.ContentLength; mode = FileMode.Create; }
                if (total > 0)
                {
                    try { VerifierEspaceLibre(partiel, (total - deja) + Go, "le téléchargement"); }
                    catch (Exception ex) { resp.Close(); throw new Exception(ex.Message); }
                    if (deja == 0) Journal($"Taille du pack : {FormatTaille(total)}");
                }
                long recu = 0, recuPrecedent = 0; double vitesseLissee = 0;
                var chrono = Stopwatch.StartNew(); long dernier = 0;
                ArretPossible = true;
                try
                {
                    using (var entree = resp.GetResponseStream())
                    using (var sortie = new FileStream(partiel, mode, FileAccess.Write))
                    {
                        var tampon = new byte[262144]; int n;
                        while ((n = entree.Read(tampon, 0, tampon.Length)) > 0)
                        {
                            sortie.Write(tampon, 0, n);
                            recu += n;
                            VerifierPasArret();
                            // Point d'accroche pour les tests : simule une coupure réseau
                            if (TestCoupureApres > 0 && recu >= TestCoupureApres) { TestCoupureApres = 0; throw new IOException("Coupure simulée"); }
                            if (chrono.ElapsedMilliseconds - dernier >= 120)
                            {
                                double dt = (chrono.ElapsedMilliseconds - dernier) / 1000.0;
                                dernier = chrono.ElapsedMilliseconds;
                                double instant = (recu - recuPrecedent) / Math.Max(0.001, dt); recuPrecedent = recu;
                                // Vitesse lissée : le temps restant ne saute pas d'une valeur à l'autre
                                vitesseLissee = vitesseLissee <= 0 ? instant : 0.15 * instant + 0.85 * vitesseLissee;
                                long fait = deja + recu;
                                if (total > 0)
                                {
                                    string eta = chrono.Elapsed.TotalSeconds >= 3 && vitesseLissee > 0 ? FormatDuree((total - fait) / vitesseLissee) : "Calcul du temps restant…";
                                    Progression(fait * 60.0 / total, $"Téléchargement  ·  {FormatTaille(fait)} sur {FormatTaille(total)}  ·  {FormatTaille(vitesseLissee)}/s", eta);
                                }
                                else Progression(30, $"Téléchargement  ·  {FormatTaille(fait)}  ·  {FormatTaille(vitesseLissee)}/s");
                            }
                        }
                    }
                }
                finally { ArretPossible = false; resp.Close(); }
                if (total > 0 && deja + recu < total) throw new IOException($"Téléchargement incomplet ({FormatTaille(deja + recu)} sur {FormatTaille(total)})");
                Journal($"Téléchargé : {FormatTaille(deja + recu)}");
                return;
            }
            throw new Exception("Impossible de récupérer le fichier depuis Google Drive après plusieurs tentatives.");
        }

        // ---------------------------------------------------------------- Extraction
        public static string TypeArchive(string fichier)
        {
            var b = new byte[6];
            using (var fs = File.OpenRead(fichier)) fs.Read(b, 0, 6);
            if (b[0] == 0x50 && b[1] == 0x4B) return "zip";
            if (b[0] == 0x52 && b[1] == 0x61 && b[2] == 0x72 && b[3] == 0x21) return "rar";
            if (b[0] == 0x37 && b[1] == 0x7A && b[2] == 0xBC && b[3] == 0xAF) return "7z";
            return "inconnu";
        }

        public static string Trouver7Zip()
        {
            foreach (var p in new[] { Environment.GetEnvironmentVariable("ProgramFiles"), Environment.GetEnvironmentVariable("ProgramFiles(x86)") })
            {
                if (string.IsNullOrEmpty(p)) continue;
                string f = Path.Combine(p, @"7-Zip\7z.exe");
                if (File.Exists(f)) return f;
            }
            return null;
        }

        public static void ExtrairePack(string archive, string destination, double debut = 60, double fin = 80)
        {
            string type = TypeArchive(archive);
            Directory.CreateDirectory(destination);
            string destComplete = Path.GetFullPath(destination).TrimEnd('\\') + "\\";
            if (type == "zip")
            {
                using (var zip = ZipFile.OpenRead(archive))
                {
                    int nb = zip.Entries.Count, i = 0;
                    foreach (var e in zip.Entries)
                    {
                        i++;
                        string cible = Path.GetFullPath(Path.Combine(destination, e.FullName));
                        if (!cible.StartsWith(destComplete, StringComparison.OrdinalIgnoreCase)) continue;
                        if (e.FullName.EndsWith("/") || e.FullName.EndsWith("\\")) { Directory.CreateDirectory(cible); continue; }
                        Directory.CreateDirectory(Path.GetDirectoryName(cible));
                        e.ExtractToFile(cible, true);
                        if (i % 10 == 0 || i == nb) Progression(debut + (double)i / nb * (fin - debut), $"Extraction  ·  {i} sur {nb} fichiers");
                    }
                }
                return;
            }
            if (type == "rar" || type == "7z")
            {
                string sz = Trouver7Zip() ?? throw new Exception($"Ce fichier est au format .{type}. Installez 7-Zip (7-zip.org) ou utilisez une version .zip.");
                Progression(debut + 5, $"Extraction ({type})…");
                var psi = new ProcessStartInfo(sz, $"x \"{archive}\" -o\"{destination}\" -y") { WindowStyle = ProcessWindowStyle.Hidden, CreateNoWindow = true, UseShellExecute = false };
                using (var proc = Process.Start(psi))
                {
                    while (!proc.HasExited) { Rafraichir(); System.Threading.Thread.Sleep(100); }
                    if (proc.ExitCode != 0) throw new Exception($"7-Zip a échoué (code {proc.ExitCode}).");
                }
                return;
            }
            throw new Exception("Le fichier n'est pas une archive reconnue (.zip, .rar, .7z).");
        }

        // « GTA », « GTA V », « GTA5 », « Grand Theft Auto V », avec « Legacy » / « Enhanced » en option
        public static bool NomGta(string nom) => Regex.IsMatch(nom, "^(gta( ?(5|v))?|grand theft auto v)( (legacy|enhanced))?$", RegexOptions.IgnoreCase);
        public static bool NomSon(string nom) => Regex.IsMatch(nom, "^(pack ?)?(sons?|sound|sounds|sfx)$", RegexOptions.IgnoreCase);

        public sealed class FichierPlan { public string Source, Cible, Rel; }
        public sealed class Plan
        {
            public List<FichierPlan> Fichiers = new List<FichierPlan>();
            public HashSet<string> Ignores = new HashSet<string>();
        }

        // Chemins : fichiers de l'archive, chemins relatifs avec '/'. Renvoie où va chaque fichier :
        //   - dossier "GTA5" / "GTAV" / "GTA V"            -> dossier du jeu GTA V (ENB, asi, dll...)
        //   - dossier "PACK SON"                            -> GTA V\x64\audio\sfx
        //   - dossier qui contient mods / citizen / plugins -> FiveM.app
        //   - le reste (readme, dossiers inconnus)          -> ignoré
        public static Plan PlanInstallation(IEnumerable<string> chemins)
        {
            var connus = new[] { "mods", "citizen", "plugins" };
            var exclus = new[] { "desktop.ini", "thumbs.db" };
            var liste = chemins.ToList();
            // Racine FiveM = le dossier parent de mods/citizen/plugins qui contient le plus de fichiers du pack
            var candidats = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
            foreach (var c in liste)
            {
                var p = c.Split('/');
                if (exclus.Contains(p[p.Length - 1].ToLowerInvariant())) continue;
                for (int i = 0; i < p.Length - 1 && i <= 5; i++)
                {
                    if (NomGta(p[i])) break;
                    string seg = p[i].ToLowerInvariant();
                    string r = null;
                    if (seg == "fivem.app") r = string.Join("/", p.Take(i + 1)) + "/";
                    else if (connus.Contains(seg)) r = i == 0 ? "" : string.Join("/", p.Take(i)) + "/";
                    if (r != null) { candidats.TryGetValue(r, out int k); candidats[r] = k + 1; break; }
                }
            }
            string racine = candidats.Count > 0 ? candidats.OrderByDescending(kv => kv.Value).ThenBy(kv => kv.Key.Length).First().Key : null;

            var plan = new Plan();
            var arret = connus.Concat(new[] { "fivem.app" }).ToArray();
            foreach (var c in liste)
            {
                var p = c.Split('/');
                if (exclus.Contains(p[p.Length - 1].ToLowerInvariant())) continue;
                int gta = -1, son = -1;
                for (int i = 0; i < p.Length - 1 && i <= 5; i++)
                {
                    // Dans mods / citizen / plugins, un sous-dossier « GTA » reste un fichier FiveM
                    if (arret.Contains(p[i].ToLowerInvariant())) break;
                    if (NomGta(p[i])) { gta = i; break; }
                    if (NomSon(p[i])) { son = i; break; }
                }
                if (son >= 0) { plan.Fichiers.Add(new FichierPlan { Source = c, Cible = "gta", Rel = @"x64\audio\sfx\" + string.Join("\\", p.Skip(son + 1)) }); continue; }
                if (gta >= 0) { plan.Fichiers.Add(new FichierPlan { Source = c, Cible = "gta", Rel = string.Join("\\", p.Skip(gta + 1)) }); continue; }
                if (racine != null && c.StartsWith(racine, StringComparison.OrdinalIgnoreCase))
                {
                    string reste = c.Substring(racine.Length);
                    if (reste.Contains("/")) { plan.Fichiers.Add(new FichierPlan { Source = c, Cible = "fivem", Rel = reste.Replace('/', '\\') }); continue; }
                }
                plan.Ignores.Add(Regex.Replace(c, "/[^/]*$", ""));
            }
            return plan;
        }

        // ---------------------------------------------------------------- Installation
        public sealed class Infos { public string Nom = "", Version = "", Type = "", Lien = ""; public List<string> Elements; }

        // Fichiers "notes" vides sans extension (ex. "PERFORMANCE DROP - do not install...") et docs : jamais copiés
        static bool FichierNote(string nom, long taille)
        {
            string ext = Path.GetExtension(nom).ToLowerInvariant();
            return (taille == 0 && ext == "") || ext == ".md" || ext == ".html" || ext == ".htm";
        }

        public static void InstallerDepuisArchive(Infos infos, string archive, string fiveM, string temp, double debut = 60)
        {
            string type = TypeArchive(archive);
            ZipArchive zip = null;
            var sources = new Dictionary<string, object>(StringComparer.OrdinalIgnoreCase);   // chemin ('/') -> entrée zip ou fichier extrait
            try
            {
                double debutCopie;
                if (type == "zip")
                {
                    // Extraction directe vers la destination : pas de copie temporaire (gain de place)
                    zip = ZipFile.OpenRead(archive);
                    foreach (var e in zip.Entries) if (e.Name != "" && !FichierNote(e.Name, e.Length)) sources[e.FullName.Replace('\\', '/')] = e;
                    debutCopie = debut;
                }
                else
                {
                    string dExtrait = Path.Combine(temp, "extrait");
                    Journal("Extraction…");
                    ExtrairePack(archive, dExtrait, debut, debut + (100 - debut) / 2);
                    string b = Path.GetFullPath(dExtrait).TrimEnd('\\');
                    foreach (var f in Directory.GetFiles(b, "*", SearchOption.AllDirectories))
                        if (!FichierNote(f, new FileInfo(f).Length)) sources[f.Substring(b.Length + 1).Replace('\\', '/')] = f;
                    debutCopie = debut + (100 - debut) / 2;
                }
                var plan = PlanInstallation(sources.Keys);
                if (plan.Fichiers.Count == 0) throw new Exception("Structure non reconnue : l'archive ne contient ni dossier « mods », « citizen » ou « plugins », ni dossier « GTA V ».");
                foreach (var ig in plan.Ignores.Take(8)) if (ig != "") Journal($"Ignoré (emplacement inconnu) : {ig}");

                string gta = null;
                if (plan.Fichiers.Any(f => f.Cible == "gta"))
                {
                    gta = TrouverCheminGta(fiveM) ?? throw new Exception("Ce pack contient des fichiers pour le dossier de GTA V, mais celui-ci est introuvable. Lancez FiveM une fois puis réessayez.");
                    VerifierEcriture(gta);
                    Journal($"Dossier GTA V : {gta}");
                }
                VerifierEcriture(fiveM);
                if (zip != null)
                {
                    long totalOctets = plan.Fichiers.Sum(f => ((ZipArchiveEntry)sources[f.Source]).Length);
                    VerifierEspaceLibre(fiveM, totalOctets + 512 * Mo, "l'installation");
                }
                // Le pack fournit un dossier citizen : l'ancien est entièrement mis de côté (sauvegardé) et remplacé
                var aRetirer = new List<string>();
                if (plan.Fichiers.Any(f => f.Cible == "fivem" && f.Rel.StartsWith(@"citizen\", StringComparison.OrdinalIgnoreCase)))
                {
                    string dCitizen = Path.Combine(fiveM, "citizen");
                    if (Directory.Exists(dCitizen))
                    {
                        int n = dCitizen.TrimEnd('\\').Length + 1;
                        aRetirer = Directory.GetFiles(dCitizen, "*", SearchOption.AllDirectories).Select(x => @"citizen\" + x.Substring(n)).ToList();
                        Journal($"Ce pack remplace le dossier citizen : {aRetirer.Count} fichiers actuels mis de côté.");
                    }
                }
                InstallerPlan(infos, plan, sources, fiveM, gta, debutCopie, aRetirer);
            }
            finally { zip?.Dispose(); }
        }

        public static void InstallerPlan(Infos infos, Plan plan, Dictionary<string, object> sources, string fiveM, string gta, double debut, List<string> aMettreDeCote = null)
        {
            aMettreDeCote = aMettreDeCote ?? new List<string>();
            string dCouche = NouveauDossierCouche(fiveM);
            string dSauv = Path.Combine(dCouche, "sauvegarde");
            Directory.CreateDirectory(dSauv);
            var ajoutes = new List<string>(); var remplaces = new List<string>();
            string racineF = Path.GetFullPath(fiveM).TrimEnd('\\') + "\\";
            string racineG = gta != null ? Path.GetFullPath(gta).TrimEnd('\\') + "\\" : null;

            JObj EcrireEtat()
            {
                var etat = new JObj
                {
                    ["nom"] = infos.Nom, ["version"] = infos.Version, ["type"] = infos.Type, ["date"] = MaintenantTexte(),
                    ["lien"] = infos.Lien, ["chemin_gta"] = gta ?? "", ["ajoutes"] = ajoutes.Cast<object>().ToList(), ["remplaces"] = remplaces.Cast<object>().ToList()
                };
                if (infos.Elements != null && infos.Elements.Count > 0) etat["elements"] = infos.Elements.Cast<object>().ToList();
                File.WriteAllText(Path.Combine(dCouche, "installe.json"), Json.Ecrire(etat), Utf8Bom);
                return etat;
            }

            var fichiers = plan.Fichiers;
            int nb = fichiers.Count, i = 0, nbGta = fichiers.Count(f => f.Cible == "gta");
            Journal($"Installation de {nb} fichiers ({nb - nbGta} dans FiveM.app, {nbGta} dans GTA V)…");
            var chrono = Stopwatch.StartNew(); long dernier = -1000;
            var dejaEcrits = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            try
            {
                // Fichiers en conflit à retirer (mis de côté dans la sauvegarde, remis en place à l'annulation)
                foreach (var cle in aMettreDeCote)
                {
                    string p = Path.Combine(fiveM, cle);
                    if (!File.Exists(p)) continue;
                    string sauv = Path.Combine(dSauv, cle);
                    Directory.CreateDirectory(Path.GetDirectoryName(sauv));
                    File.SetAttributes(p, FileAttributes.Normal);
                    File.Move(p, sauv);
                    remplaces.Add(cle);
                    if (!cle.StartsWith(@"citizen\", StringComparison.OrdinalIgnoreCase)) Journal($"Mis de côté (conflit) : {cle}");
                }
                // Remplacement complet de citizen : les sous-dossiers vidés disparaissent aussi
                string dCitizen = Path.Combine(fiveM, "citizen");
                if (aMettreDeCote.Any(x => x.StartsWith(@"citizen\", StringComparison.OrdinalIgnoreCase)) && Directory.Exists(dCitizen))
                    foreach (var d in Directory.GetDirectories(dCitizen, "*", SearchOption.AllDirectories).OrderByDescending(x => x.Length))
                        if (Directory.GetFileSystemEntries(d).Length == 0) Directory.Delete(d);

                foreach (var f in fichiers)
                {
                    i++;
                    string dst, racine, cle;
                    if (f.Cible == "gta") { dst = Path.GetFullPath(Path.Combine(gta, f.Rel)); racine = racineG; cle = @"@gta\" + f.Rel; }
                    else { dst = Path.GetFullPath(Path.Combine(fiveM, f.Rel)); racine = racineF; cle = f.Rel; }
                    if (!dst.StartsWith(racine, StringComparison.OrdinalIgnoreCase)) continue;   // chemin suspect (..)
                    if (dejaEcrits.Contains(cle))
                    {
                        // Déjà écrit par cette même installation (ex. preset QuantV qui remplace une texture de Part1) :
                        // on écrase sans toucher à la sauvegarde, qui doit garder la version d'avant l'installation
                    }
                    else if (File.Exists(dst))
                    {
                        string sauv = Path.Combine(dSauv, cle);
                        Directory.CreateDirectory(Path.GetDirectoryName(sauv));
                        File.Copy(dst, sauv, true);
                        File.SetAttributes(dst, FileAttributes.Normal);
                        remplaces.Add(cle);
                    }
                    else ajoutes.Add(cle);
                    Directory.CreateDirectory(Path.GetDirectoryName(dst));
                    var src = sources[f.Source];
                    if (src is ZipArchiveEntry ze) ze.ExtractToFile(dst, true); else File.Copy((string)src, dst, true);
                    dejaEcrits.Add(cle);
                    if (chrono.ElapsedMilliseconds - dernier >= 100 || i == nb)
                    {
                        dernier = chrono.ElapsedMilliseconds;
                        double fraction = (double)i / Math.Max(1, nb);
                        string eta = chrono.Elapsed.TotalSeconds >= 2 && fraction > 0 ? FormatDuree(chrono.Elapsed.TotalSeconds * (1 - fraction) / fraction) : "";
                        Progression(debut + fraction * (100 - debut), $"Installation  ·  {i} sur {nb} fichiers", eta);
                    }
                }
            }
            catch
            {
                // Échec en cours de copie : retour automatique à l'état précédent
                Journal("Erreur pendant la copie, retour à l'état précédent…");
                var etat = EcrireEtat();
                try { RestaurerCouche(fiveM, dCouche, etat); } catch { }
                throw;
            }
            EcrireEtat();
            Journal($"Terminé : {ajoutes.Count} fichiers ajoutés, {remplaces.Count} remplacés (sauvegardés).");
        }

        // ---------------------------------------------------------------- Installation propre
        // Met de côté (sans supprimer) les anciens mods / ReShade / ENB installés à la main,
        // dans une couche "nettoyage" placée tout en bas. Elle reste en place quand on change de pack ;
        // "Tout restaurer" la retire et remet exactement l'ancien contenu.
        public static readonly string[] FichiersEnbGta = { "d3d11.dll", "dxgi.dll", "d3dcompiler_46e.dll", "enbfeeder.asi", "enbfeeder.ini", "enblocal.ini", "enbseries.ini", "enbhost.exe", "ReShade.ini", "ReShadePreset.ini" };
        public static readonly string[] DossiersEnbGta = { "enbseries", "reshade-shaders" };

        public static List<string> ContenuANettoyer(string fiveM, string gta)
        {
            var res = new List<string>();
            foreach (var d in new[] { "mods", "plugins" })
            {
                string dir = Path.Combine(fiveM, d);
                if (Directory.Exists(dir)) foreach (var f in Directory.GetFiles(dir, "*", SearchOption.AllDirectories)) res.Add(f.Substring(fiveM.TrimEnd('\\').Length + 1));
            }
            if (!string.IsNullOrEmpty(gta) && Directory.Exists(gta))
            {
                string b = gta.TrimEnd('\\');
                foreach (var n in FichiersEnbGta) if (File.Exists(Path.Combine(b, n))) res.Add(@"@gta\" + n);
                foreach (var d in DossiersEnbGta)
                {
                    string dir = Path.Combine(b, d);
                    if (Directory.Exists(dir)) foreach (var f in Directory.GetFiles(dir, "*", SearchOption.AllDirectories)) res.Add(@"@gta\" + f.Substring(b.Length + 1));
                }
            }
            return res;
        }

        public static bool BasePropre(string fiveM) => Couches(fiveM).Any(c => c.Etat.S("type") == "nettoyage");

        sealed class CitizenPack { public string Cle, Original; public bool Present; }

        // Fichiers de FiveM.app\citizen posés par les packs installés. Original = fichier de FiveM d'avant
        // le premier pack qui l'a touché (dans la sauvegarde de cette couche), ou null si le pack l'a ajouté.
        static List<CitizenPack> CitizenDesPacks(string fiveM)
        {
            var vus = new List<KeyValuePair<string, string>>();
            var deja = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var c in Couches(fiveM))
            {
                foreach (var o in c.Etat.A("remplaces"))
                {
                    string rel = Json.Texte(o);
                    if (rel != "" && rel.StartsWith(@"citizen\", StringComparison.OrdinalIgnoreCase) && deja.Add(rel)) vus.Add(new KeyValuePair<string, string>(rel, Path.Combine(c.Dossier, "sauvegarde", rel)));
                }
                foreach (var o in c.Etat.A("ajoutes"))
                {
                    string rel = Json.Texte(o);
                    if (rel != "" && rel.StartsWith(@"citizen\", StringComparison.OrdinalIgnoreCase) && deja.Add(rel)) vus.Add(new KeyValuePair<string, string>(rel, ""));
                }
            }
            var res = new List<CitizenPack>();
            foreach (var kv in vus)
            {
                bool present = File.Exists(Path.Combine(fiveM, kv.Key));
                string orig = kv.Value != "" && File.Exists(kv.Value) ? kv.Value : null;
                if (present || orig != null) res.Add(new CitizenPack { Cle = kv.Key, Original = orig, Present = present });
            }
            return res;
        }

        public static bool NouvelleCoucheNettoyage(string fiveM, string gta, string nom = "Anciens mods, ReShade et ENB", string type = "nettoyage")
        {
            var contenu = ContenuANettoyer(fiveM, gta);
            // Jeu vanilla : les fichiers citizen des packs sont aussi retirés, et ceux d'origine de FiveM remis en place
            var citizen = type == "vanilla" ? CitizenDesPacks(fiveM) : new List<CitizenPack>();
            var originaux = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            var aRemettre = new List<string>();
            foreach (var ci in citizen)
            {
                if (ci.Present) { if (!contenu.Contains(ci.Cle, StringComparer.OrdinalIgnoreCase)) contenu.Add(ci.Cle); originaux[ci.Cle] = ci.Original; }
                else { aRemettre.Add(ci.Cle); originaux[ci.Cle] = ci.Original; }
            }
            if (contenu.Count == 0 && aRemettre.Count == 0) { Journal("Rien à mettre de côté : aucun mod, ReShade ni ENB en place."); return false; }
            if (contenu.Any(x => x.StartsWith(@"@gta\"))) VerifierEcriture(gta);
            string quoi = type == "vanilla" ? "Jeu vanilla" : "Installation propre";
            string quels = citizen.Count > 0 ? "mods, ReShade, ENB, citizen" : "mods, ReShade, ENB";
            Journal($"{quoi} : {contenu.Count} fichiers mis de côté ({quels})…");

            string dCouche = NouveauDossierCouche(fiveM);
            string dSauv = Path.Combine(dCouche, "sauvegarde");
            Directory.CreateDirectory(dSauv);
            var deplaces = new List<string>(); var recopies = new List<string>();
            JObj Etat() => new JObj
            {
                ["nom"] = nom, ["version"] = "", ["type"] = type, ["date"] = MaintenantTexte(), ["chemin_gta"] = gta ?? "",
                ["ajoutes"] = recopies.Cast<object>().ToList(), ["remplaces"] = deplaces.Cast<object>().ToList()
            };
            var dossiers = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            int i = 0;
            try
            {
                foreach (var cle in contenu)
                {
                    i++;
                    string src = cle.StartsWith(@"@gta\") ? Path.Combine(gta, cle.Substring(5)) : Path.Combine(fiveM, cle);
                    string dst = Path.Combine(dSauv, cle);
                    Directory.CreateDirectory(Path.GetDirectoryName(dst));
                    File.SetAttributes(src, FileAttributes.Normal);
                    File.Move(src, dst);
                    deplaces.Add(cle);
                    if (originaux.TryGetValue(cle, out var o) && o != null) File.Copy(o, src, true);
                    else dossiers.Add(Path.GetDirectoryName(src));
                    if (i % 50 == 0 || i == contenu.Count) Progression(60, $"Mise de côté de l'ancien contenu  ·  {i} sur {contenu.Count}");
                }
                // citizen d'origine de FiveM retiré par un pack : recopié depuis la sauvegarde du pack
                foreach (var cle in aRemettre)
                {
                    string dst = Path.Combine(fiveM, cle);
                    Directory.CreateDirectory(Path.GetDirectoryName(dst));
                    recopies.Add(cle);
                    File.Copy(originaux[cle], dst, true);
                }
            }
            catch
            {
                Journal("Erreur pendant la mise de côté, retour à l'état précédent…");
                var e = Etat();
                File.WriteAllText(Path.Combine(dCouche, "installe.json"), Json.Ecrire(e), Utf8Bom);
                try { RestaurerCouche(fiveM, dCouche, e); } catch { }
                throw;
            }
            File.WriteAllText(Path.Combine(dCouche, "installe.json"), Json.Ecrire(Etat()), Utf8Bom);
            // Supprime les dossiers devenus vides (sauf mods et plugins eux-mêmes)
            var garder = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { Path.Combine(fiveM, "mods"), Path.Combine(fiveM, "plugins"), fiveM.TrimEnd('\\'), (gta ?? "").TrimEnd('\\') };
            foreach (var d in dossiers.OrderByDescending(x => x.Length))
            {
                string cur = d;
                while (!string.IsNullOrEmpty(cur) && !garder.Contains(cur) && Directory.Exists(cur) && Directory.GetFileSystemEntries(cur).Length == 0)
                {
                    Directory.Delete(cur);
                    cur = Path.GetDirectoryName(cur);
                }
            }
            return true;
        }

        public static bool JeuVanilla(string fiveM)
        {
            var c = Couches(fiveM);
            return c.Count > 0 && c[c.Count - 1].Etat.S("type") == "vanilla";
        }

        // Met de côté tout ce qui est graphique, par-dessus les packs : « Annuler la dernière installation » les remet tels quels
        public static bool PasserEnVanilla(string fiveM)
        {
            VerifierFiveMFerme();
            VerifierEcriture(fiveM);
            VerifierCouchesModifiables(fiveM);
            if (JeuVanilla(fiveM)) return false;
            string gta = TrouverCheminGta(fiveM);
            Journal("Passage en jeu vanilla…");
            bool fait = NouvelleCoucheNettoyage(fiveM, gta, "Jeu vanilla (sans pack graphique)", "vanilla");
            if (fait) Journal("Jeu vanilla : aucun pack graphique actif.");
            return fait;
        }

        // Retire les packs et mises à jour, mais garde la base propre si elle existe
        public static void RetirerCouchesAuDessusBase(string fiveM)
        {
            VerifierCouchesModifiables(fiveM);
            while (true)
            {
                var c = Couches(fiveM);
                if (c.Count == 0 || c[c.Count - 1].Etat.S("type") == "nettoyage") break;
                RetirerDerniereCouche(fiveM);
            }
        }

        public static string NouveauTemp()
        {
            string t = Path.Combine(Temp, "PackGFX_" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(t);
            return t;
        }

        public static void InstallerPack(JObj pack, string fiveM, bool propre = false)
        {
            VerifierFiveMFerme();
            // Vérifications avant de télécharger plusieurs Go pour rien
            VerifierEcriture(fiveM);
            VerifierCouchesModifiables(fiveM);
            string gta = TrouverCheminGta(fiveM);
            if (pack.B("dossier_gta"))
            {
                if (gta == null) throw new Exception("Ce pack modifie le dossier de GTA V, mais celui-ci est introuvable. Lancez FiveM une fois puis réessayez.");
                VerifierEcriture(gta);
            }
            if (propre && !BasePropre(fiveM) && gta != null && ContenuANettoyer(fiveM, gta).Any(x => x.StartsWith(@"@gta\"))) VerifierEcriture(gta);
            string temp = NouveauTemp();
            // Dossier persistant : un téléchargement interrompu reprend à la prochaine installation
            Directory.CreateDirectory(DossierTelechargements);
            string archive = Path.Combine(DossierTelechargements, NomTelechargement(pack) ?? "pack.zip");
            try
            {
                // Pack local (ajouté par le joueur) ou déjà téléchargé et gardé sur le PC : pas de téléchargement
                string gardee = ArchiveGardee(pack);
                if (gardee != null)
                {
                    Journal($"« {pack.S("nom")} » est déjà sur ce PC : installation sans téléchargement.");
                    try { InstallerPackDepuisArchive(pack, gardee, fiveM, temp, propre); }
                    catch (Exception ex)
                    {
                        // Archive abîmée ? On l'oublie : la prochaine installation retéléchargera le pack
                        if (ex.Message != "ADMIN_REQUIS" && !pack.B("local")) try { File.Delete(gardee); } catch { }
                        throw;
                    }
                    if (!pack.B("local")) File.SetLastWriteTime(gardee, DateTime.Now);   // le plus récent est gardé en dernier
                    return;
                }
                if (File.Exists(archive + ".part")) Journal($"Téléchargement de « {pack.S("nom")} » : reprise d'un téléchargement interrompu…");
                else Journal($"Téléchargement de « {pack.S("nom")} » depuis Google Drive…");
                ReceiveFichierDrive(pack.S("lien"), archive);
                InstallerPackDepuisArchive(pack, archive, fiveM, temp, propre);
                // Installé : l'archive est gardée pour pouvoir revenir à ce pack sans retélécharger
                try { SaveArchiveGardee(pack, archive); } catch (Exception ex) { Journal($"Archive non gardée : {ex.Message}"); }
                foreach (var f in Directory.GetFiles(DossierTelechargements)) try { File.Delete(f); } catch { }
            }
            finally
            {
                try { Directory.Delete(temp, true); } catch { }
                if (File.Exists(archive)) try { File.Delete(archive); } catch { }
            }
        }

        // ---- Packs gardés sur le PC (changer de pack sans retélécharger)
        // Les 3 derniers packs installés restent dans %LOCALAPPDATA%\7734\packs-gardes, tant qu'il reste de la place.
        static string PrefixeArchive(JObj pack) => Regex.Replace(pack.S("nom"), "[^A-Za-z0-9-]", "-") + "__";

        // Nom lié au fichier Drive et à la version : un pack mis à jour ne réutilise jamais l'ancienne archive
        public static string NomArchive(JObj pack)
        {
            string id = DriveIdSur(pack.S("lien"));
            if (id == null) return null;
            return PrefixeArchive(pack) + id + "_" + Regex.Replace(pack.S("version"), "[^A-Za-z0-9.-]", "-") + ".zip";
        }

        public static string ArchiveGardee(JObj pack)
        {
            if (pack.B("local")) { string l = CheminPackLocal(pack); return l != null && File.Exists(l) ? l : null; }
            string nom = NomArchive(pack);
            if (nom == null) return null;
            string p = Path.Combine(DossierArchives, nom);
            return File.Exists(p) && new FileInfo(p).Length > 0 ? p : null;
        }

        public static List<FileInfo> ArchivesGardees()
        {
            if (!Directory.Exists(DossierArchives)) return new List<FileInfo>();
            return new DirectoryInfo(DossierArchives).GetFiles("*.zip").OrderByDescending(f => f.LastWriteTime).ToList();
        }

        public static void SaveArchiveGardee(JObj pack, string archive)
        {
            string nom = NomArchive(pack);
            if (nom == null || !File.Exists(archive)) return;
            Directory.CreateDirectory(DossierArchives);
            // Ancienne version du même pack : remplacée
            string prefixe = PrefixeArchive(pack);
            foreach (var f in ArchivesGardees()) if (f.Name.StartsWith(prefixe, StringComparison.OrdinalIgnoreCase)) f.Delete();
            string dst = Path.Combine(DossierArchives, nom);
            File.Move(archive, dst);
            File.SetLastWriteTime(dst, DateTime.Now);
            LimiterArchivesGardees();
            if (File.Exists(dst)) Journal($"Archive gardée : « {pack.S("nom")} » pourra être réinstallé sans téléchargement.");
        }

        // Garde les plus récentes, et jamais au point de remplir le disque
        public static void LimiterArchivesGardees()
        {
            var liste = ArchivesGardees();
            for (int i = liste.Count - 1; i >= 0; i--)
            {
                bool trop = i >= MaxArchives, plein = EspaceLibre(DossierArchives) < EspaceMinArchives;
                if (trop || plein) try { liste[i].Delete(); } catch { }
            }
        }

        public static long ViderArchivesGardees()
        {
            long total = 0;
            foreach (var f in ArchivesGardees()) { total += f.Length; f.Delete(); }
            return total;
        }

        // Téléchargements interrompus abandonnés depuis plus de 7 jours : on libère la place
        public static void NettoyerTelechargementsAnciens()
        {
            if (!Directory.Exists(DossierTelechargements)) return;
            foreach (var f in new DirectoryInfo(DossierTelechargements).GetFiles())
                if (f.LastWriteTime < DateTime.Now.AddDays(-7)) try { f.Delete(); } catch { }
        }

        // Lié au fichier Drive ET à la version : un fichier remplacé sur Drive (nouvelle version, même lien)
        // ne reprend jamais la fin d'un téléchargement de l'ancienne version
        public static string NomTelechargement(JObj pack)
        {
            string id = DriveIdSur(pack.S("lien"));
            if (id == null) return null;
            string v = Regex.Replace(pack.S("version"), "[^A-Za-z0-9.-]", "-");
            return v != "" ? $"{id}_{v}.zip" : $"{id}.zip";
        }

        // Octets déjà reçus d'un téléchargement coupé de ce pack (0 s'il n'y en a pas)
        public static long TelechargementInterrompu(JObj pack)
        {
            string nom = NomTelechargement(pack);
            if (nom == null) return 0;
            string f = Path.Combine(DossierTelechargements, nom + ".part");
            return File.Exists(f) ? new FileInfo(f).Length : 0;
        }

        // ---- Historique des versions d'un pack (rempli dans 7734 Studio, le plus récent en premier)
        public static List<JObj> HistoriquePack(JObj pack) => pack.Objets("historique").Where(e => e.S("texte").Trim() != "").ToList();

        public static string VersionInstallee(JObj pack, List<Couche> couches)
        {
            var c = couches.LastOrDefault(x => x.Etat.S("type") == "pack" && x.Etat.S("nom") == pack.S("nom"));
            return c?.Etat.S("version");
        }

        // Versions sorties depuis celle installée (toutes celles listées avant elle)
        public static List<JObj> NouveautesDepuis(JObj pack, string versionInstallee)
        {
            var h = HistoriquePack(pack);
            if (string.IsNullOrEmpty(versionInstallee)) return h.Take(1).ToList();
            var res = new List<JObj>();
            foreach (var e in h) { if (e.S("version") == versionInstallee) break; res.Add(e); }
            return res;
        }

        public static string FormatDateHistorique(string date)
        {
            if (DateTime.TryParseExact(date, "yyyy-MM-dd", Inv, System.Globalization.DateTimeStyles.None, out var d)) return d.ToString("dd/MM/yyyy", Inv);
            return date;
        }

        public static void InstallerPackDepuisArchive(JObj pack, string archive, string fiveM, string temp, bool propre)
        {
            // L'ancien pack n'est retiré qu'une fois le nouveau bien téléchargé
            Progression(60, "Retrait de l'installation précédente…");
            if (propre && !BasePropre(fiveM)) { RetirerToutesCouches(fiveM); NouvelleCoucheNettoyage(fiveM, TrouverCheminGta(fiveM)); }
            else RetirerCouchesAuDessusBase(fiveM);
            string lien = pack.B("local") ? "local:" + pack.S("id") : (DriveIdSur(pack.S("lien")) ?? "");
            InstallerDepuisArchive(new Infos { Nom = pack.S("nom"), Version = pack.S("version"), Type = "pack", Lien = lien }, archive, fiveM, temp, 60);
        }

        // 'absent' : pas installé  |  'ajour' : installé, rien à faire  |  'maj' : une nouvelle version est en ligne
        public static string EtatPack(JObj pack, List<Couche> couches)
        {
            int iPack = couches.FindLastIndex(x => x.Etat.S("type") == "pack" && x.Etat.S("nom") == pack.S("nom"));
            if (iPack < 0) return "absent";
            // Jeu vanilla posé par-dessus : le pack est mis de côté, donc pas actif
            for (int j = iPack + 1; j < couches.Count; j++) if (couches[j].Etat.S("type") == "vanilla") return "absent";
            if (pack.B("local")) return "ajour";
            var e = couches[iPack].Etat;
            string id = DriveIdSur(pack.S("lien"));
            // Nouveau fichier sur Google Drive (lien changé dans packs.json)
            if (e.B("lien") && id != null && e.S("lien") != id) return "maj";
            // Ou numéro de version changé dans packs.json (fichier remplacé sur Drive sans changer le lien)
            if (e.B("version") && pack.B("version") && e.S("version") != pack.S("version")) return "maj";
            return "ajour";
        }

        public static void InstallerMiseAJour(string fichier, string fiveM)
        {
            VerifierFiveMFerme();
            if (!File.Exists(fichier)) throw new Exception($"Fichier introuvable : {fichier}");
            string temp = NouveauTemp();
            try
            {
                string nom = Path.GetFileNameWithoutExtension(fichier);
                Journal($"Installation de la mise à jour « {nom} »…");
                InstallerDepuisArchive(new Infos { Nom = nom, Type = "maj" }, fichier, fiveM, temp, 0);
            }
            finally { try { Directory.Delete(temp, true); } catch { } }
        }
    }
}
