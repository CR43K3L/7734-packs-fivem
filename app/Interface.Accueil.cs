using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.Linq;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Shapes;
using static Sept734.Appli;

namespace Sept734
{
    public static partial class Interface
    {
        // ---------------------------------------------------------------- Affiches et cartes de packs
        // Grande image d'un pack : première capture en jeu, sinon sa couverture
        public static string ImageScene(JObj pack)
        {
            foreach (var u in pack.A("galerie").Select(Json.Texte).Where(x => x != "")) { var ch = ImageApercu(u); if (ch != null) return ch; }
            if (pack.S("image") != "") { var ch = ImageApercu(pack.S("image")); if (ch != null) return ch; }
            return FichierLogo;
        }

        static string LibellePerf(string perf, bool court)
        {
            switch (perf)
            {
                case "leger": return court ? "FPS léger" : "Léger en FPS";
                case "moyen": return court ? "FPS moyen" : "Moyen en FPS";
                case "lourd": return court ? "FPS lourd" : "Lourd en FPS";
                default: return null;
            }
        }

        // Carte large d'un pack (catalogue, packs customs, packs locaux). Sans index : simple vitrine
        public static Border NouvelleCartePack(JObj pack, string kicker, int? index = null, string couleurKicker = "#8EB4FF")
        {
            var carte = new Border
            {
                Width = 392, Height = 220, CornerRadius = new CornerRadius(16), Margin = new Thickness(0, 0, 12, 12),
                BorderThickness = new Thickness(1), BorderBrush = Pinceau("#1FFFFFFF")
            };
            var img = NouvelleImage(ImageScene(pack), 800);
            carte.Background = (Brush)img ?? Pinceau("#161B2A");
            var g = new Grid();
            var deg = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(0, 1) };
            deg.GradientStops.Add(new GradientStop(Color.FromArgb(0, 5, 7, 13), 0.3));
            deg.GradientStops.Add(new GradientStop(Color.FromArgb(235, 5, 7, 13), 1));
            g.Children.Add(new Rectangle { Fill = deg, RadiusX = 15, RadiusY = 15 });
            var sp = new StackPanel { VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(18, 0, 18, 16) };
            sp.Children.Add(NouveauTexte(kicker, 11, "Bold", couleurKicker));
            var nom = NouveauTexte(DecouperNomPack(pack.S("nom")).Nom, 24, "Bold", "#FFFFFF");
            nom.FontFamily = new FontFamily("Bahnschrift");
            sp.Children.Add(nom);
            string installs = !pack.B("local") && Telechargements.TryGetValue(pack.S("id"), out int nb) && nb > 0 ? (nb == 1 ? "1 installation" : $"{nb} installations") : null;
            var meta = new[] { pack.S("version") != "" ? "Version " + pack.S("version") : null, pack.S("taille"), LibellePerf(pack.S("performance"), true), installs }.Where(x => !string.IsNullOrEmpty(x));
            string m = string.Join("  ·  ", meta);
            if (m != "") sp.Children.Add(NouveauTexte(m, 12, "Normal", "#C7C7CC"));
            g.Children.Add(sp);
            carte.Child = g;
            if (index.HasValue)
            {
                carte.Cursor = Cursors.Hand; carte.Tag = index.Value;
                carte.MouseLeftButtonUp += (s, e) => { C.ListePacks.SelectedIndex = -1; C.ListePacks.SelectedIndex = (int)((Border)s).Tag; };
            }
            return carte;
        }

        // « 7734 Packs » : tous mes packs d'un coup d'œil, l'état de chacun sur sa carte
        public static void MettreAJourGrillePacks()
        {
            if (C.PageCatalogue == null || C.PageCatalogue.Visibility != Visibility.Visible) return;
            C.ListePacksOfficiels.Children.Clear();
            var couches = Couches(CheminFiveM);
            var une = PackALaUne();
            for (int i = 0; i < Packs.Count; i++)
            {
                var p = Packs[i];
                if (PackCustom(p) || p.B("local")) continue;
                string e = EtatPack(p, couches);
                string etat = e == "ajour" ? "Installé  ✓" : e == "maj" ? "Mise à jour disponible" : TelechargementInterrompu(p) > 0 ? "Téléchargement à reprendre" : "";
                if (etat == "")
                {
                    string acces = AccesPack(p);
                    if (acces == "vip") etat = "INCLUS VIP";
                    else if (acces == "achete") etat = "ACHETÉ";
                    else if (acces == "payant")
                    {
                        var promo = PromoPack(p);
                        etat = PaiementEnCours(p) ? "PAIEMENT EN COURS"
                            : !PaypalActif && DemandesAchat.Contains(p.S("id")) ? "PAIEMENT EN VÉRIFICATION"
                            : promo != null ? $"PROMO {PrixPack(p)} AU LIEU DE {promo.Value.Normal}" : PrixPack(p);
                    }
                }
                string kicker = une != null && une.S("nom") == p.S("nom") ? "PACK DU MOIS" : "PACK GRAPHIQUE";
                if (etat != "") kicker += "  ·  " + etat;
                C.ListePacksOfficiels.Children.Add(NouvelleCartePack(p, kicker, i, "#FF7A93"));
            }
            C.TxtAucunPack.Visibility = C.ListePacksOfficiels.Children.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
        }

        // ---------------------------------------------------------------- Accueil : pack mis en avant, prochain pack
        static int? vedette;
        static string metaVedette;
        static DateTime? dateProchain;

        static void MettreAJourCompteur()
        {
            if (!dateProchain.HasValue) return;
            var reste = dateProchain.Value - DateTime.Now;
            if (reste.TotalSeconds <= 0)
            {
                C.Compteur.Visibility = Visibility.Collapsed;
                C.TxtProchainDate.Text = "Disponible très bientôt dans l'appli !";
                return;
            }
            C.Compteur.Visibility = Visibility.Visible;
            C.CptJ.Text = Math.Floor(reste.TotalDays).ToString(Inv);
            C.CptH.Text = reste.Hours.ToString("00");
            C.CptM.Text = reste.Minutes.ToString("00");
            C.CptS.Text = reste.Seconds.ToString("00");
        }

        static DateTime? DateProchainPack(string texte)
        {
            if (string.IsNullOrWhiteSpace(texte)) return null;
            var formats = new[] { "dd/MM/yyyy HH:mm", "dd/MM/yyyy", "yyyy-MM-dd HH:mm", "yyyy-MM-dd", "yyyy-MM-ddTHH:mm", "yyyy-MM-ddTHH:mm:ss" };
            return DateTime.TryParseExact(texte.Trim(), formats, Inv, DateTimeStyles.None, out var d) ? d : (DateTime?)null;
        }

        static async void DefinirVedette(int index)
        {
            if (index < 0 || index >= Packs.Count) return;
            vedette = index;
            var p = Packs[index];
            var une = PackALaUne();
            string libelle = Config.O("a_la_une")?.S("libelle") ?? "";
            C.TxtMoisBadge.Text = p.B("local") ? "TON PACK  ·  SUR CE PC" : p.B("perso") ? "PACK PERSO  ·  RIEN QUE POUR TOI"
                : une != null && une.S("nom") == p.S("nom") ? (libelle != "" ? libelle : "Pack du mois").ToUpper() : "PACK GRAPHIQUE FIVEM";
            C.TxtMoisNom.Text = DecouperNomPack(p.S("nom")).Nom;
            C.TxtMoisDesc.Text = p.S("description");
            metaVedette = string.Join("  ·  ", new[] { p.S("version") != "" ? "Version " + p.S("version") : null, p.S("taille"), LibellePerf(p.S("performance"), false) }.Where(x => !string.IsNullOrEmpty(x)));
            C.TxtMoisMeta.Text = metaVedette;
            var img = NouvelleImage(ImageScene(p), 1600);
            if (img != null) C.MoisFond.Background = img;
            string etat = EtatPack(p, Couches(CheminFiveM));
            C.BtnMoisInstaller.Content = etat == "ajour" ? "Installé  ✓" : etat == "maj" ? "Mettre à jour" : "Installer";
            if (etat == "ajour") C.BtnMoisInstaller.Background = Pinceau("#3A3A3C");
            else C.BtnMoisInstaller.SetResourceReference(Control.BackgroundProperty, "Accent");
            DefinirAccent(CouleurPack(p));
            Apparition(C.GrilleMois);
            // Note des membres, lue en arrière-plan
            if (Config.S("serveur") != "" && p.S("id") != "" && !p.B("perso") && !p.B("local"))
            {
                string url = UrlServeur("/avis?pack=" + Uri.EscapeDataString(p.S("id")));
                string t = null;
                try { t = await Task.Run(() => TexteWeb(url, 8000)); } catch { }
                if (t == null || vedette != index) return;
                try
                {
                    var d = Json.ParseObj(t);
                    if (d.N("nombre") > 0)
                        C.TxtMoisMeta.Text = $"{Etoiles(d.N("moyenne"))}  {d.N("moyenne").ToString("0.0", Fr)}  ·  {d.N("nombre")} avis  ·  {metaVedette}";
                }
                catch { }
            }
        }

        public static void MettreAJourAccueil()
        {
            var cfg = Config;
            var p = PackALaUne();
            string libelle = cfg.O("a_la_une")?.S("libelle") ?? "";
            if (p != null) C.TxtAccueilTitre.Text = libelle != "" ? libelle : "Pack du mois";
            if (!vedette.HasValue || vedette.Value >= Packs.Count) vedette = p != null ? Math.Max(0, Packs.IndexOf(p)) : 0;
            if (Packs.Count > 0) DefinirVedette(vedette.Value);

            // Prochain pack
            var pr = cfg.O("prochain_pack");
            dateProchain = pr != null ? DateProchainPack(pr.S("date")) : null;
            if (pr != null && (pr.S("titre") != "" || dateProchain.HasValue))
            {
                C.CarteProchain.Visibility = Visibility.Visible;
                C.TxtProchainTitre.Text = pr.S("titre") != "" ? pr.S("titre") : "Pack mystère";
                C.TxtProchainIndice.Text = pr.S("indice");
                string teaser = pr.S("teaser") != "" ? ImageApercu(pr.S("teaser")) : null;
                C.ProchainFond.Background = teaser != null ? NouvelleImage(teaser, 200) : null;
                C.TxtProchainDate.Text = dateProchain.HasValue ? "Sortie le " + dateProchain.Value.ToString("dddd d MMMM à HH:mm", Fr) : "";
                if (dateProchain.HasValue) MettreAJourCompteur(); else C.Compteur.Visibility = Visibility.Collapsed;
                C.GrilleInfos.Margin = new Thickness(64, 30, 64, 56);
            }
            else
            {
                C.CarteProchain.Visibility = Visibility.Collapsed;
                C.GrilleInfos.Margin = new Thickness(64, -40, 64, 56);
            }
            MettreAJourActusSondage();
            Apparition(C.CarteMois, 0);
            Apparition(C.CarteProchain, 90);
            Apparition(C.GrilleInfos, 160);
        }

        // ---------------------------------------------------------------- Comparateur avant / après
        sealed class Comparaison { public string Titre, Avant, Apres; }
        static List<Comparaison> comparaisons = new List<Comparaison>();
        static double ratioComp = 0.5;

        static void DefinirComparateur(double ratio)
        {
            var g = C.Comparateur;
            double w = g.ActualWidth, h = g.ActualHeight;
            ratioComp = Math.Max(0, Math.Min(1, ratio));
            if (w <= 0) return;
            double x = w * ratioComp;
            // L'image « après » n'est visible qu'à droite du trait
            C.CompApres.Clip = new RectangleGeometry(new Rect(x, 0, Math.Max(0, w - x), h));
            C.CompTrait.Margin = new Thickness(x - 1, 0, 0, 0);
            C.CompPoignee.Margin = new Thickness(x - 19, 0, 0, 0);
        }

        static List<Comparaison> ComparaisonsDe(JObj pack)
        {
            var l = pack.Objets("comparaisons").Where(c => c.S("avant") != "" && c.S("apres") != "")
                        .Select(c => new Comparaison { Titre = c.S("titre"), Avant = c.S("avant"), Apres = c.S("apres") }).ToList();
            if (l.Count == 0 && pack.S("avant") != "" && pack.S("apres") != "") l.Add(new Comparaison { Titre = "", Avant = pack.S("avant"), Apres = pack.S("apres") });
            for (int i = 0; i < l.Count; i++) if (l[i].Titre == "") l[i].Titre = $"Scène {i + 1}";
            return l;
        }

        static void ComparaisonActive(int index)
        {
            var sc = comparaisons[index];
            string a = ImageApercu(sc.Avant), p = ImageApercu(sc.Apres);
            var bA = a != null ? NouvelleImage(a, 1400) : null;
            var bP = p != null ? NouvelleImage(p, 1400) : null;
            if (bA == null || bP == null) return;
            C.CompAvant.Background = bA;
            C.CompApres.Background = bP;
            DefinirComparateur(0.5);
            C.Comparateur.BeginAnimation(UIElement.OpacityProperty, new DoubleAnimation(0.3, 1, TimeSpan.FromMilliseconds(260)));
        }

        static void MontrerComparateur(JObj pack)
        {
            comparaisons = ComparaisonsDe(pack);
            C.CompOnglets.Children.Clear();
            if (comparaisons.Count == 0) { C.ZoneComparateur.Visibility = Visibility.Collapsed; return; }
            if (comparaisons.Count > 1)
            {
                var style = RessourceXaml<Style>("Segment");
                for (int i = 0; i < comparaisons.Count; i++)
                {
                    var rb = new RadioButton { Style = style, GroupName = "comparaison", Content = comparaisons[i].Titre, Tag = i, FontSize = 12.5, IsChecked = i == 0 };
                    rb.Checked += (s, e) => ComparaisonActive((int)((RadioButton)s).Tag);
                    C.CompOnglets.Children.Add(rb);
                }
                C.CompPiste.Visibility = Visibility.Visible;
            }
            else C.CompPiste.Visibility = Visibility.Collapsed;
            C.ZoneComparateur.Visibility = Visibility.Visible;
            ComparaisonActive(0);
        }

        // ---------------------------------------------------------------- Actualités et sondage
        static List<string> ActusVues()
        {
            var p = Parametres();
            return p != null && p.S("actus_vues") != "" ? p.S("actus_vues").Split(',').ToList() : new List<string>();
        }

        static string MonVote(JObj sondage)
        {
            var p = Parametres();
            if (p != null && sondage != null && sondage.S("id") != "" && p.Has("vote_" + sondage.S("id"))) return p.S("vote_" + sondage.S("id"));
            return null;
        }

        static bool SondageActif()
        {
            var s = Config.O("sondage");
            return s != null && s.S("id") != "" && s.S("question") != "" && s.A("options").Count > 0 && s.S("formulaire") != "" && s.S("entree") != "";
        }

        // Point dans le menu (Accueil) : actualité pas encore lue ou sondage pas encore voté
        public static void MettreAJourBadgeCommu()
        {
            var vues = ActusVues();
            bool nouveau = Config.Objets("actus").Any(a => a.S("id") != "" && !vues.Contains(a.S("id")));
            if (!nouveau && SondageActif() && MonVote(Config.O("sondage")) == null) nouveau = true;
            var o = Outils.FirstOrDefault(x => x.Page == "PageAccueil");
            if (o != null) { o.Badge = nouveau ? Visibility.Visible : Visibility.Collapsed; C.ListeOutils.Items.Refresh(); }
        }

        static Border NouvelleCarteActu(JObj actu, bool nouvelle)
        {
            var carte = new Border { Style = RessourceXaml<Style>("Verre"), CornerRadius = new CornerRadius(14), Padding = new Thickness(18, 14, 18, 14), Margin = new Thickness(0, 0, 0, 10) };
            var sp = new StackPanel();
            var haut = new StackPanel { Orientation = Orientation.Horizontal };
            if (actu.S("date") != "") haut.Children.Add(NouveauTexte(actu.S("date"), 11, "SemiBold", "#98989F"));
            if (nouvelle)
            {
                var pill = new Border { CornerRadius = new CornerRadius(8), Padding = new Thickness(7, 1, 7, 1), Margin = new Thickness(8, 0, 0, 0), Background = BrosseAccent };
                pill.Child = NouveauTexte("NOUVEAU", 10, "Bold", "#FFFFFF");
                haut.Children.Add(pill);
            }
            sp.Children.Add(haut);
            var titre = NouveauTexte(actu.S("titre"), 16, "Bold");
            titre.TextWrapping = TextWrapping.Wrap; titre.Margin = new Thickness(0, 6, 0, 0);
            sp.Children.Add(titre);
            if (actu.S("texte") != "")
            {
                var t = NouveauTexte(actu.S("texte"), 13, "Normal", "#98989F");
                t.TextWrapping = TextWrapping.Wrap; t.TextTrimming = TextTrimming.None; t.LineHeight = 19; t.Margin = new Thickness(0, 4, 0, 0);
                sp.Children.Add(t);
            }
            if (actu.S("lien") != "")
            {
                var b = new Button { Style = RessourceXaml<Style>("Lien"), Content = "En savoir plus", Tag = actu.S("lien"), HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(-6, 6, 0, 0) };
                b.Click += (s, e) => OuvrirLien((string)((Button)s).Tag);
                sp.Children.Add(b);
            }
            carte.Child = sp;
            return carte;
        }

        public static void OuvrirLien(string url)
        {
            if (string.IsNullOrEmpty(url) || !(url.StartsWith("https://") || url.StartsWith("http://"))) return;
            try { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); } catch { }
        }

        // Résultats lus en arrière-plan (gardés 1 min) : l'accueil s'affiche sans attendre la feuille Google
        sealed class MemoSondage { public string Id; public ResultatsSondage R; public DateTime Date; }
        static MemoSondage resultatsSondage;
        static bool lectureSondage;

        public static void OublierResultatsSondage() => resultatsSondage = null;

        static void MontrerResultatsSondage(JObj sondage, string monVote)
        {
            C.ListeChoix.Children.Clear();
            C.BtnVoter.Visibility = Visibility.Collapsed;
            var memo = resultatsSondage;
            ResultatsSondage r = memo != null && memo.Id == sondage.S("id") ? memo.R : null;
            if (memo == null || memo.Id != sondage.S("id") || (DateTime.Now - memo.Date).TotalSeconds >= 60) LireSondage(sondage);
            if (r == null && lectureSondage)
            {
                C.TxtSondageSous.Text = "Merci pour ton vote ! Chargement des résultats…";
                C.TxtSondageInfo.Text = "";
                return;
            }
            if (r != null && r.Total > 0)
            {
                C.TxtSondageSous.Text = $"Merci pour ton vote ! Résultats en direct  ·  {r.Total} vote{(r.Total > 1 ? "s" : "")}";
                foreach (var kv in r.Compte)
                {
                    int n = kv.Value;
                    int pct = (int)Math.Round(100.0 * n / r.Total);
                    var ligne = new StackPanel { Margin = new Thickness(0, 0, 0, 12) };
                    var g = new Grid();
                    g.Children.Add(NouveauTexte(kv.Key + (kv.Key == monVote ? "   ·  ton vote" : ""), 14, "SemiBold"));
                    var val = NouveauTexte($"{pct} %", 14, "SemiBold", "#98989F"); val.HorizontalAlignment = HorizontalAlignment.Right;
                    g.Children.Add(val);
                    ligne.Children.Add(g);
                    // Barre arrondie (largeur proportionnelle au nombre de votes)
                    var barre = new Grid { Height = 8, Margin = new Thickness(0, 6, 0, 0) };
                    barre.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(Math.Max(0.001, n), GridUnitType.Star) });
                    barre.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(Math.Max(0.001, r.Total - n), GridUnitType.Star) });
                    var fond = new Border { CornerRadius = new CornerRadius(4), Background = Pinceau("#3A3A3C") };
                    Grid.SetColumnSpan(fond, 2);
                    barre.Children.Add(fond);
                    if (n > 0) barre.Children.Add(new Border { CornerRadius = new CornerRadius(4), Background = kv.Key == monVote ? BrosseAccent : Pinceau("#8E8E93") });
                    ligne.Children.Add(barre);
                    C.ListeChoix.Children.Add(ligne);
                }
                C.TxtSondageInfo.Text = "";
            }
            else
            {
                C.TxtSondageSous.Text = $"Merci, ton vote pour « {monVote} » est bien enregistré !";
                C.TxtSondageInfo.Text = "Les résultats seront annoncés sur le Discord.";
            }
        }

        static async void LireSondage(JObj sondage)
        {
            string url = UrlResultatsSondage(sondage);
            if (lectureSondage || url == null) return;
            lectureSondage = true;
            ResultatsSondage r = null;
            try
            {
                var tache = Task.Run(() => ConvertirResultatsSondage(TexteWeb(url, 10000), sondage));
                if (await Task.WhenAny(tache, Task.Delay(10000)) == tache && !tache.IsFaulted) r = tache.Result;
            }
            catch { }
            lectureSondage = false;
            resultatsSondage = new MemoSondage { Id = sondage.S("id"), R = r, Date = DateTime.Now };
            // Toujours le même sondage et déjà voté : on affiche les résultats
            var s = Config.O("sondage");
            if (s != null && s.S("id") == sondage.S("id")) { var v = MonVote(s); if (v != null) MontrerResultatsSondage(s, v); }
        }

        static async void Voter()
        {
            var s = Config.O("sondage");
            var choix = C.ListeChoix.Children.OfType<RadioButton>().FirstOrDefault(r => r.IsChecked == true);
            if (s == null || choix == null) return;
            string vote = (string)choix.Tag;
            C.BtnVoter.IsEnabled = false; C.BtnVoter.Content = "Envoi…";
            try { await Task.Run(() => EnvoyerVoteSondage(s, vote)); }
            catch (Exception ex) { C.BtnVoter.IsEnabled = true; C.BtnVoter.Content = "Voter"; Alerte("Vote non envoyé", ex.Message); return; }
            SetParametre("vote_" + s.S("id"), vote);
            OublierResultatsSondage();
            MontrerResultatsSondage(s, vote);
            MettreAJourBadgeCommu();
        }

        // Accueil : sondage et actualités (les plus récentes en premier, dans l'ordre de packs.json)
        static void MettreAJourActusSondage()
        {
            if (SondageActif())
            {
                var s = Config.O("sondage");
                C.ZoneSondage.Visibility = Visibility.Visible;
                C.TxtSondageQuestion.Text = s.S("question");
                string monVote = MonVote(s);
                if (monVote != null) MontrerResultatsSondage(s, monVote);
                else
                {
                    C.TxtSondageSous.Text = "Le vote est anonyme, une seule fois par personne.";
                    C.TxtSondageInfo.Text = "";
                    C.ListeChoix.Children.Clear();
                    var style = RessourceXaml<Style>("Choix");
                    foreach (var o in s.A("options").Select(Json.Texte))
                    {
                        var rb = new RadioButton { Style = style, GroupName = "sondage", Content = o, Tag = o };
                        rb.Checked += (x, e) => C.BtnVoter.IsEnabled = true;
                        C.ListeChoix.Children.Add(rb);
                    }
                    C.BtnVoter.Visibility = Visibility.Visible; C.BtnVoter.IsEnabled = false; C.BtnVoter.Content = "Voter";
                }
                Grid.SetColumnSpan(C.ZoneActus, 1);
            }
            else
            {
                C.ZoneSondage.Visibility = Visibility.Collapsed;
                Grid.SetColumnSpan(C.ZoneActus, 3);
            }
            C.ListeActus.Children.Clear();
            var actus = Config.Objets("actus").Where(a => a.S("titre") != "").ToList();
            var vues = ActusVues();
            foreach (var a in actus) C.ListeActus.Children.Add(NouvelleCarteActu(a, !vues.Contains(a.S("id"))));
            C.TxtAucuneActu.Visibility = actus.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
            if (actus.Count > 0) try { SetParametre("actus_vues", string.Join(",", actus.Select(a => a.S("id")).Concat(vues).Distinct())); } catch { }
            MettreAJourBadgeCommu();
        }

        // ---------------------------------------------------------------- Packs customs (vitrine) et commande
        static List<JObj> vitrine;
        static bool chargementVitrine;

        public static void MettreAJourCommu()
        {
            MettreAJourPacksCustoms();
            MettreAJourZoneCommande();
            ChargerVitrine();
        }

        // Vitrine des packs customs de tout le monde (route publique /vitrine : image et nom, jamais le lien)
        static async void ChargerVitrine()
        {
            if (Config.S("serveur") == "" || chargementVitrine) return;
            chargementVitrine = true;
            var liste = new List<JObj>();
            try
            {
                string t = await Task.Run(() => TexteWeb(UrlServeur("/vitrine"), 8000));
                liste = Json.ParseObj(t).Objets("packs").Where(p => p.S("nom") != "").ToList();
            }
            catch { }
            chargementVitrine = false;
            vitrine = liste;
            if (C.PageCommu.Visibility == Visibility.Visible) MettreAJourPacksCustoms();
        }

        // « Packs customs » : d'abord ceux que le joueur peut installer, puis la vitrine des packs faits pour d'autres joueurs
        static void MettreAJourPacksCustoms()
        {
            C.ListePacksPerso.Children.Clear();
            var couches = Couches(CheminFiveM);
            var vus = new HashSet<string>();
            for (int i = 0; i < Packs.Count; i++)
            {
                var p = Packs[i];
                if (!PackCustom(p)) continue;
                vus.Add(p.S("nom"));
                string e = EtatPack(p, couches);
                string etat = e == "ajour" ? "Installé  ✓" : e == "maj" ? "Mise à jour disponible" : p.B("perso") ? "Rien que pour toi" : "Disponible";
                C.ListePacksPerso.Children.Add(NouvelleCartePack(p, $"{(p.B("perso") ? "PACK PERSO" : "PACK CUSTOM")}  ·  {etat}", i));
            }
            foreach (var v in vitrine ?? new List<JObj>())
            {
                if (v.S("nom") == "" || vus.Contains(v.S("nom"))) continue;
                vus.Add(v.S("nom"));
                C.ListePacksPerso.Children.Add(NouvelleCartePack(v, "PACK CUSTOM  ·  FAIT POUR UN JOUEUR"));
            }
            bool vide = C.ListePacksPerso.Children.Count == 0;
            C.TxtPacksCustom.Visibility = vide ? Visibility.Visible : Visibility.Collapsed;
            C.TxtPacksCustom.Text = vitrine == null && Config.S("serveur") != "" ? "Chargement des packs customs…" : "Aucun pack custom pour le moment.";
        }

        static Segments segStyle, segFps;

        static void PreparerCommande()
        {
            segStyle = NouveauxSegments("cmdstyle", new[] { "Réaliste", "Cinématique", "Coloré", "Sombre", "Simple", "Opti" }.Select(x => (x, x)), 0);
            segFps = NouveauxSegments("cmdfps", new[] { "Max FPS", "Équilibré", "Qualité max" }.Select(x => (x, x)), 1);
            C.SegCmdStyle.Content = segStyle.Piste;
            C.SegCmdFps.Content = segFps.Piste;
        }

        static void MettreAJourZoneCommande()
        {
            if (Config.S("serveur") == "") { C.ZoneCommande.Visibility = Visibility.Collapsed; return; }
            C.ZoneCommande.Visibility = Visibility.Visible;
            var s = Session();
            C.TxtCmdInfo.Text = s != null ? $"Je te réponds sur Discord ({s.Nom})." : "Connecte-toi avec Discord pour envoyer une demande.";
            C.BtnCommander.IsEnabled = s != null;
        }

        static async void EnvoyerCommande()
        {
            string ambiance = C.TxtCmdAmbiance.Text.Trim(), message = C.TxtCmdMessage.Text.Trim();
            if (ambiance == "" || message == "") { Alerte("Il manque des infos", "Donne un nom à ton pack, et décris ton idée en quelques mots."); return; }
            var corps = new JObj { ["ambiance"] = ambiance, ["style"] = segStyle.Choisi, ["fps"] = segFps.Choisi, ["message"] = message };
            C.BtnCommander.IsEnabled = false;
            C.BtnCommander.Content = "Envoi…";
            try
            {
                ReponseServeur r;
                try { r = await Task.Run(() => RequeteServeur("POST", "/commande", corps)); }
                catch { Alerte("Demande non envoyée", "Le serveur ne répond pas. Réessaie dans un moment."); return; }
                switch (r.Statut)
                {
                    case 200:
                        C.TxtCmdAmbiance.Text = ""; C.TxtCmdMessage.Text = "";
                        Alerte("Demande envoyée", $"Merci ! Je te contacte sur Discord ({Session()?.Nom}) pour en parler. Vérifie que tu acceptes les messages privés des membres du serveur 7734. Avec la mise à jour en cours, compte un délai plus long que d'habitude.");
                        break;
                    case 401: DeconnecterDiscord(); MettreAJourListePacks(); Alerte("Reconnexion nécessaire", "Ta session a expiré : reconnecte-toi avec Discord."); break;
                    case 429: Alerte("Demande déjà envoyée", "Tu as envoyé une demande il y a moins de 30 minutes. Je te réponds dès que possible sur Discord."); break;
                    case 503: Alerte("Commandes fermées", "Les commandes de packs perso sont fermées pour le moment."); break;
                    default: Alerte("Demande non envoyée", "Le serveur a refusé la demande. Réessaie dans un moment."); break;
                }
            }
            finally
            {
                C.BtnCommander.Content = "Envoyer ma demande";
                MettreAJourZoneCommande();
            }
        }
    }
}
