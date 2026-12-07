using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using static Sept734.Appli;

namespace Sept734
{
    public static partial class Interface
    {
        // ---- État de l'interface
        public static int IndexPack = -1;
        public static JObj PackEnCours;
        public static Brush BrosseAccent;
        public static double EchelleImages = 1;
        static readonly Dictionary<string, BitmapImage> cacheImages = new Dictionary<string, BitmapImage>();
        public static readonly string DossierImagesApp = Path.Combine(LocalAppData, @"7734\images-app");
        public static string FichierLogo;

        // ---------------------------------------------------------------- Petits outils WPF
        public static SolidColorBrush Pinceau(string hex)
        {
            var b = new SolidColorBrush((Color)ColorConverter.ConvertFromString(hex));
            b.Freeze();
            return b;
        }

        public static T RessourceXaml<T>(string cle) where T : class => Fenetre.FindResource(cle) as T;

        public static ImageBrush NouvelleImage(string chemin, int largeur = 0)
        {
            if (string.IsNullOrEmpty(chemin) || !File.Exists(chemin)) return null;
            // Image déjà décodée : réutilisée (changer de pack ne relit plus chaque image sur le disque)
            string cle = $"{chemin}|{largeur}|{File.GetLastWriteTimeUtc(chemin).Ticks}";
            if (!cacheImages.TryGetValue(cle, out var bi))
            {
                try
                {
                    bi = new BitmapImage();
                    bi.BeginInit();
                    bi.CacheOption = BitmapCacheOption.OnLoad;
                    // Décodage proportionnel à l'agrandissement de l'interface (1440p, 4K) pour garder des images nettes
                    if (largeur > 0) bi.DecodePixelWidth = (int)(largeur * EchelleImages);
                    bi.UriSource = new Uri(chemin);
                    bi.EndInit();
                    bi.Freeze();
                    cacheImages[cle] = bi;
                }
                catch { return null; }
            }
            return new ImageBrush(bi) { Stretch = Stretch.UniformToFill };
        }

        // Chemin local de l'image d'un pack : image fournie avec l'appli (« images/x.png »), ou téléchargée et mise en cache
        public static string ImageApercu(string lien)
        {
            if (string.IsNullOrEmpty(lien)) return null;
            if (!lien.Contains("://"))
            {
                string nom = lien.Replace('/', '\\');
                foreach (var res in new[] { nom + ".jpg", nom })
                {
                    if (!RessourceExiste(res)) continue;
                    string cible = Path.Combine(DossierImagesApp, res.Replace('\\', '_'));
                    try
                    {
                        using (var s = Ressource(res))
                        {
                            if (!File.Exists(cible) || new FileInfo(cible).Length != s.Length)
                            {
                                Directory.CreateDirectory(DossierImagesApp);
                                using (var f = File.Create(cible)) s.CopyTo(f);
                            }
                        }
                        return cible;
                    }
                    catch { return null; }
                }
                return null;
            }
            try
            {
                string id = DriveId(lien), url = lien;
                if (id != null && lien.Contains("google.com")) url = $"https://drive.usercontent.google.com/download?id={id}&export=download";
                string cle = id ?? CleStable(lien);
                string cache = Path.Combine(Temp, $"PackGFX_apercu_{cle}.img");
                if (!File.Exists(cache))
                    using (var wc = new WebClient()) { wc.Headers["User-Agent"] = "Mozilla/5.0"; wc.DownloadFile(url, cache); }
                return cache;
            }
            catch { return null; }
        }

        // Clé de cache qui ne change pas d'un lancement à l'autre (string.GetHashCode le garantit en .NET Framework)
        public static string CleStable(string s) => Math.Abs((long)s.GetHashCode()).ToString();

        public static TextBlock NouveauTexte(string texte, double taille = 13, string poids = "Normal", string couleur = "#F5F5F7")
        {
            return new TextBlock
            {
                Text = texte, FontSize = taille,
                FontWeight = (FontWeight)new FontWeightConverter().ConvertFromString(poids),
                Foreground = Pinceau(couleur), TextTrimming = TextTrimming.CharacterEllipsis
            };
        }

        public static Border NouveauSeparateur() => new Border { Height = 1, Margin = new Thickness(16, 0, 0, 0), Background = Pinceau("#3A3A3C") };

        // Ligne de carte : titre + sous-titre à gauche, élément à droite
        public static Grid NouvelleLigne(string titre, string sous, FrameworkElement droite)
        {
            var g = new Grid { Margin = new Thickness(16, 10, 12, 10) };
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var sp = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            sp.Children.Add(NouveauTexte(titre, 13, "SemiBold"));
            if (!string.IsNullOrEmpty(sous)) { var t2 = NouveauTexte(sous, 12, "Normal", "#98989F"); t2.Margin = new Thickness(0, 2, 0, 0); sp.Children.Add(t2); }
            g.Children.Add(sp);
            if (droite != null) { Grid.SetColumn(droite, 1); droite.VerticalAlignment = VerticalAlignment.Center; g.Children.Add(droite); }
            return g;
        }

        public static CheckBox NouvelInterrupteur(bool coche) => new CheckBox { Style = RessourceXaml<Style>("Interrupteur"), IsChecked = coche };

        // ---------------------------------------------------------------- Alerte (fenêtre interne, attend la réponse)
        static DispatcherFrame cadreAlerte;
        static bool reponseAlerte;

        public static bool Alerte(string titre, string message, bool question = false, string oui = "OK", string non = "Annuler")
        {
            C.AlerteTitre.Text = titre;
            C.AlerteMessage.Text = message;
            C.AlerteOui.Content = oui;
            C.AlerteNon.Content = non;
            if (question)
            {
                C.AlerteNon.Visibility = Visibility.Visible;
                Grid.SetColumn(C.AlerteOui, 2); Grid.SetColumnSpan(C.AlerteOui, 1);
            }
            else
            {
                C.AlerteNon.Visibility = Visibility.Collapsed;
                Grid.SetColumn(C.AlerteOui, 0); Grid.SetColumnSpan(C.AlerteOui, 3);
            }
            C.Voile.Visibility = Visibility.Visible;
            if (!Fenetre.IsVisible) { C.Voile.Visibility = Visibility.Collapsed; return true; }
            reponseAlerte = false;
            cadreAlerte = new DispatcherFrame();
            Dispatcher.PushFrame(cadreAlerte);
            C.Voile.Visibility = Visibility.Collapsed;
            return reponseAlerte;
        }

        static void RepondreAlerte(bool oui)
        {
            reponseAlerte = oui;
            if (cadreAlerte != null) cadreAlerte.Continue = false;
        }

        // ---------------------------------------------------------------- Navigation
        static readonly string[] NomsPages = { "PageAccueil", "PageCatalogue", "PagePacksLocaux", "PagePack", "PageImport", "PageParametres", "PageCommu" };

        static ScrollViewer PageNommee(string nom) => C.Trouver<ScrollViewer>(nom);

        public static void MontrerPage(string nom)
        {
            foreach (var p in NomsPages)
            {
                var el = C.Trouver<FrameworkElement>(p);
                if (el != null) el.Visibility = p == nom ? Visibility.Visible : Visibility.Collapsed;
            }
            var page = PageNommee(nom);
            page?.ScrollToTop();
            if (page != null) Apparition(page);
            // Couleur du pack sur sa page et sur « À la une », couleur 7734 ailleurs
            if (nom != "PagePack" && nom != "PageAccueil") DefinirAccent(null);
            switch (nom)
            {
                case "PageAccueil": MettreAJourAccueil(); break;
                case "PageCatalogue": MettreAJourGrillePacks(); break;
                case "PagePacksLocaux": MettreAJourPacksLocaux(); break;
                case "PageParametres": MettreAJourParametres(); break;
                case "PageCommu": MettreAJourCommu(); break;
            }
            MettreAJourStatutDiscord();
        }

        public static void ChoisirOutil(string page)
        {
            int i = Outils.FindIndex(o => o.Page == page);
            if (i < 0 || C.ListeOutils.SelectedIndex == i) { C.ListePacks.SelectedIndex = -1; MontrerPage(page); return; }
            C.ListeOutils.SelectedIndex = i;
        }

        // ---------------------------------------------------------------- Barre latérale et page pack
        public static void MettreAJourInstalle()
        {
            var couches = Couches(CheminFiveM);
            if (string.IsNullOrEmpty(CheminFiveM))
            {
                C.TxtInstalle.Text = "FiveM introuvable";
                C.TxtInstalleDate.Text = "Indiquez le dossier dans Paramètres";
            }
            else if (couches.Count == 0)
            {
                C.TxtInstalle.Text = "Graphismes d'origine";
                C.TxtInstalleDate.Text = "Aucun pack installé";
            }
            else if (couches.Last().Etat.S("type") == "vanilla")
            {
                C.TxtInstalle.Text = "Jeu vanilla";
                C.TxtInstalleDate.Text = $"Sans pack graphique  ·  depuis le {couches.Last().Etat.S("date")}";
            }
            else
            {
                var packs = couches.Where(c => c.Etat.S("type") == "pack" || c.Etat.S("type") == "recette").ToList();
                int majs = couches.Count(c => c.Etat.S("type") == "maj");
                bool propre = couches.Any(c => c.Etat.S("type") == "nettoyage");
                string b;
                if (packs.Count > 0) { var e = packs.Last().Etat; b = e.S("version") != "" ? $"{e.S("nom")} {e.S("version")}" : e.S("nom"); }
                else b = propre ? "Base propre" : "Graphismes d'origine";
                C.TxtInstalle.Text = b;
                string date = couches.Last().Etat.S("date");
                C.TxtInstalleDate.Text = majs > 0 ? $"+ {majs} mise{(majs > 1 ? "s" : "")} à jour  ·  {date}"
                    : packs.Count == 0 ? "Aucun pack installé" : $"Depuis le {date}";
            }
            C.TxtChemin.Text = string.IsNullOrEmpty(CheminFiveM) ? "Introuvable : cliquez sur Modifier…" : CheminFiveM;
            string gta = TrouverCheminGta(CheminFiveM);
            C.TxtCheminGta.Text = gta ?? "Introuvable : cliquez sur Modifier…";

            if (IndexPack < 0 || IndexPack >= Packs.Count) return;
            var p = Packs[IndexPack];
            bool enCours = Occupe && PackEnCours != null && PackEnCours.S("nom") == p.S("nom");
            string etat = EtatPack(p, couches);
            // Téléchargement coupé (réseau, appli fermée) : il reprendra là où il s'est arrêté
            long partiel = etat != "ajour" && !enCours && !p.B("local") ? TelechargementInterrompu(p) : 0;
            var morceaux = new List<string>();
            if (p.S("version") != "") morceaux.Add("Version " + p.S("version"));
            if (p.B("local")) morceaux.Add($"Sur ce PC  ·  {p.S("taille")}");
            else if (partiel > 0) morceaux.Add($"{FormatTaille(partiel)} déjà téléchargés");
            else if (p.S("taille") != "") morceaux.Add(p.S("taille") + " à télécharger");
            if (Telechargements.TryGetValue(p.S("id"), out int nb) && nb > 0 && !p.B("local")) morceaux.Add(nb == 1 ? "1 joueur l'a installé" : $"{nb} joueurs l'ont installé");
            string acces = AccesPack(p);
            if (acces == "vip") morceaux.Add("Inclus VIP");
            else if (acces == "achete") morceaux.Add("Acheté");
            else if (acces == "payant" && TextePromo(p) != "") morceaux.Add("Promo : " + TextePromo(p));
            C.TxtVersion.Text = string.Join("  ·  ", morceaux);
            MontrerHistorique(p);
            if (enCours)
            {
                C.BtnInstaller.Content = "Installation…";
                C.BtnInstaller.Background = BrosseAccent;
                return;
            }
            C.BtnInstaller.Content = partiel > 0 ? "Reprendre le téléchargement" : etat == "ajour" ? "Installé  ✓" : etat == "maj" ? "Mettre à jour" : "Installer";
            // Pack payant pas encore débloqué (et pas déjà installé) : le bouton mène à l'achat
            if (etat != "ajour" && Membre && PackPayantBloque(p))
                C.BtnInstaller.Content = PaiementEnCours(p) ? "Paiement en cours…" : !PaypalActif && DemandesAchat.Contains(p.S("id")) ? "Paiement en vérification" : $"Acheter  ·  {PrixPack(p)}";
            // Gris quand il n'y a rien à faire, couleur du pack sinon
            if (etat == "ajour") C.BtnInstaller.Background = Pinceau("#3A3A3C");
            else C.BtnInstaller.SetResourceReference(Control.BackgroundProperty, "Accent");
        }

        // « Miami [ BUG QuantV ] » : nom « Miami » + étiquette « BUG QuantV » affichée en pastille
        public static (string Nom, string Etiquette) DecouperNomPack(string nom)
        {
            var m = Regex.Match(nom ?? "", @"^(.*?)\s*\[\s*([^\]]+?)\s*\]\s*(.*)$");
            if (!m.Success) return (nom ?? "", "");
            return ((m.Groups[1].Value + " " + m.Groups[3].Value).Trim(), m.Groups[2].Value);
        }

        // Visuel en entier (quel que soit son format) sur un fond flou du même visuel
        static bool DefinirHero(string chemin)
        {
            var net = NouvelleImage(chemin, 900);
            if (net == null) return false;
            net.Stretch = Stretch.Uniform;
            C.HeroFond.Background = NouvelleImage(chemin, 300);
            C.HeroCouverture.Background = net;
            var src = (BitmapSource)net.ImageSource;
            double ratio = src.PixelHeight > 0 ? (double)src.PixelWidth / src.PixelHeight : 1;
            double h = 300;
            double l = Math.Min(h * ratio, Math.Max(180, C.HeroGrille.ActualWidth * 0.4));
            if (l < h * ratio) h = l / ratio;
            C.HeroCouverture.Width = l;
            C.HeroCouverture.Height = h;
            return true;
        }

        public static void MontrerPack(int index)
        {
            if (index < 0 || index >= Packs.Count) return;
            IndexPack = index;
            var p = Packs[index];
            var n = DecouperNomPack(p.S("nom"));
            C.TxtNomPack.Text = n.Nom;
            C.TxtKickerPack.Text = p.B("local") ? "TON PACK  ·  SUR CE PC" : p.B("perso") ? "PACK PERSO  ·  RIEN QUE POUR TOI" : p.B("custom") ? "PACK CUSTOM" : "PACK GRAPHIQUE FIVEM";
            C.TxtEtiquette.Text = n.Etiquette;
            C.BadgeEtiquette.Visibility = n.Etiquette != "" ? Visibility.Visible : Visibility.Collapsed;
            C.TxtDesc.Text = p.B("local") ? DescriptionPackLocal(p) : p.S("description");
            string chemin = p.S("image") != "" ? ImageApercu(p.S("image")) : null;
            if (!DefinirHero(chemin)) DefinirHero(FichierLogo);
            DefinirAccent(CouleurPack(p));
            MontrerPerformance(p);
            MontrerComparateur(p);
            MontrerGalerie(p);
            // En-tête : la capture en jeu en grand (nette), sinon la couverture floutée
            string scene = null;
            foreach (var u in p.A("galerie").Select(Json.Texte).Where(x => x != "")) { scene = ImageApercu(u); if (scene != null) break; }
            var flou = C.HeroFond.Effect as BlurEffect;
            if (scene != null)
            {
                var fond = NouvelleImage(scene, 1600);
                if (fond != null) { C.HeroFond.Background = fond; C.HeroFond.Margin = new Thickness(0); if (flou != null) flou.Radius = 0; }
            }
            else { C.HeroFond.Margin = new Thickness(-90); if (flou != null) flou.Radius = 70; }
            C.BtnAvantApres.Visibility = C.ZoneComparateur.Visibility;
            MettreAJourInstalle();
            MontrerAvis(p);
            MettreAJourStatutDiscord();
        }

        static string DescriptionPackLocal(JObj p)
        {
            var el = p.A("elements").Select(Json.Texte).ToList();
            string contenu = el.Count > 0 ? string.Join(", ", el) : "Pack";
            return $"Ton pack, enregistré sur ce PC le {p.S("date")} ({contenu}). Il s'installe comme mes packs : sans téléchargement, et « Annuler » dans Paramètres remet ce qu'il y avait avant.";
        }

        // ---------------------------------------------------------------- Avis des membres (serveur 7734)
        static string avisPack;
        static int noteChoisie;

        static string Etoiles(double note)
        {
            int plein = (int)Math.Round(note);
            return new string('★', plein) + new string('☆', 5 - plein);
        }

        static async void MontrerAvis(JObj pack)
        {
            avisPack = null;
            if (Config.S("serveur") == "" || pack.S("id") == "" || pack.B("perso") || pack.B("local")) { C.ZoneAvis.Visibility = Visibility.Collapsed; return; }
            string id = pack.S("id");
            avisPack = id;
            C.ZoneAvis.Visibility = Visibility.Visible;
            C.TxtAvisMoyenne.Text = "-"; C.TxtAvisEtoiles.Text = ""; C.TxtAvisNombre.Text = "Chargement des avis…";
            C.ListeAvis.Children.Clear();
            C.TxtAvisTexte.Text = ""; noteChoisie = 0; MettreAJourEtoilesAvis();
            // Lecture en arrière-plan : changer de pack reste instantané
            string texte = null;
            try { texte = await Task.Run(() => TexteWeb(UrlServeur("/avis?pack=" + Uri.EscapeDataString(id)), 8000)); } catch { }
            if (avisPack != id) return;   // l'utilisateur a changé de pack entre-temps
            if (texte == null) { C.TxtAvisNombre.Text = "Avis indisponibles pour le moment."; return; }
            try { MontrerResultatAvis(Json.ParseObj(texte)); } catch { }
        }

        static void MettreAJourEtoilesAvis()
        {
            C.EtoilesAvis.Children.Clear();
            for (int i = 1; i <= 5; i++)
            {
                var b = new Button
                {
                    Style = RessourceXaml<Style>("Lien"), Content = i <= noteChoisie ? "★" : "☆", FontSize = 24,
                    Foreground = Pinceau(i <= noteChoisie ? "#FFD60A" : "#636366"), Tag = i, ToolTip = $"{i} / 5"
                };
                b.Click += (s, e) => { noteChoisie = (int)((Button)s).Tag; MettreAJourEtoilesAvis(); };
                C.EtoilesAvis.Children.Add(b);
            }
        }

        static async void ChargerPhotoDiscord(string url, Border rond, int taille)
        {
            string cache = Path.Combine(Temp, "PackGFX_apercu_" + CleStable(url) + ".img");
            if (!File.Exists(cache))
            {
                try { using (var wc = new WebClient()) { wc.Headers["User-Agent"] = "Mozilla/5.0"; await wc.DownloadFileTaskAsync(url, cache); } }
                catch { try { File.Delete(cache); } catch { } return; }
            }
            var photo = NouvelleImage(cache, taille);
            if (photo != null) { rond.Background = photo; rond.Child = null; }
        }

        static Border NouvelleCarteAvis(JObj avis)
        {
            var carte = new Border { Style = RessourceXaml<Style>("Verre"), CornerRadius = new CornerRadius(14), Padding = new Thickness(16, 12, 16, 12), Margin = new Thickness(0, 0, 0, 8) };
            var g = new Grid();
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            var rond = new Border { Width = 36, Height = 36, CornerRadius = new CornerRadius(18), VerticalAlignment = VerticalAlignment.Top, Background = Pinceau("#5865F2") };
            string nom = avis.S("nom");
            rond.Child = new TextBlock
            {
                Text = nom != "" ? nom.Substring(0, 1).ToUpper() : "?", FontSize = 14, FontWeight = FontWeights.Bold, Foreground = Brushes.White,
                HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center
            };
            if (Regex.IsMatch(avis.S("av"), "^[A-Za-z0-9_]+$") && Regex.IsMatch(avis.S("uid"), @"^\d+$"))
                ChargerPhotoDiscord($"https://cdn.discordapp.com/avatars/{avis.S("uid")}/{avis.S("av")}.png?size=64", rond, 64);
            var droite = new StackPanel { Margin = new Thickness(12, 0, 0, 0) };
            Grid.SetColumn(droite, 1);
            var entete = new TextBlock { FontSize = 13.5 };
            entete.Inlines.Add(new Run(nom) { FontWeight = FontWeights.SemiBold, Foreground = Brushes.White });
            entete.Inlines.Add(new Run("   " + Etoiles(avis.N("note"))) { Foreground = Pinceau("#FFD60A") });
            string date = DateTimeOffset.FromUnixTimeSeconds((long)avis.N("date")).LocalDateTime.ToString("dd/MM/yyyy");
            entete.Inlines.Add(new Run("   " + date) { Foreground = Pinceau("#98989F"), FontSize = 11.5 });
            droite.Children.Add(entete);
            if (avis.S("texte") != "")
                droite.Children.Add(new TextBlock { Text = avis.S("texte"), TextWrapping = TextWrapping.Wrap, FontSize = 13, LineHeight = 19, Foreground = Pinceau("#C8FFFFFF"), Margin = new Thickness(0, 4, 0, 0) });
            g.Children.Add(rond); g.Children.Add(droite);
            carte.Child = g;
            return carte;
        }

        static void MontrerResultatAvis(JObj d)
        {
            int n = (int)d.N("nombre");
            if (n == 0)
            {
                C.TxtAvisMoyenne.Text = "-";
                C.TxtAvisEtoiles.Text = Etoiles(0);
                C.TxtAvisNombre.Text = "Aucun avis pour l'instant";
            }
            else
            {
                C.TxtAvisMoyenne.Text = d.N("moyenne").ToString("0.0", Fr);
                C.TxtAvisEtoiles.Text = Etoiles(d.N("moyenne"));
                C.TxtAvisNombre.Text = n == 1 ? "1 avis" : $"{n} avis";
            }
            // Formulaire : seulement pour les membres connectés ; leur avis existant est prérempli (modifiable)
            var s = Session();
            var mien = s != null ? d.Objets("avis").FirstOrDefault(a => a.S("uid") == s.Id) : null;
            bool peut = s != null && Membre;
            C.EtoilesAvis.IsEnabled = peut; C.TxtAvisTexte.IsEnabled = peut; C.BtnAvisPublier.IsEnabled = peut;
            C.TxtAvisInfo.Visibility = peut ? Visibility.Collapsed : Visibility.Visible;
            C.TxtAvisInfo.Text = s == null ? "Connecte-toi avec Discord pour donner ton avis." : "Les avis sont réservés aux membres du serveur Discord 7734.";
            C.TxtAvisFormTitre.Text = mien != null ? "Ton avis" : "Donne ton avis";
            C.BtnAvisPublier.Content = mien != null ? "Modifier mon avis" : "Publier mon avis";
            C.BtnAvisSupprimer.Visibility = mien != null ? Visibility.Visible : Visibility.Collapsed;
            noteChoisie = mien != null ? (int)mien.N("note") : 0;
            C.TxtAvisTexte.Text = mien?.S("texte") ?? "";
            MettreAJourEtoilesAvis();
            C.ListeAvis.Children.Clear();
            foreach (var a in d.Objets("avis").Take(30)) C.ListeAvis.Children.Add(NouvelleCarteAvis(a));
        }

        static async void EnvoyerAvis(string methode)
        {
            if (avisPack == null) return;
            if (methode == "POST" && noteChoisie < 1) { Alerte("Choisis une note", "Clique sur les étoiles pour noter le pack de 1 à 5."); return; }
            object corps = methode == "POST" ? new JObj { ["note"] = noteChoisie, ["texte"] = C.TxtAvisTexte.Text.Trim() } : null;
            string chemin = "/avis?pack=" + Uri.EscapeDataString(avisPack);
            ReponseServeur r;
            try { r = await Task.Run(() => RequeteServeur(methode, chemin, corps)); }
            catch { Alerte("Avis non envoyé", "Le serveur ne répond pas. Réessaie dans un moment."); return; }
            switch (r.Statut)
            {
                case 200: if (r.Donnees != null) MontrerResultatAvis(r.Donnees); break;
                case 401: DeconnecterDiscord(); MettreAJourListePacks(); Alerte("Reconnexion nécessaire", "Ta session a expiré : reconnecte-toi avec Discord."); break;
                case 403: Membre = false; MettreAJourCarteCompte(); Alerte("Réservé aux membres", "Les avis sont réservés aux membres du serveur Discord 7734."); break;
                default: Alerte("Avis non envoyé", "Le serveur a refusé cet avis. Réessaie dans un moment."); break;
            }
        }
    }
}
