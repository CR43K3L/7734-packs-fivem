using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Security.Principal;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using WinForms = System.Windows.Forms;
using static Sept734.Appli;

namespace Sept734
{
    public static partial class Appli
    {
        public static readonly string FichierErreurs = Path.Combine(DossierParam, "erreurs.log");

        public static void JournalErreur(Exception ex)
        {
            try
            {
                Directory.CreateDirectory(DossierParam);
                File.AppendAllText(FichierErreurs, $"[{DateTime.Now:yyyy-MM-dd HH:mm:ss}] {ex}\r\n\r\n", Utf8SansBom);
            }
            catch { }
        }
    }

    // Élément du menu (liaison XAML : Nom, Icone, Badge)
    public sealed class Outil { public string Nom { get; set; } public string Icone { get; set; } public string Page { get; set; } public Visibility Badge { get; set; } = Visibility.Collapsed; }

    // Élément de la liste des packs (barre latérale)
    public sealed class ElementPack
    {
        public string Nom { get; set; } public string Base { get; set; } public string Sous { get; set; } public Brush Vignette { get; set; }
        public string Etiquette { get; set; } public Visibility EtiquetteVisible { get; set; } public Brush EtiquetteFond { get; set; } public Brush EtiquetteTexte { get; set; }
    }

    public static partial class Interface
    {
        public static List<Outil> Outils = new List<Outil>();
        static List<ElementPack> elementsPacks = new List<ElementPack>();
        static bool navSilencieux;
        static bool quitter;
        static WinForms.NotifyIcon icone;
        static string packNotif;
        static DateTime derniereVerif = DateTime.MinValue;
        static bool verifEnCours;
        static int ticsVerif;

        // ---------------------------------------------------------------- Démarrage
        public static void Demarrer()
        {
            EstAdmin = new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator);
            var format = FormatDeLEcran();
            EchelleImages = Math.Max(1.0, format.Reel);
            VersionApp = (TexteRessource("version.txt") ?? "").Trim();
            FichierLogo = ExtraireLogo();
            Config = ChargerConfig();
            DefinirCatalogue(Config);   // packs et actualités programmés dans 7734 Studio : cachés jusqu'à leur sortie
            PacksPerso = new List<JObj>();
            string titre = Config.S("nom_installateur"); if (titre == "") titre = "Packs graphiques";
            string accent = Regex.IsMatch(Config.S("couleur"), "^#[0-9A-Fa-f]{6}$") ? Config.S("couleur") : "#FF375F";

            var win = Programme.ChargerFenetre(accent, titre);
            Fenetre = win;
            C.Vider();
            win.SourceInitialized += (s, e) =>
            {
                var h = new WindowInteropHelper(win).Handle;
                try { BarreDesTaches.ConfigurerFenetre(h, "7734.PacksGFX", Process.GetCurrentProcess().MainModule.FileName, "7734"); } catch { }
                try { BarreDesTaches.ArrondirFenetre(h); } catch { }
            };
            UiLog = C.TxtLog; UiBarre = C.Barre; UiStatut = C.TxtStatut; UiEta = C.TxtEta;
            CouleurMarque = (Color)ColorConverter.ConvertFromString(accent);
            DefinirBrosseAccent(CouleurMarque);
            couleurCourante = CouleurMarque;
            var brosseCadre = C.CadreDepot.Stroke;

            // Coins arrondis et tailles qui suivent la fenêtre
            C.GrilleProchain.SizeChanged += (s, e) => { var g = (FrameworkElement)s; g.Clip = new RectangleGeometry(new Rect(0, 0, g.ActualWidth, g.ActualHeight), 19, 19); };
            C.ZoneGalerie.SizeChanged += (s, e) => C.CadreGalerie.Height = Math.Max(300, Math.Min(500, ((FrameworkElement)s).ActualWidth / 2.2));
            C.ZoneComparateur.SizeChanged += (s, e) => C.Comparateur.Height = Math.Max(300, Math.Min(500, ((FrameworkElement)s).ActualWidth / 2.2));
            C.HeroGrille.SizeChanged += (s, e) => { var g = C.HeroGrille; g.Clip = new RectangleGeometry(new Rect(0, 0, g.ActualWidth, g.ActualHeight), 16, 16); };
            var minuteur = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
            minuteur.Tick += (s, e) => { if (C.PageAccueil.Visibility == Visibility.Visible && Fenetre.IsVisible) MettreAJourCompteur(); };
            minuteur.Start();

            // Galerie, à la une, comparateur
            C.GalPrec.Click += (s, e) => ImageGalerie(indexGalerie - 1);
            C.GalSuiv.Click += (s, e) => ImageGalerie(indexGalerie + 1);
            C.BtnMoisVoir.Click += (s, e) => { int i = vedette ?? -1; if (i >= 0 && i < Packs.Count) C.ListePacks.SelectedIndex = i; };
            C.BtnMoisInstaller.Click += (s, e) => { int i = vedette ?? -1; if (i < 0 || i >= Packs.Count) return; C.ListePacks.SelectedIndex = i; InstallerPackIndex(i); };
            C.BtnAvantApres.Click += (s, e) => C.ZoneComparateur.BringIntoView();
            C.BtnQuantV.Click += (s, e) => { ReinitialiserPageImport(); ChoisirOutil("PageImport"); };
            C.Comparateur.MouseLeftButtonDown += (s, e) => { var g = C.Comparateur; g.CaptureMouse(); DefinirComparateur(e.GetPosition(g).X / Math.Max(1, g.ActualWidth)); e.Handled = true; };
            C.Comparateur.MouseMove += (s, e) => { var g = C.Comparateur; if (g.IsMouseCaptured) DefinirComparateur(e.GetPosition(g).X / Math.Max(1, g.ActualWidth)); };
            C.Comparateur.MouseLeftButtonUp += (s, e) => C.Comparateur.ReleaseMouseCapture();
            C.Comparateur.SizeChanged += (s, e) => { var g = C.Comparateur; g.Clip = new RectangleGeometry(new Rect(0, 0, g.ActualWidth, g.ActualHeight), 14, 14); DefinirComparateur(ratioComp); };
            C.BtnVoter.Click += (s, e) => Voter();

            // Logo et icône
            var petit = NouvelleImage(FichierLogo, 160);
            if (petit != null) { C.LogoPetit.Background = petit; C.LogoAlerte.Background = petit; C.TutoLogo.Background = petit; }
            try
            {
                var ico = new BitmapImage();
                ico.BeginInit(); ico.CacheOption = BitmapCacheOption.OnLoad; ico.DecodePixelWidth = 256; ico.UriSource = new Uri(FichierLogo); ico.EndInit(); ico.Freeze();
                win.Icon = ico;
            }
            catch { }
            C.TxtTitre.Text = titre;

            // Menu
            Outils = new List<Outil>
            {
                new Outil { Nom = "Accueil", Icone = "", Page = "PageAccueil" },
                new Outil { Nom = "7734 Packs", Icone = "", Page = "PageCatalogue" },
                new Outil { Nom = "Tes propres packs", Icone = "", Page = "PagePacksLocaux" },
                new Outil { Nom = "Packs customs", Icone = "", Page = "PageCommu" },
                new Outil { Nom = "Paramètres", Icone = "", Page = "PageParametres" },
            };
            C.ListeOutils.ItemsSource = Outils;
            C.ListeAccueil.ItemsSource = new[] { new Outil { Nom = "À la une", Icone = "" } };

            CheminFiveM = TrouverCheminFiveM();
            try { NettoyerTelechargementsAnciens(); } catch { }
            MettreAJourListePacks();
            PreparerCommande();
            ReinitialiserPageImport();
            PreparerPacksLocaux();

            // ---- Fenêtre
            win.MouseLeftButtonDown += (s, e) => { try { if (e.ButtonState == MouseButtonState.Pressed) Fenetre.DragMove(); } catch { } };
            C.BtnFermer.Click += (s, e) => Fermer();
            C.BtnReduire.Click += (s, e) => Fenetre.WindowState = WindowState.Minimized;
            win.Closing += (s, e) =>
            {
                if (quitter) return;
                e.Cancel = true;
                Fermer();
            };
            DefinirTailleFenetre(format);
            foreach (var carte in new FrameworkElement[] { C.CarteHero, C.CarteMois, C.CarteProchain }) if (carte != null) carte.CacheMode = new BitmapCache(Math.Max(1.0, format.Reel));
            C.AlerteOui.Click += (s, e) => RepondreAlerte(true);
            C.AlerteNon.Click += (s, e) => RepondreAlerte(false);
            C.BtnDetails.Click += (s, e) =>
            {
                var z = C.ZoneProgression;
                if (z.Visibility == Visibility.Visible) { z.Visibility = Visibility.Collapsed; C.BtnDetails.Content = "Détails"; }
                else { z.Visibility = Visibility.Visible; C.BtnDetails.Content = "Masquer les détails"; }
            };

            // ---- Navigation
            C.ListePacks.SelectionChanged += (s, e) =>
            {
                int i = C.ListePacks.SelectedIndex;
                if (i < 0 || i >= Packs.Count) return;
                // Page d'un pack : l'onglet d'où il vient reste allumé dans la barre (sans changer de page)
                navSilencieux = true;
                string onglet = Packs[i].B("local") ? "PagePacksLocaux" : PackCustom(Packs[i]) ? "PageCommu" : "PageCatalogue";
                C.ListeOutils.SelectedIndex = Outils.FindIndex(o => o.Page == onglet);
                navSilencieux = false;
                C.ListeAccueil.SelectedIndex = -1;
                MontrerPage("PagePack");
                MontrerPack(i);
            };
            C.ListeOutils.SelectionChanged += (s, e) =>
            {
                int i = C.ListeOutils.SelectedIndex;
                if (i < 0 || navSilencieux) return;
                C.ListePacks.SelectedIndex = -1;
                C.ListeAccueil.SelectedIndex = -1;
                MontrerPage(Outils[i].Page);
            };
            C.ListeAccueil.SelectionChanged += (s, e) =>
            {
                if (C.ListeAccueil.SelectedIndex < 0) return;
                C.ListePacks.SelectedIndex = -1;
                C.ListeOutils.SelectedIndex = -1;
                MontrerPage("PageAccueil");
            };

            // ---- Page pack, dossiers
            C.BtnOuvrir.Click += (s, e) => { if (!string.IsNullOrEmpty(CheminFiveM)) Process.Start("explorer.exe", "\"" + CheminFiveM + "\""); };
            C.BtnParcourir.Click += (s, e) => ChoisirDossierFiveM();
            C.BtnParcourirGta.Click += (s, e) => ChoisirDossierGta();
            C.BtnOuvrirGta.Click += (s, e) => { var g = TrouverCheminGta(CheminFiveM); if (g != null) Process.Start("explorer.exe", "\"" + g + "\""); };
            C.BtnInstaller.Click += (s, e) => InstallerPackIndex(IndexPack);
            C.BtnAvisPublier.Click += (s, e) => EnvoyerAvis("POST");
            C.BtnAvisSupprimer.Click += (s, e) => { if (Alerte("Supprimer ton avis ?", "Ton avis et ta note disparaîtront de ce pack.", true, "Supprimer")) EnvoyerAvis("DELETE"); };

            // ---- Écran d'accueil
            C.BtnBienvenueDiscord.Click += (s, e) => { if (AttenteDiscord != null) AnnulerConnexion(); else DemarrerConnexion(); };
            C.BtnBienvenueFiveM.Click += (s, e) => { ChoisirDossierFiveM(); MontrerBienvenue("dossiers"); };
            C.BtnBienvenueGta.Click += (s, e) => { ChoisirDossierGta(); MontrerBienvenue("dossiers"); };
            C.BtnBienvenueContinuer.Click += (s, e) =>
            {
                SetParametre("dossiers_ok", true);
                etapeBienvenue = null;
                C.Bienvenue.Visibility = Visibility.Collapsed;
                MettreAJourInstalle(); MettreAJourEtatsPacks();
                if (IndexPack >= 0 && IndexPack < Packs.Count) MontrerAvis(Packs[IndexPack]);
            };

            // ---- Page import (QuantV / mise à jour)
            C.BtnChoisirFichier.Click += (s, e) =>
            {
                var dlg = new Microsoft.Win32.OpenFileDialog { Title = "Choisir le fichier de la mise à jour", Filter = "Archives (*.zip;*.rar;*.7z)|*.zip;*.rar;*.7z" };
                if (dlg.ShowDialog(Fenetre) == true) ChoisirFichierMaj(dlg.FileName);
            };
            C.ZoneDepot.DragOver += (s, e) => { e.Effects = DragDropEffects.Copy; e.Handled = true; };
            C.ZoneDepot.DragEnter += (s, e) => C.CadreDepot.Stroke = BrosseAccent;
            C.ZoneDepot.DragLeave += (s, e) => C.CadreDepot.Stroke = brosseCadre;
            C.ZoneDepot.Drop += (s, e) =>
            {
                C.CadreDepot.Stroke = brosseCadre;
                if (e.Data.GetData(DataFormats.FileDrop) is string[] f && f.Length > 0) ChoisirFichierMaj(f[0]);
            };
            C.BtnInstallerMaj.Click += (s, e) => InstallerFichierImport();

            // ---- Paramètres
            C.BtnViderCache.Click += (s, e) =>
            {
                if (!Alerte("Vider le cache de FiveM ?", "Les fichiers temporaires seront supprimés définitivement. Vos fichiers de jeu, réglages et packs ne sont pas touchés.", true, "Vider")) return;
                Operation(C.BtnViderCache, "Nettoyage…", () =>
                {
                    long libere = ViderCacheFiveM(CheminFiveM);
                    Progression(100, $"Cache vidé : {FormatTaille(libere)} libérés.");
                    Alerte("Cache vidé", $"{FormatTaille(libere)} libérés. FiveM recréera le cache au prochain lancement.");
                });
            };
            C.BtnArreter.Click += (s, e) =>
            {
                if (!ArretPossible) return;
                if (Alerte("Arrêter le téléchargement ?", "Rien ne sera installé. Ce qui est déjà téléchargé est gardé : tu pourras reprendre plus tard sans tout retélécharger.", true, "Arrêter", "Continuer"))
                { DemandeArret = true; C.TxtStatut.Text = "Arrêt du téléchargement…"; }
            };
            C.BtnAnnulerDerniere.Click += (s, e) =>
            {
                var couches = Couches(CheminFiveM);
                if (couches.Count == 0) return;
                string nom = couches.Last().Etat.S("nom");
                if (!Alerte($"Annuler « {nom} » ?", "Les fichiers seront remis exactement comme avant cette installation.", true, "Annuler l'installation")) return;
                Operation(null, "Restauration…", () => { VerifierFiveMFerme(); RetirerDerniereCouche(CheminFiveM); Progression(100, $"« {nom} » annulé."); });
            };
            C.BtnCompte.Click += (s, e) => ClicCompte();
            C.ChkNotifs.Click += (s, e) => { if (!chargementParam) SetParametre("notifs_off", C.ChkNotifs.IsChecked != true); };
            C.ChkDemarrage.Click += (s, e) => { if (!chargementParam) DefinirLancementAuDemarrage(C.ChkDemarrage.IsChecked == true); };
            C.ChkArrierePlan.Click += (s, e) => { if (!chargementParam) SetParametre("arriere_plan", C.ChkArrierePlan.IsChecked == true); };
            C.ChkStatutDiscord.Click += (s, e) => { if (chargementParam) return; SetParametre("statut_discord", C.ChkStatutDiscord.IsChecked == true); MettreAJourStatutDiscord(); };
            C.BtnRevoirTuto.Click += (s, e) => { if (!Occupe) DemarrerTuto(); };
            C.BtnVerifMaj.Click += async (s, e) =>
            {
                MiseAJour maj;
                try { maj = await Task.Run(() => MiseAJourDisponible(Config.S("depot_github"), VersionApp)); }
                catch { Alerte("Vérification impossible", "Vérifie ta connexion Internet et réessaie."); return; }
                if (maj != null) await VerifierMiseAJourApp(); else Alerte("L'appli est à jour", $"Tu as la dernière version ({VersionApp}).");
            };
            C.BtnCommander.Click += (s, e) => EnvoyerCommande();
            C.BtnViderArchives.Click += (s, e) =>
            {
                if (ArchivesGardees().Count == 0) return;
                if (!Alerte("Libérer la place ?", "Les packs gardés sur ce PC seront supprimés. Tes packs installés restent en place ; pour revenir à un autre pack, il faudra simplement le retélécharger.", true, "Libérer")) return;
                long libere = ViderArchivesGardees();
                MettreAJourSauvegardes();
                Alerte("Place libérée", $"{FormatTaille(libere)} libérés.");
            };
            C.BtnVanilla.Click += (s, e) =>
            {
                if (!Alerte("Passer en jeu vanilla ?", "Mods, ReShade et ENB seront mis de côté (rien n'est supprimé). Pour retrouver ton pack : « Quitter le vanilla » sur cette page.", true, "Passer en vanilla")) return;
                Operation(null, "Passage en vanilla…", () =>
                {
                    if (PasserEnVanilla(CheminFiveM)) Progression(100, "Jeu vanilla : aucun pack graphique actif.");
                    else Progression(100, "Déjà vanilla : aucun mod, ReShade ni ENB en place.");
                });
            };
            C.BtnToutRestaurer.Click += (s, e) =>
            {
                if (!Alerte("Revenir aux graphismes d'origine ?", "Tous les packs et mises à jour installés par l'application seront retirés, et vos fichiers d'origine remis en place.", true, "Tout restaurer")) return;
                Operation(null, "Restauration…", () => { VerifierFiveMFerme(); RetirerToutesCouches(CheminFiveM); Progression(100, "Graphismes d'origine restaurés."); });
            };
            C.BtnRestaurerReglages.Click += (s, e) =>
            {
                if (!Alerte("Restaurer les paramètres ?", "Les paramètres graphiques d'avant votre dernière modification seront remis en place.", true, "Restaurer")) return;
                Operation(null, "Restauration…", () => { RestaurerReglages(); Progression(100, "Paramètres précédents restaurés."); });
            };

            // ---- Tutoriel
            C.BtnAide.Click += (s, e) => { if (!Occupe) DemarrerTuto(); };
            C.TutoPasser.Click += (s, e) => ArreterTuto();
            C.TutoPrecedent.Click += (s, e) => { if (etapeTuto > 0) MontrerEtapeTuto(etapeTuto - 1); };
            C.TutoSuivant.Click += (s, e) => { if (etapeTuto >= etapesActives.Count - 1) ArreterTuto(); else MontrerEtapeTuto(etapeTuto + 1); };
            win.KeyDown += (s, e) =>
            {
                if (C.Tuto.Visibility != Visibility.Visible) return;
                switch (e.Key)
                {
                    case Key.Escape: ArreterTuto(); e.Handled = true; break;
                    case Key.Right: case Key.Return: C.TutoSuivant.RaiseEvent(new RoutedEventArgs(Button.ClickEvent)); e.Handled = true; break;
                    case Key.Left: if (etapeTuto > 0) MontrerEtapeTuto(etapeTuto - 1); e.Handled = true; break;
                }
            };

            // ---- Zone de notification (icône près de l'horloge)
            CreerIcone();

            // ---- Démarrage
            if (Packs.Count > 0) ChoisirOutil("PageAccueil"); else ChoisirOutil("PageImport");
            MettreAJourInstalle();
            MettreAJourEtatsPacks();
            MettreAJourBadgeCommu();
            try { var n = NouveautesAAnnoncer(true); } catch { }   // ce qui est déjà visible au lancement n'est pas annoncé
            derniereVerif = DateTime.Now;
            win.Activated += (s, e) => { if ((DateTime.Now - derniereVerif).TotalSeconds >= 60) VerifierEnFond(); };
            // Toutes les minutes : sorties programmées ; toutes les 10 min : nouveautés (aussi quand la fenêtre est cachée)
            var minuteurFond = new DispatcherTimer { Interval = TimeSpan.FromSeconds(5) };
            minuteurFond.Tick += (s, e) =>
            {
                ticsVerif++;
                if (ticsVerif % 12 == 0 && !Occupe && SignatureDesVisibles() != SignatureVisibles) { try { MontrerSorties(); } catch { } }
                if (ticsVerif >= 120) { ticsVerif = 0; VerifierEnFond(); }
            };
            minuteurFond.Start();
            Task.Run(() => CarteGpu());   // détection de la carte graphique (WMI) sans faire attendre l'interface

            if (Programme.Capture != null)
            {
                // Mode capture : la page demandée (ou un pack par son numéro), rendue dans un PNG, puis on quitte
                string pg = Programme.CapturePage;
                if (pg != null && int.TryParse(pg, out int ip)) C.ListePacks.SelectedIndex = ip;
                else if (pg == "Bienvenue") MontrerBienvenue(EtapeAccueil() ?? "dossiers");
                else if (pg == "Tuto") { win.ContentRendered += (s, e) => DemarrerTuto(); }
                else if (pg != null) ChoisirOutil(pg);
                win.ContentRendered += async (s, e) =>
                {
                    await Task.Delay(2500);
                    Fenetre.UpdateLayout();
                    var rtb = new RenderTargetBitmap((int)Fenetre.ActualWidth, (int)Fenetre.ActualHeight, 96, 96, PixelFormats.Pbgra32);
                    rtb.Render((Visual)Fenetre.Content);
                    var enc = new PngBitmapEncoder();
                    enc.Frames.Add(BitmapFrame.Create(rtb));
                    using (var fs = File.Create(Programme.Capture)) enc.Save(fs);
                    Quitter();
                };
                win.Show();
                return;
            }

            // Lancement au démarrage activé par défaut, une seule fois : si le joueur le coupe ensuite, on n'y touche plus
            if (Parametres()?.Has("demarrage") != true)
            {
                Task.Run(() =>
                {
                    bool ok = ExecuterSchtasks(ArgumentsTache(true));
                    Fenetre?.Dispatcher.BeginInvoke(new Action(() =>
                    {
                        SetParametre("demarrage", ok);
                        chargementParam = true; C.ChkDemarrage.IsChecked = ok; chargementParam = false;
                    }));
                });
            }

            string etape = EtapeAccueil();
            if (etape != null) MontrerBienvenue(etape);
            bool premierRendu = true;
            win.ContentRendered += async (s, e) =>
            {
                if (!premierRendu) return;
                premierRendu = false;
                // Config et packs perso à jour (en arrière-plan), puis mises à jour de l'appli et du pack installé
                VerifierEnFond();
                await VerifierMiseAJourApp();
                if (Fenetre.IsVisible && etapeBienvenue == null) { try { VerifierMajPacks(); } catch (Exception ex) { Journal("Vérification des packs impossible : " + ex.Message); } }
            };

            // Lancé avec Windows : reste caché dans la zone de notification (sauf si quelque chose reste à configurer)
            if (Programme.AuDemarrage && etape == null)
            {
                win.Visibility = Visibility.Hidden;
                win.Show(); win.Hide();
                VerifierEnFond();
            }
            else win.Show();
        }

        static string ExtraireLogo()
        {
            string cible = Path.Combine(DossierImagesApp, "logo.png");
            try
            {
                using (var s = Ressource("logo.png"))
                {
                    if (s == null) return cible;
                    if (!File.Exists(cible) || new FileInfo(cible).Length != s.Length)
                    {
                        Directory.CreateDirectory(DossierImagesApp);
                        using (var f = File.Create(cible)) s.CopyTo(f);
                    }
                }
            }
            catch { }
            return cible;
        }

        // ---------------------------------------------------------------- Fenêtre, zone de notification, quitter
        public static bool GarderEnArrierePlan()
        {
            var p = Parametres();
            return p == null || !p.Has("arriere_plan") || p.B("arriere_plan");
        }

        static void Fermer()
        {
            if (GarderEnArrierePlan())
            {
                // Une installation continue même fenêtre cachée : la carte de progression est là au retour
                Fenetre.Hide();
                MettreAJourStatutDiscord();
                if (!(Parametres()?.B("bulle_fond_vue") ?? false))
                {
                    SetParametre("bulle_fond_vue", true);
                    icone?.ShowBalloonTip(6000, "7734 reste ouvert", "7734 tourne en arrière-plan pour te prévenir des nouveaux packs. Clic droit sur cette icône pour le quitter.", WinForms.ToolTipIcon.None);
                }
                return;
            }
            if (Occupe) { Alerte("Une opération est en cours", $"Attends la fin de « {NomOperation} » avant de fermer 7734."); return; }
            Quitter();
        }

        public static void Quitter()
        {
            if (Occupe) { Montrer(); Alerte("Une opération est en cours", $"Attends la fin de « {NomOperation} » avant de quitter 7734."); return; }
            quitter = true;
            try { ArreterConnexionDiscord(); } catch { }
            try { FermerStatutDiscord(); } catch { }
            if (icone != null) { icone.Visible = false; icone.Dispose(); icone = null; }
            try { Fenetre?.Close(); } catch { }
            Application.Current.Shutdown();
        }

        // Demandé par 7734 Setup : mise à jour (quitter) ou désinstallation (on retire aussi le lancement au démarrage)
        public static void QuitterPourSetup(bool desinstaller)
        {
            if (desinstaller && !Occupe) ExecuterSchtasks(ArgumentsTache(false));
            Quitter();
        }

        public static void Montrer()
        {
            var f = Fenetre;
            if (f == null) return;
            if (!f.IsVisible) f.Show();
            if (f.WindowState == WindowState.Minimized) f.WindowState = WindowState.Normal;
            f.Activate();
            f.Topmost = true; f.Topmost = false;
            MettreAJourStatutDiscord();
        }

        static void CreerIcone()
        {
            icone = new WinForms.NotifyIcon { Text = "7734 Packs" };
            try
            {
                using (var bmp = new System.Drawing.Bitmap(System.Drawing.Image.FromFile(FichierLogo), 32, 32))
                    icone.Icon = System.Drawing.Icon.FromHandle(bmp.GetHicon());
            }
            catch { icone.Icon = System.Drawing.SystemIcons.Application; }
            var menu = new WinForms.ContextMenuStrip();
            menu.Items.Add("Ouvrir 7734", null, (s, e) => Montrer());
            menu.Items.Add(new WinForms.ToolStripSeparator());
            menu.Items.Add("Quitter", null, (s, e) => Quitter());
            icone.ContextMenuStrip = menu;
            icone.MouseClick += (s, e) => { if (e.Button == WinForms.MouseButtons.Left) Montrer(); };
            icone.BalloonTipClicked += (s, e) =>
            {
                Montrer();
                string nom = packNotif; packNotif = null;
                if (nom != null && !Occupe)
                {
                    int i = Packs.FindIndex(p => p.S("nom") == nom);
                    if (i >= 0) { C.ListePacks.SelectedIndex = -1; C.ListePacks.SelectedIndex = i; }
                }
            };
            icone.Visible = true;
        }

        static void Notifier(Nouveaute n)
        {
            if (n == null || icone == null) return;
            packNotif = n.Pack;
            icone.ShowBalloonTip(8000, n.Titre, n.Texte, WinForms.ToolTipIcon.None);
        }

        static void EnvoyerNouveautes() { try { Notifier(NouveautesAAnnoncer()); } catch { } }

        // ---------------------------------------------------------------- Lancement avec Windows (tâche planifiée)
        // L'appli demande les droits administrateur : une entrée « Exécuter » afficherait la fenêtre UAC à chaque démarrage.
        // Une tâche planifiée « à l'ouverture de session, niveau le plus élevé » la lance sans fenêtre UAC.
        const string NomTache = "7734 Packs";

        public static bool LancementAuDemarrage()
        {
            try
            {
                var psi = new ProcessStartInfo("schtasks.exe", $"/Query /TN \"{NomTache}\"") { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true };
                using (var p = Process.Start(psi)) { p.StandardOutput.ReadToEnd(); p.WaitForExit(5000); return p.ExitCode == 0; }
            }
            catch { return false; }
        }

        static string ArgumentsTache(bool actif)
        {
            string exe = Process.GetCurrentProcess().MainModule.FileName;
            return actif
                ? $"/Create /F /TN \"{NomTache}\" /SC ONLOGON /RL HIGHEST /DELAY 0000:20 /TR \"\\\"{exe}\\\" /demarrage\""
                : $"/Delete /F /TN \"{NomTache}\"";
        }

        // Renvoie true si schtasks a réussi ; l'erreur de Windows dans erreur
        static bool ExecuterSchtasks(string args) => ExecuterSchtasks(args, out _);
        static bool ExecuterSchtasks(string args, out string erreur)
        {
            erreur = "";
            try
            {
                var psi = new ProcessStartInfo("schtasks.exe", args) { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true };
                using (var p = Process.Start(psi))
                {
                    p.StandardOutput.ReadToEndAsync();
                    erreur = p.StandardError.ReadToEnd().Trim();
                    if (!p.WaitForExit(10000)) return false;
                    return p.ExitCode == 0;
                }
            }
            catch (Exception ex) { erreur = ex.Message; return false; }
        }

        static void DefinirLancementAuDemarrage(bool actif)
        {
            try
            {
                if (!ExecuterSchtasks(ArgumentsTache(actif), out string err) && actif) throw new Exception(err);
                SetParametre("demarrage", actif);
            }
            catch (Exception ex) { Alerte("Réglage non appliqué", "Windows a refusé le lancement automatique : " + ex.Message); }
            chargementParam = true; C.ChkDemarrage.IsChecked = LancementAuDemarrage(); chargementParam = false;
        }

        // ---------------------------------------------------------------- Statut Discord
        public static void MettreAJourStatutDiscord()
        {
            if (Fenetre == null) return;
            try
            {
                string details, etat;
                var actif = string.IsNullOrEmpty(CheminFiveM) ? null : PackEnPlace();
                string pack = actif?.Pack != null ? DecouperNomPack(actif.Pack.S("nom")).Nom : null;
                if (Occupe && PackEnCours != null) { details = "Installe " + DecouperNomPack(PackEnCours.S("nom")).Nom; etat = "7734 Packs graphiques"; }
                else if (pack != null) { details = "Pack graphique : " + pack; etat = actif.Pack.B("local") ? "Son propre pack" : "7734 Packs graphiques"; }
                else if (actif?.Etat == "vanilla") { details = "Jeu vanilla"; etat = "7734 Packs graphiques"; }
                else { details = "Choisit un pack graphique"; etat = "7734 Packs graphiques"; }
                DefinirStatutDiscord(details, etat);
            }
            catch { }
        }

        // ---------------------------------------------------------------- Liste des packs (barre latérale)
        public static void MettreAJourListePacks()
        {
            string selection = IndexPack >= 0 && IndexPack < Packs.Count ? Packs[IndexPack].S("nom") : null;
            Packs = PacksPublics.Concat(PacksPerso).Concat(PacksLocaux()).ToList();
            var orangeFond = Pinceau("#33FF9F0A"); var orangeTexte = Pinceau("#FFB340");
            var bleuFond = Pinceau("#335E8BFF"); var bleuTexte = Pinceau("#8EB4FF");
            var vertFond = Pinceau("#3330D158"); var vertTexte = Pinceau("#5BE584");
            elementsPacks = Packs.Select(p =>
            {
                var morceaux = new List<string>();
                if (p.S("version") != "") morceaux.Add("Version " + p.S("version"));
                if (p.S("taille") != "") morceaux.Add(p.S("taille"));
                string b = morceaux.Count > 0 ? string.Join("  ·  ", morceaux) : "Pack graphique";
                var n = DecouperNomPack(p.S("nom"));
                Brush vignette = null;
                if (p.S("image") != "") { var ch = ImageApercu(p.S("image")); if (ch != null) vignette = NouvelleImage(ch, 96); }
                if (vignette == null) vignette = NouvelleImage(FichierLogo, 96);
                if (vignette != null) { ((ImageBrush)vignette).Stretch = Stretch.UniformToFill; vignette.Freeze(); }
                bool perso = p.B("perso"), local = p.B("local");
                string etiquette = local ? "PC" : perso ? "PERSO" : n.Etiquette;
                return new ElementPack
                {
                    Nom = n.Nom, Base = b, Sous = b, Vignette = vignette, Etiquette = etiquette,
                    EtiquetteVisible = etiquette != "" ? Visibility.Visible : Visibility.Collapsed,
                    EtiquetteFond = local ? vertFond : perso ? bleuFond : orangeFond, EtiquetteTexte = local ? vertTexte : perso ? bleuTexte : orangeTexte
                };
            }).ToList();
            C.ListePacks.ItemsSource = elementsPacks;
            if (selection != null)
            {
                int i = Packs.FindIndex(p => p.S("nom") == selection);
                if (i >= 0) C.ListePacks.SelectedIndex = i;
            }
            MettreAJourEtatsPacks();
            MettreAJourCarteCompte();
            MettreAJourMesAchats();
            MettreAJourInstalle();   // bouton Acheter / Paiement en cours de la page du pack
        }

        // Statut affiché sous chaque pack dans la barre latérale
        public static void MettreAJourEtatsPacks()
        {
            if (elementsPacks.Count != Packs.Count) return;
            var couches = Couches(CheminFiveM);
            for (int i = 0; i < Packs.Count; i++)
            {
                string e = EtatPack(Packs[i], couches);
                elementsPacks[i].Sous = elementsPacks[i].Base + (e == "ajour" ? "  ·  Installé ✓" : e == "maj" ? "  ·  Mise à jour" : "");
            }
            C.ListePacks.Items.Refresh();
            MettreAJourGrillePacks();
        }

        // ---------------------------------------------------------------- Compte Discord
        public static void MettreAJourCarteCompte()
        {
            if (C.CarteCompte == null) return;
            if (Config.S("serveur") == "") { C.CarteCompte.Visibility = Visibility.Collapsed; return; }
            C.CarteCompte.Visibility = Visibility.Visible;
            var s = Session();
            var icones = RessourceXaml<FontFamily>("Icones");
            if (AttenteDiscord != null)
            {
                C.TxtCompteNom.Text = "Connexion en cours…";
                C.TxtCompteSous.Text = "Termine dans ton navigateur";
                C.TxtCompteSous.Visibility = Visibility.Visible;
                C.BtnCompte.Content = "Annuler";
            }
            else if (s != null)
            {
                C.TxtCompteInitiale.FontFamily = new FontFamily("Segoe UI");
                C.TxtCompteInitiale.Text = s.Nom != "" ? s.Nom.Substring(0, 1).ToUpper() : "?";
                C.RondCompte.Background = Pinceau("#5865F2");
                C.TxtCompteInitiale.Visibility = Visibility.Visible;
                // Photo de profil Discord, sinon l'initiale sur fond violet
                if (Regex.IsMatch(s.Avatar ?? "", "^[A-Za-z0-9_]+$") && Regex.IsMatch(s.Id ?? "", @"^\d+$"))
                    ChargerPhotoCompte($"https://cdn.discordapp.com/avatars/{s.Id}/{s.Avatar}.png?size=128");
                C.TxtCompteNom.Text = s.Nom;
                C.TxtCompteSous.Text = !Membre ? "Pas encore membre du Discord" : Vip ? "Membre VIP  ·  tous les packs inclus" : "";
                C.TxtCompteSous.Visibility = C.TxtCompteSous.Text != "" ? Visibility.Visible : Visibility.Collapsed;
                C.BtnCompte.Content = "";
                C.BtnCompte.FontFamily = icones;
                C.BtnCompte.Padding = new Thickness(11, 9, 11, 9);
                C.BtnCompte.ToolTip = "Se déconnecter";
                C.BtnCompte.Background = Pinceau("#26FFFFFF");
            }
            else
            {
                C.TxtCompteInitiale.FontFamily = icones;
                C.TxtCompteInitiale.Text = "";
                C.TxtCompteInitiale.Visibility = Visibility.Visible;
                C.RondCompte.Background = Pinceau("#5865F2");
                C.TxtCompteNom.Text = "Connexion Discord";
                C.TxtCompteSous.Text = "Pour télécharger les packs";
                C.TxtCompteSous.Visibility = Visibility.Visible;
                C.BtnCompte.Content = "Connexion";
                C.BtnCompte.FontFamily = new FontFamily("Segoe UI Variable Display, Segoe UI");
                C.BtnCompte.Padding = new Thickness(12, 6, 12, 6);
                C.BtnCompte.ToolTip = null;
                C.BtnCompte.Background = Pinceau("#5865F2");
            }
            // Écran d'accueil ouvert sur l'étape Discord : suit l'état de la connexion
            if (C.Bienvenue.Visibility == Visibility.Visible && etapeBienvenue == "discord") MontrerBienvenue("discord");
        }

        static async void ChargerPhotoCompte(string url)
        {
            string cache = Path.Combine(Temp, "PackGFX_apercu_" + CleStable(url) + ".img");
            if (!File.Exists(cache))
            {
                try { using (var wc = new System.Net.WebClient()) { wc.Headers["User-Agent"] = "Mozilla/5.0"; await wc.DownloadFileTaskAsync(url, cache); } }
                catch { try { File.Delete(cache); } catch { } return; }
            }
            var photo = NouvelleImage(cache, 128);
            if (photo != null && Session() != null) { C.RondCompte.Background = photo; C.TxtCompteInitiale.Visibility = Visibility.Collapsed; }
        }

        static void ClicCompte()
        {
            if (AttenteDiscord != null) { AnnulerConnexion(); return; }
            if (Session() != null)
            {
                if (!Alerte("Se déconnecter ?", "Tes packs perso disparaîtront de la liste jusqu'à ta prochaine connexion. Un pack perso déjà installé reste en place.", true, "Déconnexion")) return;
                bool persoAffiche = IndexPack >= 0 && IndexPack < Packs.Count && Packs[IndexPack].B("perso");
                DeconnecterDiscord();
                MettreAJourListePacks();
                if (persoAffiche) { IndexPack = -1; ChoisirOutil("PageAccueil"); }
                // Connexion obligatoire : retour à l'écran d'accueil
                if (Config.S("serveur") != "") MontrerBienvenue("discord");
                return;
            }
            DemarrerConnexion();
        }

        public static async void DemarrerConnexion()
        {
            if (AttenteDiscord != null || Config.S("serveur") == "") return;
            AttenteConnexion a;
            try { a = DemarrerConnexionDiscord(); }
            catch (Exception ex) { Alerte("Connexion impossible", ex.Message); return; }
            MettreAJourCarteCompte();
            string jeton = null;
            try { jeton = await a.Tache; } catch { }
            if (AttenteDiscord != a) return;   // annulée entre-temps
            ArreterConnexionDiscord();
            MettreAJourCarteCompte();
            if (jeton == null) return;
            try
            {
                EnregistrerJetonDiscord(jeton);
                await Task.Run(() => MettreAJourPacksPerso());
            }
            catch { Alerte("Connexion impossible", "Le serveur des packs perso ne répond pas. Réessaie dans un moment."); }
            MettreAJourListePacks();
            Montrer();
            // Écran d'accueil : connexion faite, on passe aux dossiers du jeu
            if (etapeBienvenue == "discord" && Session() != null) MontrerBienvenue("dossiers");
            int nb = PacksPerso.Count;
            if (nb > 0) Alerte($"Bienvenue {Session()?.Nom} !", nb == 1 ? "Ton pack perso est disponible dans la liste des packs." : $"Tes {nb} packs perso sont disponibles dans la liste des packs.");
        }

        static void AnnulerConnexion()
        {
            ArreterConnexionDiscord();
            MettreAJourCarteCompte();
        }

        // ---------------------------------------------------------------- Vérification en arrière-plan
        // Toutes les 10 min, et quand la fenêtre revient au premier plan : packs perso, catalogue et notifications.
        static async void VerifierEnFond()
        {
            if (verifEnCours || Occupe || Fenetre == null) return;
            verifEnCours = true;
            derniereVerif = DateTime.Now;
            try
            {
                var s = Session();
                string urlPerso = s != null && Config.S("serveur") != "" ? UrlServeur("/packs") : null;
                string urlConfig = UrlConfigDistante(Config);
                if (urlPerso == null && urlConfig == null) return;
                string jeton = s?.Jeton;
                var res = await Task.Run(() =>
                {
                    string perso = null, cfg = null;
                    // Paiements PayPal validés depuis la dernière fois : finalisés avant de relire les packs (déjà débloqués)
                    var payes = new List<string>();
                    if (urlPerso != null) try { payes = FinaliserCommandesPaypal(); } catch { }
                    if (urlPerso != null) try { perso = LireAvecJeton(urlPerso, jeton, 8000); } catch { }
                    if (urlConfig != null) try { cfg = TexteWeb(urlConfig, 8000); } catch { }
                    LireTelechargements();
                    return (perso, cfg, payes);
                });
                AppliquerVerif(res.perso, res.cfg, jeton, res.payes);
            }
            catch { }
            finally { verifEnCours = false; }
        }

        static string derniersCompteurs = "";

        static void AppliquerVerif(string perso, string texteConfig, string jetonEnvoye, List<string> payesPaypal = null)
        {
            // Une installation a démarré entre-temps : on ne touche pas aux listes, la prochaine vérification s'en chargera
            if (Occupe) return;
            string avant = SignaturePerso();
            bool changeCatalogue = false;
            if (texteConfig != null && texteConfig != TexteConfig)
            {
                try
                {
                    var cfg = ConfigDistante(texteConfig, Config);
                    if (cfg != null)
                    {
                        if (Config.S("serveur") != "" && cfg.S("serveur") == "") cfg["serveur"] = Config.S("serveur");
                        TexteConfig = texteConfig;
                        SaveConfigCache(texteConfig);
                        Config = cfg;
                        changeCatalogue = true;
                        DefinirCatalogue(cfg);
                    }
                }
                catch { }
            }
            var s = Session();
            var enAttente = new HashSet<string>(DemandesAchat);
            // Paiement PayPal finalisé en arrière-plan (sauf celui que la fenêtre d'achat suit déjà)
            if (payesPaypal != null) foreach (var id in payesPaypal) if (!paiementsEnCours.Contains(id)) enAttente.Add(id);
            if (perso != null && s != null && s.Jeton == jetonEnvoye)
            {
                if (perso == SessionInvalide) DeconnecterDiscord();
                else try { DefinirDonneesPerso(Json.ParseObj(perso), s); } catch { }
            }
            // Paiement validé dans 7734 Studio depuis la dernière vérification : on prévient le joueur
            foreach (var id in enAttente.Where(id => AccesPacks.S(id) == "achete"))
            {
                string nom = Packs.FirstOrDefault(x => x.S("id") == id)?.S("nom") ?? id;
                try { Notifier(new Nouveaute { Cle = "achat:" + id, Titre = "Pack débloqué", Texte = $"« {nom} » est à toi : il est prêt à installer.", Pack = nom }); } catch { }
            }
            string compteurs = string.Join(",", Telechargements.OrderBy(kv => kv.Key).Select(kv => kv.Key + "=" + kv.Value));
            bool changeCompteurs = compteurs != derniersCompteurs;
            derniersCompteurs = compteurs;
            if (changeCatalogue || changeCompteurs || SignaturePerso() != avant)
            {
                MettreAJourListePacks();
                if (C.PageAccueil.Visibility == Visibility.Visible) MettreAJourAccueil();
                MettreAJourGrillePacks();
                if (changeCatalogue) try { MettreAJourBadgeCommu(); } catch { }
            }
            EnvoyerNouveautes();
            MettreAJourStatutDiscord();
        }

        // Sortie atteinte pendant que l'appli est ouverte : listes mises à jour, notification, et lien demandé au serveur
        static void MontrerSorties()
        {
            MettreAJourVisibles();
            MettreAJourListePacks();
            if (C.PageAccueil.Visibility == Visibility.Visible) MettreAJourAccueil();
            MettreAJourGrillePacks();
            if (C.PageCommu.Visibility == Visibility.Visible) MettreAJourCommu();
            try { MettreAJourBadgeCommu(); } catch { }
            EnvoyerNouveautes();
            derniereVerif = DateTime.MinValue;
            VerifierEnFond();
        }

        // ---------------------------------------------------------------- Page import : installer le fichier choisi
        static void InstallerFichierImport()
        {
            if (fichierMaj == null) return;
            if (string.IsNullOrEmpty(CheminFiveM)) { Alerte("FiveM introuvable", "Indique le dossier FiveM.app dans Paramètres."); return; }
            string nom = Path.GetFileName(fichierMaj), f = fichierMaj;
            if (infosQuantV != null)
            {
                var choix = ChoixQuantVActuel();
                string resume = "Part1 + Part2";
                if (choix.Options.Count > 0) resume += $" + {choix.Options.Count} option{(choix.Options.Count > 1 ? "s" : "")}";
                if (choix.Preset != null) resume += " + preset";
                string enb = EnbPlugins(CheminFiveM) ? " L'ENB de votre pack est conservé." : "";
                if (!Alerte($"Installer « {nom} » ?", $"{resume}. L'ancien ReShade est mis de côté (pas supprimé) et tout reste annulable depuis Paramètres.{enb}", true, "Installer")) return;
                NomOperation = "QuantV";
                Operation(C.BtnInstallerMaj, "Installation…", () =>
                {
                    InstallerQuantV(f, CheminFiveM, choix);
                    Progression(100, "QuantV installé.");
                    ReinitialiserPageImport();
                    if (ReShadeAutorise(CheminFiveM))
                        Alerte("QuantV est installé", "Lancez FiveM pour en profiter. Le menu ReShade s'ouvre avec la touche Début (Home). En cas de souci, annulez depuis Paramètres.");
                    else
                        Alerte("Dernière étape : autoriser ReShade", "Lancez FiveM et appuyez sur F8 au menu principal. Copiez le code à la fin de l'erreur rouge « Blocked load ». Fermez FiveM et ajoutez dans FiveM.app\\CitizenFX.ini, sous [Addons] : ReShade5=ID:VOTRE_CODE acknowledged that ReShade 5.x has a bug that will lead to game crashes");
                });
            }
            else
            {
                if (!Alerte($"Installer « {nom} » ?", "La mise à jour sera installée par-dessus ce qui est en place. Les fichiers remplacés sont sauvegardés.", true, "Installer")) return;
                NomOperation = Path.GetFileNameWithoutExtension(f);
                Operation(C.BtnInstallerMaj, "Installation…", () =>
                {
                    InstallerMiseAJour(f, CheminFiveM);
                    Progression(100, "Mise à jour installée.");
                    ReinitialiserPageImport();
                    Alerte("Mise à jour installée", "Lancez FiveM pour en profiter. En cas de souci, annulez-la depuis Paramètres.");
                });
            }
        }
    }
}
