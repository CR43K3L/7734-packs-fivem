using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using static Sept734.Appli;

namespace Sept734
{
    public static partial class Interface
    {
        // ---------------------------------------------------------------- Contrôle segmenté
        public sealed class Segments { public Border Piste; public List<RadioButton> Radios = new List<RadioButton>(); public string Choisi => Radios.FirstOrDefault(r => r.IsChecked == true)?.Tag as string; }

        public static Segments NouveauxSegments(string groupe, IEnumerable<(string libelle, string valeur)> choix, int defaut)
        {
            var s = new Segments { Piste = new Border { CornerRadius = new CornerRadius(8), Padding = new Thickness(2), Background = Pinceau("#3A3A3C") } };
            var sp = new StackPanel { Orientation = Orientation.Horizontal };
            s.Piste.Child = sp;
            int k = 0;
            foreach (var c in choix)
            {
                var rb = new RadioButton { Style = RessourceXaml<Style>("Segment"), GroupName = groupe, Content = c.libelle, Tag = c.valeur, IsChecked = k == defaut };
                sp.Children.Add(rb); s.Radios.Add(rb); k++;
            }
            return s;
        }

        // ---------------------------------------------------------------- Page import (QuantV ou mise à jour .zip)
        static string fichierMaj;
        static InfosQuantV infosQuantV;
        static string carteGpu;
        static Segments segVariante, segPreset;
        static List<CheckBox> optionsQuantV = new List<CheckBox>();
        static CheckBox chkCacheQuantV;
        public static bool EstAdmin;

        static string CarteGpu() { if (carteGpu == null) try { carteGpu = CarteGraphique() ?? ""; } catch { carteGpu = ""; } return carteGpu; }

        static void ChoisirFichierMaj(string chemin)
        {
            string ext = Path.GetExtension(chemin).ToLowerInvariant();
            if (ext != ".zip" && ext != ".rar" && ext != ".7z") { Alerte("Format non pris en charge", "Choisissez un fichier .zip (ou .rar / .7z si 7-Zip est installé)."); return; }
            fichierMaj = chemin;
            string taille = FormatTaille(new FileInfo(chemin).Length);
            C.TxtDepot.Text = Path.GetFileName(chemin);
            C.BtnChoisirFichier.Content = "Changer de fichier…";
            C.BtnInstallerMaj.IsEnabled = true;
            infosQuantV = null;
            try { infosQuantV = LireInfosQuantV(chemin); } catch { }
            if (infosQuantV != null)
            {
                C.TxtDepotSous.Text = $"{taille}  ·  QuantV FiveM détecté";
                C.ZoneDepot.Height = 170;
                PreparerOptionsQuantV(infosQuantV);
                C.ZoneQuantV.Visibility = Visibility.Visible;
                C.BtnInstallerMaj.Content = "Installer QuantV";
                EtapeQuantV(2);
                C.TxtNoteImport.Text = !string.IsNullOrEmpty(CheminFiveM) && EnbPlugins(CheminFiveM)
                    ? "ENB détecté : il est gardé. Annulable depuis Paramètres."
                    : "L'ancien ReShade est mis de côté. Annulable depuis Paramètres.";
            }
            else
            {
                C.TxtDepotSous.Text = $"{taille}  ·  prêt à installer";
                C.ZoneQuantV.Visibility = Visibility.Collapsed;
                C.BtnInstallerMaj.Content = "Installer";
                EtapeQuantV(3);
                C.TxtNoteImport.Text = "Installée par-dessus ce qui est en place. Annulable depuis Paramètres.";
            }
        }

        static void PreparerOptionsQuantV(InfosQuantV infos)
        {
            var liste = C.ListeOptionsQuantV;
            liste.Children.Clear();
            segVariante = null; segPreset = null; optionsQuantV = new List<CheckBox>();
            bool premier = true;
            if (infos.Variantes.Count > 1)
            {
                // Variante par défaut en premier (présélectionnée)
                var vs = infos.Variantes.OrderBy(v => !v.Defaut).ToList();
                var choix = vs.Select(v => (v.Ancienne ? "Ancienne (GTX 1000)" : v.Defaut ? "Récente (par défaut)" : v.Dossier, v.Dossier)).ToList();
                int indexDefaut = 0;
                string sous = "Choix du ReShade (Part2). Dans le doute : Récente.";
                string gpu = CarteGpu();
                if (gpu != "")
                {
                    bool ancienne = CarteAncienne(gpu);
                    if (ancienne) for (int k = 0; k < vs.Count; k++) if (vs[k].Ancienne) indexDefaut = k;
                    string court = Regex.Replace(gpu, @"^(NVIDIA|AMD|Intel\(R\))\s+", "");
                    sous = $"Détectée : {court}  →  {(ancienne ? "Ancienne" : "Récente")}";
                }
                segVariante = NouveauxSegments("qv_variante", choix, indexDefaut);
                liste.Children.Add(NouvelleLigne("Carte graphique", sous, segVariante.Piste));
                premier = false;
            }
            foreach (var o in infos.Options)
            {
                if (!premier) liste.Children.Add(NouveauSeparateur());
                premier = false;
                var cb = NouvelInterrupteur(false); cb.Tag = o.Dossier;
                optionsQuantV.Add(cb);
                liste.Children.Add(NouvelleLigne(o.Nom, o.Desc, cb));
            }
            if (infos.Presets.Count > 0)
            {
                if (!premier) liste.Children.Add(NouveauSeparateur());
                premier = false;
                var choix = new List<(string, string)> { ("QuantV", "") };
                choix.AddRange(infos.Presets.Select(p => (p.Nom, p.Dossier)));
                segPreset = NouveauxSegments("qv_preset", choix, 0);
                liste.Children.Add(NouvelleLigne("Rendu visuel", "Preset ReShade, à choisir aussi dans le menu ReShade en jeu", segPreset.Piste));
            }
            if (!premier) liste.Children.Add(NouveauSeparateur());
            chkCacheQuantV = NouvelInterrupteur(true);
            liste.Children.Add(NouvelleLigne("Vider le cache après", "Recommandé par QuantV après chaque mise à jour", chkCacheQuantV));
        }

        static ChoixQuantV ChoixQuantVActuel()
        {
            string variante = segVariante?.Choisi ?? (infosQuantV.Variantes.Count == 1 ? infosQuantV.Variantes[0].Dossier : null);
            string preset = segPreset?.Choisi;
            return new ChoixQuantV
            {
                Variante = variante,
                Options = optionsQuantV.Where(c => c.IsChecked == true).Select(c => (string)c.Tag).ToList(),
                Preset = string.IsNullOrEmpty(preset) ? null : preset,
                Cache = chkCacheQuantV?.IsChecked == true,
                GarderEnb = true   // l'ENB des packs est toujours conservé
            };
        }

        static void EtapeQuantV(int etape)
        {
            for (int n = 1; n <= 3; n++)
            {
                var b = C.Trouver<Border>("EtapeQ" + n);
                if (b == null) continue;
                if (n <= etape) { b.SetResourceReference(Border.BackgroundProperty, "Accent"); b.Opacity = 1; }
                else { b.Background = Pinceau("#26FFFFFF"); b.Opacity = 0.75; }
            }
        }

        public static void ReinitialiserPageImport()
        {
            EtapeQuantV(1);
            if (C.FondImport != null && C.FondImport.Background == null)
            {
                var une = PackALaUne();
                var img = une != null ? NouvelleImage(ImageScene(une), 900) : null;
                if (img != null) C.FondImport.Background = img;
            }
            fichierMaj = null; infosQuantV = null;
            if (EstAdmin)
            {
                // Windows bloque le glisser-déposer vers une application lancée en administrateur
                C.TxtDepot.Text = "Choisissez le .zip de la mise à jour QuantV";
                C.TxtDepotSous.Text = "Fichier .zip  ·  glisser-déposer indisponible en mode administrateur";
            }
            else { C.TxtDepot.Text = "Dépose le .zip ici"; C.TxtDepotSous.Text = "ou clique sur le bouton"; }
            C.ZoneDepot.Height = 250;
            C.ZoneQuantV.Visibility = Visibility.Collapsed;
            C.BtnChoisirFichier.Content = "Choisir un fichier…";
            C.BtnInstallerMaj.Content = "Installer";
            C.BtnInstallerMaj.IsEnabled = false;
        }

        // ---------------------------------------------------------------- Paramètres : cache, sauvegardes, packs gardés
        static void MettreAJourPageCache()
        {
            C.ListeCache.Children.Clear();
            if (string.IsNullOrEmpty(CheminFiveM)) { C.TxtCacheTotal.Text = "Dossier FiveM introuvable."; C.BtnViderCache.IsEnabled = false; return; }
            C.TxtCacheTotal.Text = "Calcul de la taille…";
            string fiveM = CheminFiveM;
            System.Threading.Tasks.Task.Run(() => DossiersCache.Select(dc => (dc, TailleDossier(Path.Combine(fiveM, "data", dc.Nom)))).ToList())
                .ContinueWith(t =>
                {
                    if (t.IsFaulted) return;
                    C.ListeCache.Children.Clear();
                    long total = 0; bool premier = true;
                    foreach (var (dc, taille) in t.Result)
                    {
                        total += taille;
                        if (!premier) C.ListeCache.Children.Add(NouveauSeparateur());
                        premier = false;
                        C.ListeCache.Children.Add(NouvelleLigne(dc.Libelle, null, NouveauTexte(FormatTaille(taille), 13, "SemiBold", "#98989F")));
                    }
                    C.TxtCacheTotal.Text = $"Total : {FormatTaille(total)} à libérer";
                    C.BtnViderCache.IsEnabled = total > 0;
                }, System.Threading.Tasks.TaskScheduler.FromCurrentSynchronizationContext());
        }

        static void MettreAJourSauvegardes()
        {
            C.ListeCouches.Children.Clear();
            var couches = Couches(CheminFiveM);
            var lien = RessourceXaml<Style>("Lien");
            // Du plus récent au plus ancien : chaque installation est un point où revenir, la plus récente est l'état actuel
            for (int i = couches.Count - 1; i >= 0; i--)
            {
                var e = couches[i].Etat;
                string type;
                switch (e.S("type"))
                {
                    case "maj": type = "Mise à jour"; break;
                    case "nettoyage": type = "Mis de côté (installation propre)"; break;
                    case "vanilla": type = "Jeu vanilla (graphismes mis de côté)"; break;
                    case "recette": type = "Pack créé"; break;
                    default: type = e.S("lien").StartsWith("local:") ? "Ton pack" : "Pack"; break;
                }
                int nb = e.A("ajoutes").Count(x => Json.Vrai(x)) + e.A("remplaces").Count(x => Json.Vrai(x));
                string titre = e.S("version") != "" ? $"{e.S("nom")} {e.S("version")}" : e.S("nom");
                FrameworkElement droite;
                if (i == couches.Count - 1) droite = NouveauTexte("Actuel", 12, "SemiBold", "#98989F");
                else
                {
                    var b = new Button { Style = lien, Content = "Revenir ici", Tag = couches.Count - 1 - i };
                    b.Click += (s, ev) => RevenirAuPoint((int)((Button)s).Tag);
                    droite = b;
                }
                if (i != couches.Count - 1) C.ListeCouches.Children.Add(NouveauSeparateur());
                C.ListeCouches.Children.Add(NouvelleLigne(titre, $"{type}  ·  le {e.S("date")}  ·  {nb} fichiers", droite));
            }
            // Point de départ : le jeu tel qu'il était avant l'appli
            FrameworkElement d0;
            if (couches.Count > 0)
            {
                C.ListeCouches.Children.Add(NouveauSeparateur());
                var b = new Button { Style = lien, Content = "Revenir ici", Foreground = Pinceau("#FF453A"), Tag = couches.Count };
                b.Click += (s, ev) => RevenirAuPoint((int)((Button)s).Tag);
                d0 = b;
            }
            else d0 = NouveauTexte("Actuel", 12, "SemiBold", "#98989F");
            C.ListeCouches.Children.Add(NouvelleLigne("Graphismes d'origine", null, d0));
            C.BtnAnnulerDerniere.IsEnabled = couches.Count > 0;
            C.BtnToutRestaurer.IsEnabled = couches.Count > 0;
            bool vanilla = couches.Count > 0 && couches.Last().Etat.S("type") == "vanilla";
            C.BtnVanilla.IsEnabled = !string.IsNullOrEmpty(CheminFiveM) && !vanilla;
            C.BtnVanilla.Content = vanilla ? "Déjà en vanilla" : "Passer en vanilla";
            C.BtnAnnulerDerniere.Content = vanilla ? "Quitter le vanilla (remettre mes graphismes)" : "Annuler la dernière installation";

            var s2 = SauvegardesReglages();
            if (s2.Count == 0) { C.TxtSauvRegl2.Text = "Réglages graphiques : aucune sauvegarde"; C.TxtSauvRegl2Sous.Text = ""; }
            else
            {
                C.TxtSauvRegl2.Text = "Réglages graphiques : " + (s2.Count == 1 ? "1 sauvegarde" : $"{s2.Count} sauvegardes");
                C.TxtSauvRegl2Sous.Text = "La plus récente : " + s2[0].LastWriteTime.ToString("dd/MM/yyyy HH:mm");
            }
            C.TxtSauvRegl2Sous.Visibility = C.TxtSauvRegl2Sous.Text != "" ? Visibility.Visible : Visibility.Collapsed;
            C.BtnRestaurerReglages.IsEnabled = s2.Count > 0;

            // Packs gardés sur le PC
            var a = ArchivesGardees();
            if (a.Count == 0)
            {
                C.TxtArchives.Text = "Packs gardés sur ce PC : aucun";
                C.TxtArchivesSous.Text = $"Après une installation, le pack reste sur ton PC (les {MaxArchives} derniers) : y revenir se fait en quelques secondes, sans retélécharger.";
            }
            else
            {
                long total = a.Sum(f => f.Length);
                string noms = string.Join(", ", a.Select(f => Regex.Split(f.Name, "__")[0].Replace('-', ' ')));
                C.TxtArchives.Text = "Packs gardés sur ce PC : " + (a.Count == 1 ? "1 pack" : $"{a.Count} packs") + $"  ·  {FormatTaille(total)}";
                C.TxtArchivesSous.Text = $"{noms} : réinstallables en quelques secondes, sans retélécharger.";
            }
            C.BtnViderArchives.IsEnabled = a.Count > 0;
        }

        static bool chargementParam;

        // Paramètres > Mes achats : visible une fois connecté avec Discord
        public static void MettreAJourMesAchats()
        {
            var zone = C.Trouver<StackPanel>("ZoneMesAchats");
            if (zone == null) return;
            var s = Session();
            zone.Visibility = s != null && Membre ? Visibility.Visible : Visibility.Collapsed;
            if (zone.Visibility != Visibility.Visible) return;
            var liste = C.ListeMesAchats;
            liste.Children.Clear();
            string NomDe(string id) => DecouperNomPack(Packs.FirstOrDefault(p => p.S("id") == id)?.S("nom") ?? id).Nom;
            var achetes = PacksAchetes();
            var payants = Packs.Where(p => AccesPack(p) == "payant" || AccesPack(p) == "vip").ToList();
            if (Vip) C.TxtStatutAchats.Text = payants.Count > 0 ? $"Membre VIP : les {payants.Count} pack{(payants.Count > 1 ? "s" : "")} payant{(payants.Count > 1 ? "s" : "")} sont inclus." : "Membre VIP : tous mes packs sont inclus.";
            else C.TxtStatutAchats.Text = achetes.Count == 0 ? "Aucun pack acheté pour le moment." : $"{achetes.Count} pack{(achetes.Count > 1 ? "s" : "")} acheté{(achetes.Count > 1 ? "s" : "")}, à toi pour toujours (mises à jour comprises).";
            foreach (var id in achetes) liste.Children.Add(NouveauTexte("✓  " + NomDe(id), 12, "Normal", "#C7C7CC"));
            foreach (var p in Packs.Where(PaiementEnCours)) liste.Children.Add(NouveauTexte("…  " + DecouperNomPack(p.S("nom")).Nom + " : paiement en cours", 12, "Normal", "#FFD60A"));
            if (!PaypalActif) foreach (var id in DemandesAchat) liste.Children.Add(NouveauTexte("…  " + NomDe(id) + " : paiement en vérification", 12, "Normal", "#FFD60A"));
        }

        public static void MettreAJourParametres()
        {
            MettreAJourSauvegardes();
            MettreAJourMesAchats();
            var p = Parametres();
            chargementParam = true;
            C.ChkNotifs.IsChecked = !(p != null && p.B("notifs_off"));
            var chkDem = C.Trouver<CheckBox>("ChkDemarrage");
            if (chkDem != null) chkDem.IsChecked = LancementAuDemarrage();
            var chkFond = C.Trouver<CheckBox>("ChkArrierePlan");
            if (chkFond != null) chkFond.IsChecked = GarderEnArrierePlan();
            var chkDiscord = C.Trouver<CheckBox>("ChkStatutDiscord");
            if (chkDiscord != null) chkDiscord.IsChecked = StatutDiscordActif();
            chargementParam = false;
            C.TxtVersionApp.Text = !string.IsNullOrEmpty(VersionApp) ? $"7734  ·  version {VersionApp}" : "7734";
            MettreAJourPageCache();
        }

        // Retire les « nombre » dernières installations (point de restauration choisi dans Paramètres)
        static void RevenirAuPoint(int nombre)
        {
            var couches = Couches(CheminFiveM);
            if (nombre <= 0 || nombre > couches.Count) return;
            string titre, msg;
            if (nombre == couches.Count)
            {
                titre = "Revenir aux graphismes d'origine ?";
                msg = "Tout ce que l'appli a installé est retiré, et tes fichiers d'origine sont remis en place.";
            }
            else
            {
                var cible = couches[couches.Count - 1 - nombre].Etat;
                titre = $"Revenir à « {cible.S("nom")} » ?";
                string apres = string.Join(", ", couches.Skip(couches.Count - nombre).Select(c => c.Etat.S("nom")));
                msg = $"Ce qui a été installé après est retiré ({apres}). Les fichiers sont remis exactement comme à ce moment-là.";
            }
            if (!Alerte(titre, msg, true, "Revenir ici")) return;
            Operation(null, "Restauration…", () =>
            {
                VerifierFiveMFerme();
                VerifierCouchesModifiables(CheminFiveM);
                for (int k = 0; k < nombre; k++) if (!RetirerDerniereCouche(CheminFiveM)) break;
                Progression(100, "Point de restauration remis en place.");
            });
        }

        // ---------------------------------------------------------------- Opérations
        static void RelancerEnAdmin()
        {
            try
            {
                Process.Start(new ProcessStartInfo(Process.GetCurrentProcess().MainModule.FileName) { Verb = "runas", UseShellExecute = true });
                Occupe = false;
                Quitter();
            }
            catch { Alerte("Relance annulée", "Sans le mode administrateur, les packs qui modifient le dossier de GTA V ne peuvent pas être installés."); }
        }

        // Une seule opération à la fois (deux installations en même temps abîmeraient les fichiers),
        // l'appli reste navigable pendant ce temps (l'interface est rafraîchie pendant le travail)
        public static void Operation(Button bouton, string libelle, Action action)
        {
            if (Occupe)
            {
                Alerte("Une opération est en cours", $"Attendez la fin de « {NomOperation} » (voir la carte en bas à gauche) avant d'en lancer une autre.");
                return;
            }
            Occupe = true;
            DemandeArret = false; ArretPossible = false;
            C.BtnArreter.Visibility = Visibility.Collapsed;
            if (string.IsNullOrEmpty(NomOperation)) NomOperation = libelle.TrimEnd('…');
            object ancien = null;
            if (bouton != null) { ancien = bouton.Content; bouton.Content = libelle; }
            C.Barre.Value = 0;
            C.TxtStatut.Text = "Préparation…";
            C.TxtEta.Text = "";
            C.TxtProgTitre.Text = (libelle.TrimEnd('…') + " en cours").ToUpper();
            C.TxtProgNom.Text = NomOperation;
            C.CarteInstalle.Visibility = Visibility.Collapsed;
            C.CarteProgression.Visibility = Visibility.Visible;
            Apparition(C.CarteProgression);
            MettreAJourStatutDiscord();
            try { action(); }
            catch (Exception ex)
            {
                string msg = ex is OperationCanceledException ? "ARRET_DEMANDE" : ex.Message;
                if (msg == "ARRET_DEMANDE")
                {
                    Journal("Téléchargement arrêté à la demande. Rien n'a été installé.");
                    C.TxtStatut.Text = "Téléchargement arrêté.";
                    Alerte("Téléchargement arrêté", "Rien n'a été installé ni modifié dans ton jeu. Ce qui est déjà téléchargé est gardé sur ce PC : relance l'installation pour reprendre là où tu t'es arrêté.");
                }
                else if (msg == "ADMIN_REQUIS")
                {
                    Journal("Droits administrateur nécessaires pour modifier le dossier de GTA V.");
                    C.TxtStatut.Text = "Autorisation nécessaire.";
                    if (Alerte("Autorisation nécessaire", "Ce pack modifie le dossier de GTA V, protégé par Windows. L'application doit être relancée en mode administrateur. Rien n'a été modifié.", true, "Relancer"))
                        RelancerEnAdmin();
                }
                else
                {
                    Journal("ERREUR : " + msg);
                    JournalErreur(ex);
                    C.TxtStatut.Text = "Échec. Cliquez sur « Détails » pour plus d'infos.";
                    Alerte("Une erreur est survenue", msg);
                }
            }
            finally
            {
                Occupe = false;
                DemandeArret = false; ArretPossible = false;
                C.BtnArreter.Visibility = Visibility.Collapsed;
                NomOperation = null;
                if (bouton != null) bouton.Content = ancien;
                C.CarteProgression.Visibility = Visibility.Collapsed;
                C.CarteInstalle.Visibility = Visibility.Visible;
                MettreAJourInstalle();
                MettreAJourEtatsPacks();
                if (C.PageParametres.Visibility == Visibility.Visible) MontrerPage("PageParametres");
                var pl = C.Trouver<FrameworkElement>("PagePacksLocaux");
                if (pl != null && pl.Visibility == Visibility.Visible) MettreAJourPacksLocaux();
                MettreAJourStatutDiscord();
            }
        }

        // ---------------------------------------------------------------- Animations et couleur de chaque pack
        public static void Apparition(UIElement element, int delaiMs = 0)
        {
            if (element == null) return;
            var ease = new CubicEase { EasingMode = EasingMode.EaseOut };
            var t = new TranslateTransform(0, 14);
            element.RenderTransform = t;
            element.Opacity = 0;
            var debut = TimeSpan.FromMilliseconds(delaiMs);
            element.BeginAnimation(UIElement.OpacityProperty, new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(280)) { BeginTime = debut, EasingFunction = ease });
            t.BeginAnimation(TranslateTransform.YProperty, new DoubleAnimation(14, 0, TimeSpan.FromMilliseconds(320)) { BeginTime = debut, EasingFunction = ease });
        }

        static readonly Dictionary<string, Color?> cacheCouleurs = new Dictionary<string, Color?>();

        // Couleur vive la plus présente dans l'image, ajustée pour rester lisible avec du texte blanc
        static Color? CouleurDominante(string chemin)
        {
            if (string.IsNullOrEmpty(chemin) || !File.Exists(chemin)) return null;
            if (cacheCouleurs.TryGetValue(chemin, out var dejà)) return dejà;
            try
            {
                var bi = new BitmapImage();
                bi.BeginInit(); bi.CacheOption = BitmapCacheOption.OnLoad; bi.DecodePixelWidth = 40; bi.UriSource = new Uri(chemin); bi.EndInit();
                var img = new FormatConvertedBitmap(bi, PixelFormats.Bgra32, null, 0);
                int w = img.PixelWidth, h = img.PixelHeight, pas = w * 4;
                var px = new byte[pas * h];
                img.CopyPixels(px, pas, 0);
                var poids = new double[12]; var sr = new double[12]; var sg = new double[12]; var sb = new double[12];
                for (int i = 0; i < px.Length; i += 4)
                {
                    int b = px[i], g = px[i + 1], r = px[i + 2];
                    int max = Math.Max(r, Math.Max(g, b)), min = Math.Min(r, Math.Min(g, b));
                    if (max < 60) continue;
                    double s = (double)(max - min) / max;
                    if (s < 0.3) continue;
                    double d = max - min;
                    double teinte = max == r ? 60 * (((g - b) / d) % 6) : max == g ? 60 * (((b - r) / d) + 2) : 60 * (((r - g) / d) + 4);
                    if (teinte < 0) teinte += 360;
                    int k = (int)Math.Floor(teinte / 30) % 12;
                    double wgt = s * (max / 255.0);
                    poids[k] += wgt; sr[k] += r * wgt; sg[k] += g * wgt; sb[k] += b * wgt;
                }
                int best = -1; double bp = 0;
                for (int k = 0; k < 12; k++) if (poids[k] > bp) { bp = poids[k]; best = k; }
                if (best < 0) { cacheCouleurs[chemin] = null; return null; }
                double rr = sr[best] / bp, gg = sg[best] / bp, bb = sb[best] / bp;
                // Saturation et luminosité ramenées dans une plage « bouton » (vif, texte blanc lisible)
                double mx = Math.Max(rr, Math.Max(gg, bb)), mn = Math.Min(rr, Math.Min(gg, bb));
                double v = mx / 255.0, sat = mx > 0 ? (mx - mn) / mx : 0;
                double vCible = Math.Min(0.86, Math.Max(0.74, v)), sCible = Math.Max(0.62, sat);
                byte F(double c) { double n = mx > mn ? (c - mn) / (mx - mn) : 0; return (byte)Math.Round(255 * vCible * (1 - sCible * (1 - n))); }
                var col = Color.FromRgb(F(rr), F(gg), F(bb));
                // Trop clair pour du texte blanc : on assombrit jusqu'à une luminosité confortable
                for (int k = 0; k < 12; k++)
                {
                    double lum = (0.2126 * col.R + 0.7152 * col.G + 0.0722 * col.B) / 255;
                    if (lum <= 0.5) break;
                    col = Color.FromRgb((byte)(col.R * 0.9), (byte)(col.G * 0.9), (byte)(col.B * 0.9));
                }
                cacheCouleurs[chemin] = col;
                return col;
            }
            catch { return null; }
        }

        public static Color CouleurMarque;
        static Color? couleurCourante, couleurAffichee;
        static Color animDe, animVers;
        static Stopwatch animChrono;
        static DispatcherTimer minuteurCouleur;

        // Remplace la couleur d'accent partout (les éléments y sont liés en ressource dynamique)
        static void DefinirBrosseAccent(Color c)
        {
            var b = new SolidColorBrush(c); b.Freeze();
            BrosseAccent = b;
            couleurAffichee = c;
            Fenetre.Resources["Accent"] = b;
            var g = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(0, 1) };
            g.GradientStops.Add(new GradientStop(Color.FromArgb(0x38, c.R, c.G, c.B), 0));
            g.GradientStops.Add(new GradientStop(Color.FromArgb(0, c.R, c.G, c.B), 0.55));
            g.Freeze();
            if (C.TeinteHaut != null) C.TeinteHaut.Background = g;
        }

        // Change la couleur d'accent de toute l'interface en douceur (0,45 s)
        public static void DefinirAccent(Color? couleur)
        {
            Color c = couleur ?? CouleurMarque;
            if (couleurCourante == c) return;
            couleurCourante = c;
            animDe = couleurAffichee ?? CouleurMarque;
            animVers = c;
            animChrono = Stopwatch.StartNew();
            if (minuteurCouleur == null)
            {
                minuteurCouleur = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(16) };
                minuteurCouleur.Tick += (s, e) =>
                {
                    double t = Math.Min(1.0, animChrono.Elapsed.TotalMilliseconds / 450.0);
                    double k = t < 0.5 ? 4 * t * t * t : 1 - Math.Pow(-2 * t + 2, 3) / 2;
                    DefinirBrosseAccent(Color.FromRgb((byte)(animDe.R + (animVers.R - animDe.R) * k), (byte)(animDe.G + (animVers.G - animDe.G) * k), (byte)(animDe.B + (animVers.B - animDe.B) * k)));
                    if (t >= 1) minuteurCouleur.Stop();
                };
            }
            minuteurCouleur.Start();
        }

        // Couleur choisie dans 7734 Studio, sinon couleur dominante de la couverture
        public static Color? CouleurPack(JObj pack)
        {
            if (pack != null && Regex.IsMatch(pack.S("couleur"), "^#[0-9A-Fa-f]{6}$")) return (Color)ColorConverter.ConvertFromString(pack.S("couleur"));
            string chemin = pack != null && pack.S("image") != "" ? ImageApercu(pack.S("image")) : null;
            return CouleurDominante(chemin ?? FichierLogo);
        }

        // ---------------------------------------------------------------- Galerie, nouveautés, performance
        static readonly List<ImageBrush> imagesGalerie = new List<ImageBrush>();
        static int indexGalerie;

        static void ImageGalerie(int index)
        {
            int n = imagesGalerie.Count;
            if (n == 0) return;
            indexGalerie = ((index % n) + n) % n;
            C.GalImage.Background = imagesGalerie[indexGalerie];
            C.TxtGalCompte.Text = $"{indexGalerie + 1} / {n}";
            C.GalImage.BeginAnimation(UIElement.OpacityProperty, new DoubleAnimation(0.35, 1, TimeSpan.FromMilliseconds(260)));
            for (int i = 0; i < C.GalMiniatures.Children.Count; i++)
            {
                var m = (Border)C.GalMiniatures.Children[i];
                m.BorderBrush = i == indexGalerie ? BrosseAccent : Brushes.Transparent;
                m.Opacity = i == indexGalerie ? 1 : 0.6;
            }
        }

        // « Nouveautés » : une ligne par version ; celles que le joueur n'a pas encore sont marquées
        static void MontrerHistorique(JObj pack)
        {
            C.ListeHistorique.Children.Clear();
            var h = HistoriquePack(pack);
            if (h.Count == 0) { C.ZoneHistorique.Visibility = Visibility.Collapsed; return; }
            C.ZoneHistorique.Visibility = Visibility.Visible;
            var couches = string.IsNullOrEmpty(CheminFiveM) ? new List<Couche>() : Couches(CheminFiveM);
            var nouvelles = EtatPack(pack, couches) == "maj" ? NouveautesDepuis(pack, VersionInstallee(pack, couches)).Select(e => e.S("version")).ToList() : new List<string>();
            var blanc = new SolidColorBrush(Color.FromArgb(0xE6, 255, 255, 255));
            var gris = new SolidColorBrush(Color.FromArgb(0x99, 255, 255, 255));
            int n = 0;
            foreach (var e in h)
            {
                var bloc = new StackPanel();
                if (n > 0) bloc.Margin = new Thickness(0, 16, 0, 0);
                var tete = new StackPanel { Orientation = Orientation.Horizontal };
                tete.Children.Add(new TextBlock { Text = e.S("version") != "" ? "Version " + e.S("version") : "Version", FontSize = 15, FontWeight = FontWeights.SemiBold, Foreground = Brushes.White });
                if (e.S("date") != "") tete.Children.Add(new TextBlock { Text = "  ·  " + FormatDateHistorique(e.S("date")), FontSize = 13, Foreground = gris, VerticalAlignment = VerticalAlignment.Center });
                if (nouvelles.Contains(e.S("version")))
                {
                    var badge = new Border { CornerRadius = new CornerRadius(6), Padding = new Thickness(7, 1, 7, 1), Margin = new Thickness(10, 0, 0, 0), VerticalAlignment = VerticalAlignment.Center };
                    badge.SetResourceReference(Border.BackgroundProperty, "Accent");
                    badge.Child = new TextBlock { Text = "NOUVEAU POUR TOI", FontSize = 10.5, FontWeight = FontWeights.Bold, Foreground = Brushes.White };
                    tete.Children.Add(badge);
                }
                bloc.Children.Add(tete);
                bloc.Children.Add(new TextBlock { Text = e.S("texte").Trim(), FontSize = 14, Foreground = blanc, TextWrapping = TextWrapping.Wrap, LineHeight = 21, Margin = new Thickness(0, 5, 0, 0) });
                C.ListeHistorique.Children.Add(bloc);
                n++;
            }
        }

        static void MontrerGalerie(JObj pack)
        {
            imagesGalerie.Clear();
            C.GalMiniatures.Children.Clear();
            foreach (var url in pack.A("galerie").Select(Json.Texte).Where(x => x != ""))
            {
                string chemin = ImageApercu(url);
                var b = chemin != null ? NouvelleImage(chemin, 1400) : null;
                if (b == null) continue;
                imagesGalerie.Add(b);
                var m = new Border
                {
                    Width = 92, Height = 56, CornerRadius = new CornerRadius(8), Margin = new Thickness(0, 0, 8, 0), BorderThickness = new Thickness(2),
                    Cursor = Cursors.Hand, Background = NouvelleImage(chemin, 200), Tag = imagesGalerie.Count - 1
                };
                m.MouseLeftButtonDown += (s, e) => { ImageGalerie((int)((Border)s).Tag); e.Handled = true; };
                if (C.GalMiniatures.Children.Count < 7) C.GalMiniatures.Children.Add(m);
            }
            C.ZoneGalerie.Visibility = imagesGalerie.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
            var multi = imagesGalerie.Count > 1 ? Visibility.Visible : Visibility.Collapsed;
            C.GalPrec.Visibility = multi; C.GalSuiv.Visibility = multi; C.GalMiniatures.Visibility = multi;
            if (imagesGalerie.Count > 0) ImageGalerie(0);
        }

        // Badge Léger / Moyen / Lourd (7734 Studio) + avertissement si la carte graphique est ancienne
        static void MontrerPerformance(JObj pack)
        {
            string perf = pack.S("performance").ToLowerInvariant();
            C.AvertPerf.Visibility = Visibility.Collapsed;
            string libelle, couleur;
            switch (perf)
            {
                case "leger": libelle = "LÉGER EN FPS"; couleur = "#30D158"; break;
                case "moyen": libelle = "MOYEN EN FPS"; couleur = "#FF9F0A"; break;
                case "lourd": libelle = "LOURD EN FPS"; couleur = "#FF453A"; break;
                default: C.BadgePerf.Visibility = Visibility.Collapsed; return;
            }
            C.TxtPerf.Text = libelle;
            C.BadgePerf.Background = Pinceau(couleur);
            C.BadgePerf.Visibility = Visibility.Visible;
            string gpu = CarteGpu();
            if (gpu != "" && (perf == "lourd" || perf == "moyen") && CarteAncienne(gpu))
            {
                string nom = Regex.Replace(gpu, @"^(NVIDIA|AMD|Intel\(R\))\s+", "");
                C.TxtAvertPerf.Text = perf == "lourd"
                    ? $"Ce pack est lourd : votre {nom} risque d'avoir du mal (FPS en baisse). Le pack Opti est plus adapté."
                    : $"Ce pack demande un peu de puissance : sur votre {nom}, baissez les ombres et les réflexions dans Paramètres graphiques si besoin.";
                C.AvertPerf.Visibility = Visibility.Visible;
            }
        }
    }
}
