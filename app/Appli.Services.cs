using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Management;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Xml;

namespace Sept734
{
    public static partial class Appli
    {
        // ---------------------------------------------------------------- Paramètres graphiques (gta5_settings.xml)
        public sealed class DefReglage
        {
            public string Section, Cle, Nom; public string[][] Options;
            public DefReglage(string section, string cle, string nom, params string[][] options) { Section = section; Cle = cle; Nom = nom; Options = options; }
        }
        static string[] O(string libelle, string valeur) => new[] { libelle, valeur };

        public static readonly DefReglage[] DefReglages =
        {
            new DefReglage("graphics", "TextureQuality", "Textures", O("Normale", "0"), O("Élevée", "1"), O("Très élevée", "2")),
            new DefReglage("graphics", "ShaderQuality", "Shaders", O("Normale", "0"), O("Élevée", "1"), O("Très élevée", "2")),
            new DefReglage("graphics", "ShadowQuality", "Ombres", O("Normale", "1"), O("Élevée", "2"), O("Très élevée", "3")),
            new DefReglage("graphics", "ReflectionQuality", "Réflexions", O("Normale", "0"), O("Élevée", "1"), O("Très élevée", "2"), O("Ultra", "3")),
            new DefReglage("graphics", "WaterQuality", "Eau", O("Normale", "0"), O("Élevée", "1"), O("Très élevée", "2")),
            new DefReglage("graphics", "ParticleQuality", "Particules", O("Normale", "0"), O("Élevée", "1"), O("Très élevée", "2")),
            new DefReglage("graphics", "GrassQuality", "Herbe", O("Normale", "0"), O("Élevée", "1"), O("Très élevée", "2"), O("Ultra", "3")),
            new DefReglage("graphics", "PostFX", "Effets post-FX", O("Normal", "0"), O("Élevé", "1"), O("Très élevé", "2"), O("Ultra", "3")),
            new DefReglage("graphics", "SSAO", "Occlusion ambiante", O("Non", "0"), O("Normale", "1"), O("Élevée", "2")),
            new DefReglage("graphics", "Tessellation", "Tessellation", O("Non", "0"), O("Normale", "1"), O("Élevée", "2"), O("Très élevée", "3")),
            new DefReglage("graphics", "AnisotropicFiltering", "Filtrage anisotrope", O("Non", "0"), O("2x", "2"), O("4x", "4"), O("8x", "8"), O("16x", "16")),
            new DefReglage("graphics", "MSAA", "MSAA", O("Non", "0"), O("2x", "2"), O("4x", "4"), O("8x", "8")),
            new DefReglage("graphics", "FXAA_Enabled", "FXAA", O("Non", "false"), O("Oui", "true")),
            new DefReglage("graphics", "LodScale", "Distance d'affichage", O("Courte", "0.000000"), O("Moyenne", "0.500000"), O("Maximale", "1.000000")),
            new DefReglage("graphics", "CityDensity", "Densité de population", O("Faible", "0.000000"), O("Moyenne", "0.500000"), O("Maximale", "1.000000")),
            new DefReglage("graphics", "MotionBlurStrength", "Flou de mouvement", O("Non", "0.000000"), O("Léger", "0.500000"), O("Fort", "1.000000")),
            new DefReglage("video", "Windowed", "Mode d'affichage", O("Plein écran", "0"), O("Fenêtré", "1"), O("Sans bordure", "2")),
            new DefReglage("video", "VSync", "Synchro verticale", O("Non", "0"), O("Oui", "1")),
        };

        static Dictionary<string, string> Pre(string tex, string sha, string omb, string refl, string eau, string part, string herbe, string post, string ssao, string tess, string aniso, string msaa, string fxaa, string lod, string dens, string flou) =>
            new Dictionary<string, string>
            {
                ["TextureQuality"] = tex, ["ShaderQuality"] = sha, ["ShadowQuality"] = omb, ["ReflectionQuality"] = refl, ["WaterQuality"] = eau,
                ["ParticleQuality"] = part, ["GrassQuality"] = herbe, ["PostFX"] = post, ["SSAO"] = ssao, ["Tessellation"] = tess,
                ["AnisotropicFiltering"] = aniso, ["MSAA"] = msaa, ["FXAA_Enabled"] = fxaa, ["LodScale"] = lod, ["CityDensity"] = dens, ["MotionBlurStrength"] = flou
            };

        // Ordre gardé (affichage des boutons de préréglages)
        public static readonly List<KeyValuePair<string, Dictionary<string, string>>> Prereglages = new List<KeyValuePair<string, Dictionary<string, string>>>
        {
            new KeyValuePair<string, Dictionary<string, string>>("Performance", Pre("1", "0", "1", "0", "0", "0", "0", "0", "0", "0", "4", "0", "true", "0.000000", "0.000000", "0.000000")),
            new KeyValuePair<string, Dictionary<string, string>>("Équilibré", Pre("2", "1", "2", "1", "1", "1", "1", "1", "1", "1", "8", "0", "true", "0.500000", "0.500000", "0.000000")),
            new KeyValuePair<string, Dictionary<string, string>>("Qualité", Pre("2", "2", "3", "2", "2", "2", "2", "2", "2", "2", "16", "0", "true", "1.000000", "0.500000", "0.000000")),
            new KeyValuePair<string, Dictionary<string, string>>("Ultra", Pre("2", "2", "3", "3", "2", "2", "3", "3", "2", "3", "16", "4", "false", "1.000000", "1.000000", "0.000000")),
        };

        public static Dictionary<string, string> Prereglage(string nom) => Prereglages.FirstOrDefault(p => p.Key == nom).Value;

        public static Dictionary<string, string> ReglagesActuels()
        {
            if (!File.Exists(FichierReglages)) return null;
            var doc = new XmlDocument(); doc.Load(FichierReglages);
            var r = new Dictionary<string, string>();
            foreach (var def in DefReglages)
            {
                var n = doc.SelectSingleNode($"/Settings/{def.Section}/{def.Cle}");
                var a = n?.Attributes?["value"];
                if (a != null) r[def.Cle] = a.Value;
            }
            return r;
        }

        public static List<FileInfo> SauvegardesReglages()
        {
            if (!Directory.Exists(DossierSauvRegl)) return new List<FileInfo>();
            return new DirectoryInfo(DossierSauvRegl).GetFiles("gta5_settings_*.xml").OrderByDescending(f => f.Name, StringComparer.Ordinal).ToList();
        }

        static string SauvegarderReglages()
        {
            Directory.CreateDirectory(DossierSauvRegl);
            string sauv = Path.Combine(DossierSauvRegl, "gta5_settings_" + DateTime.Now.ToString("yyyyMMdd_HHmmss", CultureInfo.InvariantCulture) + ".xml");
            File.Copy(FichierReglages, sauv, true);
            return sauv;
        }

        static void EcrireXml(XmlDocument doc)
        {
            using (var sw = new StreamWriter(FichierReglages, false, new UTF8Encoding(false))) doc.Save(sw);
        }

        public static void SaveReglages(Dictionary<string, string> valeurs)
        {
            VerifierFiveMFerme();
            if (!File.Exists(FichierReglages)) throw new Exception("Fichier de paramètres FiveM introuvable. Lancez FiveM une fois puis réessayez.");
            string sauv = SauvegarderReglages();
            var doc = new XmlDocument { PreserveWhitespace = true }; doc.Load(FichierReglages);
            foreach (var def in DefReglages)
            {
                if (!valeurs.TryGetValue(def.Cle, out var v)) continue;
                var section = doc.SelectSingleNode($"/Settings/{def.Section}");
                if (section == null) continue;
                var n = section.SelectSingleNode(def.Cle) as XmlElement;
                if (n == null) { n = doc.CreateElement(def.Cle); section.AppendChild(n); }
                n.SetAttribute("value", v);
            }
            EcrireXml(doc);
            Journal($"Paramètres graphiques enregistrés (sauvegarde : {Path.GetFileName(sauv)}).");
        }

        public static bool RestaurerReglages()
        {
            VerifierFiveMFerme();
            var s = SauvegardesReglages();
            if (s.Count == 0) return false;
            File.Copy(s[0].FullName, FichierReglages, true);
            File.Delete(s[0].FullName);
            Journal("Paramètres graphiques précédents restaurés.");
            return true;
        }

        public sealed class ReglagesPack { public string Libelle; public Dictionary<string, string> Valeurs; }

        // Réglages graphiques d'un pack (7734 Studio, champ « reglages ») : nom d'un préréglage, ou valeurs de la section graphics
        public static ReglagesPack ReglagesDuPack(JObj pack)
        {
            if (pack == null) return null;
            object r = pack["reglages"];
            if (!Json.Vrai(r)) return null;
            if (r is string nom)
            {
                var pre = Prereglage(nom);
                if (pre == null) return null;
                return new ReglagesPack { Libelle = $"préréglage « {nom} »", Valeurs = new Dictionary<string, string>(pre) };
            }
            if (!(r is JObj o)) return null;
            var valeurs = new Dictionary<string, string>();
            foreach (var kv in o)
            {
                // Noms d'éléments XML sûrs seulement ; DX_Version dépend de la machine du joueur
                if (!Regex.IsMatch(kv.Key, "^[A-Za-z_][A-Za-z0-9_]{0,60}$") || kv.Key == "DX_Version") continue;
                string v = Json.Texte(kv.Value);
                if (kv.Value == null || v == "" || Regex.IsMatch(v, "[<>&\"]")) continue;
                valeurs[kv.Key] = v;
            }
            if (valeurs.Count == 0) return null;
            return new ReglagesPack { Libelle = "réglages personnalisés", Valeurs = valeurs };
        }

        public static void SaveReglagesGraphiques(Dictionary<string, string> valeurs)
        {
            VerifierFiveMFerme();
            if (!File.Exists(FichierReglages)) throw new Exception("Fichier de paramètres FiveM introuvable. Lance FiveM une fois puis réessaie.");
            string sauv = SauvegarderReglages();
            var doc = new XmlDocument { PreserveWhitespace = true }; doc.Load(FichierReglages);
            var section = doc.SelectSingleNode("/Settings/graphics") ?? throw new Exception("Section « graphics » absente du fichier de paramètres FiveM.");
            foreach (var kv in valeurs)
            {
                var n = section.SelectSingleNode(kv.Key) as XmlElement;
                if (n == null) { n = doc.CreateElement(kv.Key); section.AppendChild(n); }
                n.SetAttribute("value", kv.Value);
            }
            EcrireXml(doc);
            Journal($"Réglages graphiques du pack appliqués (sauvegarde : {Path.GetFileName(sauv)}).");
        }

        // ---------------------------------------------------------------- Cache FiveM
        public static long TailleDossier(string dossier)
        {
            if (!Directory.Exists(dossier)) return 0;
            long t = 0;
            try { foreach (var f in new DirectoryInfo(dossier).EnumerateFiles("*", SearchOption.AllDirectories)) t += f.Length; } catch { }
            return t;
        }

        public static long ViderCacheFiveM(string fiveM)
        {
            VerifierFiveMFerme();
            long avant = 0; int echecs = 0;
            var entrees = new List<string>();
            foreach (var c in DossiersCache)
            {
                string d = Path.Combine(fiveM, "data", c.Nom);
                if (Directory.Exists(d)) { avant += TailleDossier(d); entrees.AddRange(Directory.GetFileSystemEntries(d)); }
            }
            int nb = entrees.Count, i = 0;
            foreach (var e in entrees)
            {
                i++;
                try { if (Directory.Exists(e)) Directory.Delete(e, true); else File.Delete(e); } catch { echecs++; }
                Progression((double)i / Math.Max(1, nb) * 100, $"Nettoyage  ·  {i} sur {nb} éléments");
            }
            long apres = DossiersCache.Sum(c => TailleDossier(Path.Combine(fiveM, "data", c.Nom)));
            Journal($"Cache vidé : {FormatTaille(avant - apres)} libérés.");
            if (echecs > 0) Journal($"{echecs} élément(s) n'ont pas pu être supprimés (en cours d'utilisation).");
            return avant - apres;
        }

        // ---------------------------------------------------------------- QuantV
        // Procédure officielle QuantV pour FiveM (README du zip) : retirer d3d11/dxgi/ReShade.asi, Part1, Part2 (un seul dxgi),
        // QV_Optionals (mods facultatifs, presets visuels dans plugins), vider data\cache.
        sealed class LibelleQuantV { public string Motif, Nom, Desc; }
        static readonly LibelleQuantV[] LibellesOptionsQuantV =
        {
            new LibelleQuantV { Motif = "blizzard", Nom = "Neige et pluie (RP)", Desc = "Blizzard avec neige, éclaircies avec pluie" },
            new LibelleQuantV { Motif = "long draw", Nom = "Longue distance et réflexions", Desc = "Baisse de FPS : seulement pour les PC puissants" },
            new LibelleQuantV { Motif = "in fivem", Nom = "Flou de mouvement en jeu", Desc = "Active le flou de mouvement dans FiveM" },
            new LibelleQuantV { Motif = "r editor", Nom = "Flou de mouvement (Rockstar Editor)", Desc = "Uniquement dans le Rockstar Editor" },
            new LibelleQuantV { Motif = "vehshare", Nom = "Véhicules HD", Desc = "Pneus HD et plaques californiennes" },
            new LibelleQuantV { Motif = "trainer", Nom = "Trainer QuantV", Desc = "Nécessite ScriptHookV autorisé par le serveur" },
        };

        public sealed class VarianteQuantV { public string Dossier; public bool Ancienne, Defaut; }
        public sealed class OptionQuantV { public string Dossier, Nom, Desc; }
        public sealed class PresetQuantV { public string Dossier, Nom; }
        public sealed class InfosQuantV { public List<VarianteQuantV> Variantes; public List<OptionQuantV> Options; public List<PresetQuantV> Presets; }
        public sealed class ChoixQuantV { public string Variante, Preset; public List<string> Options = new List<string>(); public bool Cache, GarderEnb; }

        static bool EntreeNote(ZipArchiveEntry e) => FichierNote(e.Name, e.Length);

        public static InfosQuantV LireInfosQuantV(string zip)
        {
            if (TypeArchive(zip) != "zip") return null;
            List<string> noms;
            using (var z = ZipFile.OpenRead(zip))
                noms = z.Entries.Where(e => e.Name != "" && !EntreeNote(e)).Select(e => e.FullName.Replace('\\', '/')).ToList();
            if (!noms.Any(n => n.StartsWith("Part1/FiveM_App_data/", StringComparison.OrdinalIgnoreCase))) return null;
            var variantes = new List<string>(); var options = new List<string>(); var presets = new List<string>();
            foreach (var n in noms)
            {
                Match m;
                if ((m = Regex.Match(n, "^Part2/([^/]+)/FiveM_App_data/", RegexOptions.IgnoreCase)).Success) { if (!variantes.Contains(m.Groups[1].Value)) variantes.Add(m.Groups[1].Value); }
                else if ((m = Regex.Match(n, "^QV_Optionals/(.+?)/FiveM_App_data/", RegexOptions.IgnoreCase)).Success) { if (!options.Contains(m.Groups[1].Value)) options.Add(m.Groups[1].Value); }
                else if ((m = Regex.Match(n, "^QV_Optionals/- visual presets/([^/]+)/", RegexOptions.IgnoreCase)).Success) { if (!presets.Contains(m.Groups[1].Value)) presets.Add(m.Groups[1].Value); }
            }
            string defaut = variantes.FirstOrDefault(v => Regex.IsMatch(v, @"default|\bon\b", RegexOptions.IgnoreCase));
            return new InfosQuantV
            {
                Variantes = variantes.Select(v => new VarianteQuantV { Dossier = v, Ancienne = Regex.IsMatch(v, @"\boff\b|old", RegexOptions.IgnoreCase), Defaut = v == defaut }).ToList(),
                Options = options.Select(d =>
                {
                    var lib = LibellesOptionsQuantV.FirstOrDefault(l => d.ToLowerInvariant().Contains(l.Motif));
                    return new OptionQuantV { Dossier = d, Nom = lib?.Nom ?? d.Split('/').Last(), Desc = lib?.Desc ?? "" };
                }).ToList(),
                Presets = presets.Select(p => new PresetQuantV { Dossier = p, Nom = Regex.Replace(p, "^ReShade Preset - ", "") }).ToList()
            };
        }

        public static string CarteGraphique()
        {
            // 1. La carte réellement utilisée par le jeu (gta5_settings.xml de FiveM)
            try
            {
                if (File.Exists(FichierReglages))
                {
                    var doc = new XmlDocument(); doc.Load(FichierReglages);
                    string t = doc.SelectSingleNode("/Settings/VideoCardDescription")?.InnerText.Trim();
                    if (!string.IsNullOrEmpty(t)) return t;
                }
            }
            catch { }
            // 2. Sinon Windows : carte dédiée en priorité (NVIDIA, puis AMD), jamais le pilote de base
            try
            {
                var cartes = new List<string>();
                using (var s = new ManagementObjectSearcher("SELECT Name FROM Win32_VideoController"))
                    foreach (ManagementObject mo in s.Get())
                    {
                        string n = Json.Texte(mo["Name"]);
                        if (n != "" && !Regex.IsMatch(n, "Microsoft Basic|Remote|Virtual|Parsec")) cartes.Add(n);
                    }
                foreach (var motif in new[] { "NVIDIA|GeForce", "Radeon RX|Radeon Pro|AMD", "." })
                {
                    var c = cartes.FirstOrDefault(x => Regex.IsMatch(x, motif));
                    if (c != null) return c;
                }
            }
            catch { }
            return null;
        }

        // Série GeForce GTX 1000 et plus anciennes : variante Part2 « off » (README QuantV)
        public static bool CarteAncienne(string nom)
        {
            var m = Regex.Match(nom ?? "", @"\bGTX?\s*(\d{3,4})\b");
            return m.Success && int.Parse(m.Groups[1].Value, CultureInfo.InvariantCulture) < 1100;
        }

        public static bool EnbPlugins(string fiveM)
        {
            string f = Path.Combine(fiveM, @"plugins\d3d11.dll");
            if (!File.Exists(f)) return false;
            var v = FileVersionInfo.GetVersionInfo(f);
            return (v.ProductName ?? "").IndexOf("ENB", StringComparison.OrdinalIgnoreCase) >= 0 || (v.FileDescription ?? "").IndexOf("ENB", StringComparison.OrdinalIgnoreCase) >= 0;
        }

        public static bool ReShadeAutorise(string fiveM)
        {
            string ini = Path.Combine(fiveM, "CitizenFX.ini");
            if (!File.Exists(ini)) return false;
            return File.ReadAllLines(ini, Encoding.UTF8).Any(l => Regex.IsMatch(l, @"^\s*ReShade\d*\s*=\s*ID:"));
        }

        public static void InstallerQuantV(string zip, string fiveM, ChoixQuantV choix)
        {
            VerifierFiveMFerme();
            VerifierEcriture(fiveM);
            using (var z = ZipFile.OpenRead(zip))
            {
                var sources = new Dictionary<string, object>(StringComparer.OrdinalIgnoreCase);
                foreach (var e in z.Entries) if (e.Name != "" && !EntreeNote(e)) sources[e.FullName.Replace('\\', '/')] = e;

                var prefixes = new List<string> { "Part1/FiveM_App_data/" };
                if (!string.IsNullOrEmpty(choix.Variante)) prefixes.Add($"Part2/{choix.Variante}/FiveM_App_data/");
                foreach (var o in choix.Options) if (!string.IsNullOrEmpty(o)) prefixes.Add($"QV_Optionals/{o}/FiveM_App_data/");
                string prefixePreset = string.IsNullOrEmpty(choix.Preset) ? null : $"QV_Optionals/- visual presets/{choix.Preset}/";

                var liste = new List<(FichierPlan f, int ordre)>();
                foreach (var n in sources.Keys)
                {
                    string rel = null; int ordre = 0;
                    for (int k = 0; k < prefixes.Count; k++)
                        if (n.StartsWith(prefixes[k], StringComparison.OrdinalIgnoreCase)) { rel = n.Substring(prefixes[k].Length); ordre = k; break; }
                    if (rel == null && prefixePreset != null && n.StartsWith(prefixePreset, StringComparison.OrdinalIgnoreCase))
                    { rel = "plugins/" + n.Substring(prefixePreset.Length); ordre = 999; }   // presets ReShade : dans plugins
                    if (!string.IsNullOrEmpty(rel)) liste.Add((new FichierPlan { Source = n, Cible = "fivem", Rel = rel.Replace('/', '\\') }, ordre));
                }
                // Part1, puis Part2, puis options, puis preset (qui doit gagner sur Part1)
                var plan = new Plan();
                plan.Fichiers.AddRange(liste.OrderBy(x => x.ordre).Select(x => x.f));
                if (plan.Fichiers.Count == 0) throw new Exception("Aucun fichier QuantV à installer dans ce zip.");
                long total = plan.Fichiers.Sum(f => ((ZipArchiveEntry)sources[f.Source]).Length);
                VerifierEspaceLibre(fiveM, total + 256 * Mo, "l'installation");

                Journal(string.Format("QuantV : Part1{0}, {1} option(s){2}.",
                    string.IsNullOrEmpty(choix.Variante) ? "" : $" + Part2 ({choix.Variante})", choix.Options.Count,
                    string.IsNullOrEmpty(choix.Preset) ? "" : $", preset {choix.Preset}"));
                // Ancien ReShade mis de côté (restaurable). Si le pack installé utilise un ENB (plugins\d3d11.dll), on le garde.
                var aRetirer = new List<string> { @"plugins\dxgi.dll", @"plugins\ReShade.asi" };
                if (choix.GarderEnb && EnbPlugins(fiveM)) Journal(@"ENB du pack détecté (plugins\d3d11.dll) : il est conservé.");
                else aRetirer.Insert(0, @"plugins\d3d11.dll");
                InstallerPlan(new Infos { Nom = Path.GetFileNameWithoutExtension(zip), Type = "maj" }, plan, sources, fiveM, null, 0, aRetirer);
            }
            if (choix.Cache)
            {
                Journal("Nettoyage du cache (recommandé par QuantV)…");
                ViderCacheFiveM(fiveM);
            }
        }

        // ---------------------------------------------------------------- Sondages (Google Forms)
        public static string UrlFormulaire(string lien, string fin)
        {
            var m = Regex.Match(lien ?? "", @"(https://docs\.google\.com/forms/d/e/[A-Za-z0-9_-]+)");
            if (!m.Success) throw new Exception("Lien de formulaire Google invalide (attendu : https://docs.google.com/forms/d/e/...).");
            return m.Groups[1].Value + "/" + fin;
        }

        public static void EnvoyerVoteSondage(JObj sondage, string choix)
        {
            string url = UrlFormulaire(sondage.S("formulaire"), "formResponse");
            byte[] corps = Encoding.UTF8.GetBytes(sondage.S("entree") + "=" + Uri.EscapeDataString(choix));
            var req = (HttpWebRequest)WebRequest.Create(url);
            req.Method = "POST";
            req.ContentType = "application/x-www-form-urlencoded";
            req.UserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64)";
            req.Timeout = 10000;
            req.ContentLength = corps.Length;
            string final;
            try
            {
                using (var flux = req.GetRequestStream()) flux.Write(corps, 0, corps.Length);
                using (var resp = req.GetResponse()) final = resp.ResponseUri.AbsoluteUri;
            }
            catch (WebException) { throw new Exception("Le vote n'a pas pu être envoyé. Vérifiez votre connexion Internet et réessayez."); }
            if (final.Contains("accounts.google.com")) throw new Exception("Le formulaire du sondage demande une connexion Google : signalez-le sur le Discord.");
        }

        public sealed class ResultatsSondage { public List<KeyValuePair<string, int>> Compte; public int Total; }

        public static string UrlResultatsSondage(JObj sondage)
        {
            string url = sondage.S("resultats_csv");
            if (url == "") return null;
            return url + (url.Contains("?") ? "&" : "?") + "t=" + DateTime.UtcNow.Ticks;
        }

        // Compte les votes depuis la feuille de réponses publiée en CSV : chaque ligne compte pour la première cellule qui est un choix
        public static ResultatsSondage ConvertirResultatsSondage(string csv, JObj sondage)
        {
            var options = sondage.A("options").Select(Json.Texte).ToList();
            var compte = options.Distinct().ToDictionary(o => o, o => 0);
            var lignes = LireCsv(csv ?? "");
            foreach (var l in lignes.Skip(1))
                foreach (var cellule in l)
                {
                    string v = cellule.Trim();
                    if (compte.ContainsKey(v)) { compte[v]++; break; }
                }
            return new ResultatsSondage { Compte = options.Distinct().Select(o => new KeyValuePair<string, int>(o, compte[o])).ToList(), Total = compte.Values.Sum() };
        }

        static List<List<string>> LireCsv(string texte)
        {
            var lignes = new List<List<string>>(); var ligne = new List<string>(); var cel = new StringBuilder();
            bool guillemets = false;
            for (int i = 0; i < texte.Length; i++)
            {
                char c = texte[i];
                if (guillemets)
                {
                    if (c == '"') { if (i + 1 < texte.Length && texte[i + 1] == '"') { cel.Append('"'); i++; } else guillemets = false; }
                    else cel.Append(c);
                }
                else if (c == '"') guillemets = true;
                else if (c == ',') { ligne.Add(cel.ToString()); cel.Clear(); }
                else if (c == '\r') { }
                else if (c == '\n') { ligne.Add(cel.ToString()); cel.Clear(); lignes.Add(ligne); ligne = new List<string>(); }
                else cel.Append(c);
            }
            if (cel.Length > 0 || ligne.Count > 0) { ligne.Add(cel.ToString()); lignes.Add(ligne); }
            return lignes;
        }

        // ---------------------------------------------------------------- Compte Discord et packs perso
        // Le serveur (Cloudflare Worker, « serveur » dans packs.json) fait la connexion Discord ; l'appli garde un jeton 7734 signé.
        public sealed class SessionDiscord { public string Jeton, Id, Nom, Avatar; }

        public static List<JObj> PacksPerso = new List<JObj>();
        public static List<JObj> PacksPublics = new List<JObj>();
        public static List<JObj> PacksTous;
        public static List<JObj> ActusToutes = new List<JObj>();
        public static bool Membre;
        public static JObj DerniersLiens;
        public static string SignatureVisibles = "";

        public static SessionDiscord Session()
        {
            var p = Parametres();
            if (p == null || p.S("discord_jeton") == "") return null;
            return new SessionDiscord { Jeton = p.S("discord_jeton"), Id = p.S("discord_id"), Nom = p.S("discord_nom"), Avatar = p.S("discord_avatar") };
        }

        public static string UrlServeur(string chemin) => Config.S("serveur").TrimEnd('/') + chemin;

        public const string SessionInvalide = "SESSION_INVALIDE";

        // Lecture GET avec jeton : renvoie le texte, ou SESSION_INVALIDE si le serveur répond 401
        public static string LireAvecJeton(string url, string jeton, int delaiMs = 6000)
        {
            var req = (HttpWebRequest)WebRequest.Create(url);
            req.UserAgent = "7734-PacksGFX";
            req.Timeout = delaiMs; req.ReadWriteTimeout = delaiMs;
            if (!string.IsNullOrEmpty(jeton)) req.Headers["Authorization"] = "Bearer " + jeton;
            HttpWebResponse rep;
            try { rep = (HttpWebResponse)req.GetResponse(); }
            catch (WebException ex) when (ex.Response is HttpWebResponse r && (int)r.StatusCode == 401) { return SessionInvalide; }
            using (rep)
            using (var lecteur = new StreamReader(rep.GetResponseStream(), Encoding.UTF8)) return lecteur.ReadToEnd();
        }

        public sealed class ReponseServeur { public int Statut; public JObj Donnees; }

        // Requête au serveur avec la session Discord (POST /commande, /avis...) : statut HTTP et corps JSON
        public static ReponseServeur RequeteServeur(string methode, string chemin, object corps = null)
        {
            var s = Session();
            var req = (HttpWebRequest)WebRequest.Create(UrlServeur(chemin));
            req.Method = methode;
            req.UserAgent = "7734-PacksGFX";
            req.Timeout = 8000; req.ReadWriteTimeout = 8000;
            if (s != null) req.Headers["Authorization"] = "Bearer " + s.Jeton;
            if (corps != null)
            {
                byte[] b = Encoding.UTF8.GetBytes(Json.Ecrire(corps, false));
                req.ContentType = "application/json; charset=utf-8";
                req.ContentLength = b.Length;
                using (var f = req.GetRequestStream()) f.Write(b, 0, b.Length);
            }
            else if (methode == "POST" || methode == "PUT" || methode == "DELETE") req.ContentLength = 0;
            HttpWebResponse rep;
            try { rep = (HttpWebResponse)req.GetResponse(); }
            catch (WebException ex) when (ex.Response is HttpWebResponse r) { rep = r; }
            using (rep)
            using (var lecteur = new StreamReader(rep.GetResponseStream(), Encoding.UTF8))
            {
                string t = lecteur.ReadToEnd();
                JObj d = null; try { d = Json.Parse(t) as JObj; } catch { }
                if (d != null && d.S("jeton") != "") SetParametre("discord_jeton", d.S("jeton"));
                return new ReponseServeur { Statut = (int)rep.StatusCode, Donnees = d };
            }
        }

        public static bool MettreAJourPacksPerso()
        {
            var s = Session();
            if (s == null || Config.S("serveur") == "") { PacksPerso = new List<JObj>(); return false; }
            string t = LireAvecJeton(UrlServeur("/packs"), s.Jeton);
            if (t == SessionInvalide) { DeconnecterDiscord(); return false; }
            DefinirDonneesPerso(Json.ParseObj(t), s);
            return true;
        }

        public static string SignaturePerso()
        {
            string p = string.Join(";", PacksPerso.Select(x => $"{x.S("nom")}|{x.S("version")}|{x.S("lien")}"));
            string l = string.Join(";", PacksPublics.Select(x => $"{x.S("nom")}|{x.S("lien")}"));
            return $"{p}#{l}#{Membre}#{Vip}#{Json.Ecrire(AccesPacks, false)}#{Json.Ecrire(PrixPacks, false)}#{Json.Ecrire(PromosPacks, false)}#{string.Join(",", DemandesAchat.OrderBy(x => x))}";
        }

        // ---- VIP et packs payants (v2.2) : le serveur dit, pour chaque pack, gratuit / vip / achete / payant
        public static bool Vip;
        public static JObj AccesPacks = new JObj();
        public static JObj PrixPacks = new JObj();
        public static HashSet<string> DemandesAchat = new HashSet<string>();
        public static Dictionary<string, int> Telechargements = new Dictionary<string, int>();

        public static string AccesPack(JObj pack) => pack == null || pack.S("id") == "" ? "" : AccesPacks.S(pack.S("id"));
        public static bool PackPayantBloque(JObj pack) => AccesPack(pack) == "payant";
        public static string PrixPack(JObj pack) => pack == null ? "" : PrixPacks.S(pack.S("id"));
        public static bool PaypalActif;
        public static JObj PromosPacks = new JObj();

        // Promo en cours : prix normal (barré) et fin ; null sinon
        public static (string Normal, DateTime Fin)? PromoPack(JObj pack)
        {
            var p = pack == null ? null : PromosPacks.O(pack.S("id"));
            if (p == null || !DateTimeOffset.TryParse(p.S("fin"), CultureInfo.InvariantCulture, DateTimeStyles.None, out var fin)) return null;
            var local = fin.LocalDateTime;
            return local > DateTime.Now ? (p.S("normal"), local) : ((string, DateTime)?)null;
        }

        // « 3,50 € au lieu de 6 €  ·  jusqu'au 24/12 »
        public static string TextePromo(JObj pack)
        {
            var p = PromoPack(pack);
            if (p == null) return "";
            return $"{PrixPack(pack)} au lieu de {p.Value.Normal}  ·  jusqu'au {p.Value.Fin.ToString("dd/MM HH'h'mm", CultureInfo.GetCultureInfo("fr-FR"))}";
        }

        // Commandes PayPal pas encore finalisées, gardées sur ce PC (param « paypal_en_cours » : { idCommande: idPack }).
        // La vérification en arrière-plan les finalise : un paiement validé après la fermeture de l'appli débloque quand même le pack.
        static readonly object verrouCommandes = new object();

        public static void AjouterCommandePaypal(string commande, string pack)
        {
            lock (verrouCommandes) { var o = Parametres()?.O("paypal_en_cours") ?? new JObj(); o[commande] = pack; SetParametre("paypal_en_cours", o); }
        }

        public static void RetirerCommandePaypal(string commande)
        {
            lock (verrouCommandes)
            {
                var o = Parametres()?.O("paypal_en_cours");
                if (o == null || !o.Has(commande)) return;
                var n = new JObj(); foreach (var kv in o) if (kv.Key != commande) n[kv.Key] = kv.Value;
                SetParametre("paypal_en_cours", n);
            }
        }

        // Thread de fond : renvoie les ids des packs dont le paiement vient d'être validé
        public static List<string> FinaliserCommandesPaypal()
        {
            var payes = new List<string>();
            JObj o;
            lock (verrouCommandes) o = Parametres()?.O("paypal_en_cours");
            if (o == null || Session() == null) return payes;
            foreach (var kv in o.ToList())
            {
                try
                {
                    var e = RequeteServeur("GET", "/paypal/commande?id=" + Uri.EscapeDataString(kv.Key));
                    string statut = e.Donnees?.S("statut") ?? "";
                    if (e.Statut == 200 && statut == "paye") { payes.Add(Json.Texte(kv.Value)); RetirerCommandePaypal(kv.Key); }
                    else if ((e.Statut == 200 && statut == "annule") || e.Statut == 404) RetirerCommandePaypal(kv.Key);
                }
                catch { }
            }
            return payes;
        }

        // Packs achetés (débloqués après paiement), pour « Mes achats »
        public static List<string> PacksAchetes() => AccesPacks.Where(kv => Json.Texte(kv.Value) == "achete").Select(kv => kv.Key).ToList();

        // Compteurs publics de téléchargements (un joueur compte une fois par pack)
        public static void LireTelechargements()
        {
            if (Config.S("serveur") == "") return;
            try
            {
                var d = Json.ParseObj(LireAvecJeton(UrlServeur("/compteurs"), null)).O("telechargements");
                if (d == null) return;
                var r = new Dictionary<string, int>();
                foreach (var kv in d) r[kv.Key] = (int)Json.Nombre(kv.Value);
                Telechargements = r;
            }
            catch { }
        }

        // Après une installation réussie d'un de mes packs : compté une fois par joueur (sans session : rien)
        public static void SignalerTelechargement(JObj pack)
        {
            if (pack == null || pack.B("local") || PackCustom(pack) || pack.S("id") == "" || Session() == null || Config.S("serveur") == "") return;
            string id = pack.S("id");
            Task.Run(() =>
            {
                try
                {
                    var r = RequeteServeur("POST", "/telechargement", new JObj { ["pack"] = id });
                    if (r.Statut == 200 && r.Donnees != null) { int n = (int)r.Donnees.N("telechargements"); if (n > 0) Telechargements[id] = n; }
                }
                catch { }
            });
        }

        // Réponse de /packs : packs perso du joueur, statut de membre et liens de mes packs (jamais écrits dans packs.json)
        public static void DefinirDonneesPerso(JObj d, SessionDiscord s)
        {
            if (d.S("jeton") != "") SetParametre("discord_jeton", d.S("jeton"));
            PacksPerso = d.Objets("packs").Where(Sorti).Select(p => { p["perso"] = true; return p; }).ToList();
            var u = d.O("utilisateur");
            Membre = u != null && u.B("membre");
            Vip = u != null && u.B("vip");
            AccesPacks = d.O("acces") ?? new JObj();
            PrixPacks = d.O("prix") ?? new JObj();
            DemandesAchat = new HashSet<string>(d.A("demandes").Select(Json.Texte));
            PaypalActif = d.B("paypal");
            PromosPacks = d.O("promos") ?? new JObj();
            if (u != null && u.S("nom") != "" && u.S("nom") != s.Nom) SetParametre("discord_nom", u.S("nom"));
            if (u != null && u.S("avatar") != s.Avatar) SetParametre("discord_avatar", u.S("avatar"));
            EffacerLiensServeur();
            DerniersLiens = d.O("liens");
            DefinirLiensServeur();
        }

        public static bool PackCustom(JObj pack) => pack.B("perso") || pack.B("custom");

        static IEnumerable<JObj> TousPacksPublics() => PacksTous ?? PacksPublics;

        public static void DefinirLiensServeur()
        {
            var l = DerniersLiens;
            if (l == null) return;
            foreach (var p in TousPacksPublics())
            {
                string id = p.S("id");
                if (id != "" && l.Has(id) && p.S("lien") == "") { p["lien"] = l.S(id); p["lien_serveur"] = true; }
            }
        }

        public static void EffacerLiensServeur()
        {
            foreach (var p in TousPacksPublics()) if (p.B("lien_serveur")) { p["lien"] = ""; p["lien_serveur"] = false; }
        }

        public static void DeconnecterDiscord()
        {
            foreach (var k in new[] { "discord_jeton", "discord_id", "discord_nom", "discord_avatar" }) SetParametre(k, "");
            PacksPerso = new List<JObj>();
            Membre = false;
            Vip = false; AccesPacks = new JObj(); PrixPacks = new JObj(); DemandesAchat = new HashSet<string>(); PaypalActif = false; PromosPacks = new JObj();
            EffacerLiensServeur();
        }

        // ---------------------------------------------------------------- Sorties programmées (7734 Studio)
        // « sortie » : absent = sorti, « brouillon » = caché, sinon date ISO avec fuseau.
        public static DateTimeOffset? DateSortie(JObj o)
        {
            string v = o.S("sortie");
            if (v == "" || v == "brouillon") return null;
            if (DateTimeOffset.TryParse(v, CultureInfo.InvariantCulture, DateTimeStyles.None, out var d)) return d;
            return null;
        }

        public static bool Sorti(JObj o)
        {
            if (o.S("sortie") == "") return true;
            var d = DateSortie(o);
            return d.HasValue && d.Value <= DateTimeOffset.Now;
        }

        public static void DefinirCatalogue(JObj config)
        {
            PacksTous = config.Objets("packs").ToList();
            ActusToutes = config.Objets("actus").ToList();
            MettreAJourVisibles();
        }

        public static string SignatureDesVisibles()
        {
            string p = string.Join(";", (PacksTous ?? new List<JObj>()).Where(Sorti).Select(x => x.S("nom")));
            string a = string.Join(";", ActusToutes.Where(Sorti).Select(x => x.S("id")));
            return $"{p}#{a}";
        }

        public static void MettreAJourVisibles()
        {
            PacksPublics = (PacksTous ?? new List<JObj>()).Where(Sorti).ToList();
            Config["actus"] = ActusToutes.Where(Sorti).Cast<object>().ToList();
            SignatureVisibles = SignatureDesVisibles();
            DefinirLiensServeur();
        }

        // ---------------------------------------------------------------- Pack en place
        // Liste affichée : packs perso du joueur, puis mes packs (rempli par l'interface)
        public static List<JObj> Packs = new List<JObj>();

        public static string ExeFiveM()
        {
            if (string.IsNullOrEmpty(CheminFiveM)) return null;
            string exe = Path.Combine(Path.GetDirectoryName(CheminFiveM.TrimEnd('\\')), "FiveM.exe");
            return File.Exists(exe) ? exe : null;
        }

        public sealed class PackActif { public JObj Pack; public string Etat; }

        // Etat = « vanilla », « ajour », « maj » ou « aucun »
        public static PackActif PackEnPlace()
        {
            var couches = Couches(CheminFiveM);
            if (couches.Count > 0 && couches[couches.Count - 1].Etat.S("type") == "vanilla") return new PackActif { Etat = "vanilla" };
            foreach (var p in Packs)
            {
                string e = EtatPack(p, couches);
                if (e != "absent") return new PackActif { Pack = p, Etat = e };
            }
            return new PackActif { Etat = "aucun" };
        }

        // ---------------------------------------------------------------- Notifications Windows
        // Nouveau pack, pack du mois, nouveau pack perso, mise à jour du pack installé. Chaque nouveauté n'est annoncée qu'une fois.
        public sealed class Nouveaute { public string Cle, Titre, Texte, Pack, Aussi; }

        // Pack du mois : config « a_la_une.pack », ou un pack « à la une à sa sortie » (7734 Studio) s'il est sorti après le choix manuel
        public static JObj PackALaUne()
        {
            var aLaUne = Config?.O("a_la_une");
            string nom = aLaUne?.S("pack") ?? "";
            var auto = Packs.Where(p => !PackCustom(p) && p.B("une_a_sortie") && DateSortie(p).HasValue)
                            .OrderByDescending(p => DateSortie(p).Value.UtcDateTime).FirstOrDefault();
            if (auto != null)
            {
                DateTimeOffset? manuel = null;
                if (aLaUne != null && DateTimeOffset.TryParse(aLaUne.S("date"), CultureInfo.InvariantCulture, DateTimeStyles.None, out var dm)) manuel = dm;
                if (!manuel.HasValue || DateSortie(auto).Value > manuel.Value) return auto;
            }
            return Packs.FirstOrDefault(p => p.S("nom") == nom && !PackCustom(p))
                ?? Packs.FirstOrDefault(p => !PackCustom(p))
                ?? Packs.FirstOrDefault();
        }

        public static List<Nouveaute> Nouveautes()
        {
            var res = new List<Nouveaute>();
            var une = PackALaUne();
            var couches = Couches(CheminFiveM);
            foreach (var p in Packs)
            {
                string nom = p.S("nom");
                if (nom == "") continue;
                if (p.B("local")) continue;
                if (p.B("perso")) res.Add(new Nouveaute { Cle = "perso:" + nom, Titre = "Ton pack perso est prêt : " + nom, Texte = "Il t'attend dans l'appli 7734. Clique pour le voir.", Pack = nom });
                else if (une != null && une.S("nom") == nom) res.Add(new Nouveaute { Cle = "une:" + nom, Titre = "Pack du mois : " + nom, Texte = "Disponible maintenant dans l'appli 7734.", Pack = nom, Aussi = "pack:" + nom });
                else res.Add(new Nouveaute { Cle = "pack:" + nom, Titre = "Nouveau pack : " + nom, Texte = "Disponible maintenant dans l'appli 7734.", Pack = nom });
                if (!string.IsNullOrEmpty(CheminFiveM) && EtatPack(p, couches) == "maj")
                {
                    var quoi = HistoriquePack(p).FirstOrDefault(h => h.S("version") == p.S("version"));
                    string texte = quoi != null ? Regex.Split(quoi.S("texte").Trim(), "\r?\n")[0] : "Une nouvelle version de ton pack est disponible. Clique pour l'installer.";
                    if (texte.Length > 180) texte = texte.Substring(0, 177) + "...";
                    res.Add(new Nouveaute { Cle = $"maj:{nom}:{p.S("version")}:{p.S("lien")}", Titre = "Mise à jour de " + nom, Texte = texte, Pack = nom });
                }
            }
            return res;
        }

        // Renvoie la notification à montrer (ou null) et note toutes les nouveautés comme vues
        public static Nouveaute NouveautesAAnnoncer(bool silencieux = false)
        {
            var p = Parametres();
            bool premiere = p == null || !p.Has("notifs_vues");
            var vues = new HashSet<string>(premiere ? Enumerable.Empty<string>() : p.A("notifs_vues").Select(Json.Texte).Where(v => v != ""));
            var nouvelles = Nouveautes().Where(n => !vues.Contains(n.Cle)).ToList();
            if (nouvelles.Count == 0 && !premiere) return null;
            foreach (var n in nouvelles) { vues.Add(n.Cle); if (n.Aussi != null) vues.Add(n.Aussi); }
            SetParametre("notifs_vues", vues.Cast<object>().ToList());
            if (premiere || silencieux || (p != null && p.B("notifs_off"))) return null;
            // Pack du mois annoncé : pas de seconde bulle « Nouveau pack » pour le même
            var aMontrer = nouvelles.Where(n => !nouvelles.Any(x => x.Aussi == n.Cle)).ToList();
            if (aMontrer.Count == 0) return null;
            if (aMontrer.Count == 1) return aMontrer[0];
            return new Nouveaute { Titre = $"{aMontrer.Count} nouveautés dans 7734", Texte = string.Join("\n", aMontrer.Select(n => n.Titre)), Pack = aMontrer[0].Pack };
        }
    }
}
