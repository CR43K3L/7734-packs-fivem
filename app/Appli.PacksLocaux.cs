using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text.RegularExpressions;

namespace Sept734
{
    // ---------------------------------------------------------------- Packs locaux (ajoutés par le joueur)
    // Le joueur donne ses dossiers mods, plugins, citizen et son ENB : l'appli les range dans une archive sur ce PC
    // (%LOCALAPPDATA%\7734\packs-locaux\<id>.zip), dans la forme que l'installation comprend déjà :
    //   FiveM.app/mods/..., FiveM.app/plugins/..., FiveM.app/citizen/..., GTA5/... (ENB, à la racine de GTA V)
    // Il s'installe ensuite comme mes packs (couche restaurable), sans téléchargement.
    public static partial class Appli
    {
        public static readonly string DossierPacksLocaux = Path.Combine(LocalAppData, @"7734\packs-locaux");
        static string FichierPacksLocaux => Path.Combine(DossierPacksLocaux, "packs.json");

        public static string CheminPackLocal(JObj pack)
        {
            string id = pack.S("id");
            if (!Regex.IsMatch(id, "^local-[a-z0-9]{8,32}$")) return null;
            return Path.Combine(DossierPacksLocaux, id + ".zip");
        }

        public static List<JObj> PacksLocaux()
        {
            try
            {
                if (!File.Exists(FichierPacksLocaux)) return new List<JObj>();
                var l = Json.Parse(File.ReadAllText(FichierPacksLocaux, Utf8SansBom));
                return Json.Liste(l).OfType<JObj>().Where(p => { p["local"] = true; return CheminPackLocal(p) != null; }).ToList();
            }
            catch { return new List<JObj>(); }
        }

        static void EnregistrerPacksLocaux(List<JObj> packs)
        {
            Directory.CreateDirectory(DossierPacksLocaux);
            string tmp = FichierPacksLocaux + ".tmp";
            File.WriteAllText(tmp, Json.Ecrire(packs.Cast<object>().ToList()), Utf8SansBom);
            if (File.Exists(FichierPacksLocaux)) File.Replace(tmp, FichierPacksLocaux, null); else File.Move(tmp, FichierPacksLocaux);
        }

        // Ce que le joueur a choisi dans l'assistant (chaque dossier est facultatif, au moins un)
        public sealed class SourcesPackLocal { public string Nom, Mods, Plugins, Citizen, Enb; }

        public static readonly string[] FichiersEnbConnus = { "d3d11.dll", "dxgi.dll", "d3dcompiler_46e.dll", "enbseries.ini", "enblocal.ini", "enbhost.exe", "ReShade.ini", "ReShadePreset.ini" };

        // Dossier ENB valable : contient au moins un fichier ENB / ReShade connu, à sa racine
        public static bool DossierEnbValable(string dossier) =>
            Directory.Exists(dossier) && FichiersEnbConnus.Any(f => File.Exists(Path.Combine(dossier, f)));

        // Le joueur montre parfois le dossier parent (ex. « Mon pack » qui contient mods) : on descend dans le bon
        public static string DossierAttendu(string choisi, string nom)
        {
            if (string.IsNullOrEmpty(choisi) || !Directory.Exists(choisi)) return choisi;
            if (Path.GetFileName(choisi.TrimEnd('\\')).Equals(nom, StringComparison.OrdinalIgnoreCase)) return choisi;
            string dedans = Path.Combine(choisi, nom);
            return Directory.Exists(dedans) ? dedans : choisi;
        }

        static IEnumerable<(string fichier, string entree)> FichiersDe(string dossier, string prefixe)
        {
            if (string.IsNullOrEmpty(dossier) || !Directory.Exists(dossier)) yield break;
            string racine = Path.GetFullPath(dossier).TrimEnd('\\') + "\\";
            foreach (var f in Directory.EnumerateFiles(racine, "*", SearchOption.AllDirectories))
            {
                string nom = Path.GetFileName(f).ToLowerInvariant();
                if (nom == "desktop.ini" || nom == "thumbs.db") continue;
                yield return (f, prefixe + f.Substring(racine.Length).Replace('\\', '/'));
            }
        }

        public static JObj CreerPackLocal(SourcesPackLocal s)
        {
            string nom = (s.Nom ?? "").Trim();
            if (nom == "") throw new Exception("Donne un nom à ton pack.");
            if (nom.Length > 40) nom = nom.Substring(0, 40);
            var fichiers = new List<(string fichier, string entree)>();
            var elements = new List<object>();
            void Ajouter(string dossier, string prefixe, string libelle)
            {
                var l = FichiersDe(dossier, prefixe).ToList();
                if (l.Count == 0) return;
                fichiers.AddRange(l); elements.Add(libelle);
            }
            Ajouter(DossierAttendu(s.Mods, "mods"), "FiveM.app/mods/", "Mods");
            Ajouter(DossierAttendu(s.Plugins, "plugins"), "FiveM.app/plugins/", "Plugins");
            Ajouter(DossierAttendu(s.Citizen, "citizen"), "FiveM.app/citizen/", "Citizen");
            bool enb = !string.IsNullOrEmpty(s.Enb);
            if (enb)
            {
                if (!DossierEnbValable(s.Enb)) throw new Exception("Ce dossier ne contient pas d'ENB (d3d11.dll, enbseries.ini...). Choisis le dossier où se trouvent ces fichiers.");
                Ajouter(s.Enb, "GTA5/", "ENB");
            }
            if (fichiers.Count == 0) throw new Exception("Aucun fichier trouvé dans les dossiers choisis.");

            long total = fichiers.Sum(f => new FileInfo(f.fichier).Length);
            VerifierEspaceLibre(LocalAppData, total + 512 * Mo, "l'enregistrement du pack");
            Directory.CreateDirectory(DossierPacksLocaux);
            string id = "local-" + Guid.NewGuid().ToString("N").Substring(0, 12);
            var pack = new JObj { ["id"] = id, ["nom"] = nom, ["local"] = true };
            string zip = CheminPackLocal(pack), partiel = zip + ".part";
            Journal($"Enregistrement de « {nom} » : {fichiers.Count} fichiers ({FormatTaille(total)})…");
            var chrono = Stopwatch.StartNew(); long fait = 0, dernier = -1000;
            try
            {
                using (var flux = new FileStream(partiel, FileMode.Create, FileAccess.Write))
                using (var z = new ZipArchive(flux, ZipArchiveMode.Create))
                {
                    var tampon = new byte[1 << 20];
                    foreach (var (fichier, entree) in fichiers)
                    {
                        VerifierPasArret();
                        // Pas de compression : les .rpf et textures ne se compressent presque pas, et c'est bien plus rapide
                        var e = z.CreateEntry(entree, CompressionLevel.NoCompression);
                        e.LastWriteTime = File.GetLastWriteTime(fichier);
                        using (var src = File.OpenRead(fichier))
                        using (var dst = e.Open())
                        {
                            int n;
                            while ((n = src.Read(tampon, 0, tampon.Length)) > 0)
                            {
                                dst.Write(tampon, 0, n);
                                fait += n;
                                if (chrono.ElapsedMilliseconds - dernier >= 150)
                                {
                                    dernier = chrono.ElapsedMilliseconds;
                                    double fr = (double)fait / Math.Max(1, total);
                                    string eta = chrono.Elapsed.TotalSeconds >= 2 && fr > 0 ? FormatDuree(chrono.Elapsed.TotalSeconds * (1 - fr) / fr) : "";
                                    Progression(fr * 100, $"Enregistrement  ·  {FormatTaille(fait)} sur {FormatTaille(total)}", eta);
                                }
                            }
                        }
                    }
                }
                File.Move(partiel, zip);
            }
            catch
            {
                try { File.Delete(partiel); } catch { }
                throw;
            }
            pack["version"] = "";
            pack["date"] = MaintenantTexte();
            pack["taille"] = FormatTaille(total);
            pack["elements"] = elements;
            if (enb) pack["dossier_gta"] = true;
            var tous = PacksLocaux();
            tous.Add(pack);
            EnregistrerPacksLocaux(tous);
            Progression(100, "Pack enregistré");
            Journal($"« {nom} » est enregistré dans l'appli ({string.Join(", ", elements)}).");
            return pack;
        }

        public static void SupprimerPackLocal(JObj pack)
        {
            string z = CheminPackLocal(pack);
            if (z != null && File.Exists(z)) File.Delete(z);
            EnregistrerPacksLocaux(PacksLocaux().Where(p => p.S("id") != pack.S("id")).ToList());
        }

        public static void RenommerPackLocal(JObj pack, string nom)
        {
            nom = (nom ?? "").Trim();
            if (nom == "") return;
            var tous = PacksLocaux();
            foreach (var p in tous) if (p.S("id") == pack.S("id")) p["nom"] = nom.Length > 40 ? nom.Substring(0, 40) : nom;
            EnregistrerPacksLocaux(tous);
        }
    }
}
