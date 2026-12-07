using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Threading;
using WinForms = System.Windows.Forms;
using static Sept734.Appli;

namespace Sept734
{
    public static partial class Interface
    {
        // ---------------------------------------------------------------- Installer un pack
        public static void InstallerPackIndex(int index, bool dejaConfirme = false)
        {
            if (index < 0 || index >= Packs.Count) return;
            if (string.IsNullOrEmpty(CheminFiveM)) { Alerte("FiveM introuvable", "Indiquez le dossier FiveM.app dans Paramètres."); return; }
            var p = Packs[index];
            if (!p.B("local") && p.S("lien") == "") { DemanderAccesPack(p); return; }
            var couches = Couches(CheminFiveM);
            string etat = EtatPack(p, couches);
            string taille = p.S("taille") != "" ? $" ({p.S("taille")})" : "";
            bool dejaLa = ArchiveGardee(p) != null;
            if (p.B("local") && !dejaLa) { Alerte("Pack introuvable", "Les fichiers de ce pack ne sont plus sur ce PC. Supprime-le et ajoute-le à nouveau."); return; }

            if (!dejaConfirme)
            {
                if (etat == "ajour")
                {
                    // Déjà installé et à jour : on évite de re-télécharger plusieurs Go pour rien
                    string m = p.B("local") ? "Ce pack est déjà en place. Réinstallez-le seulement s'il ne fonctionne plus correctement."
                        : $"Ce pack est installé et à jour : inutile de le re-télécharger{taille}. Réinstallez-le seulement s'il ne fonctionne plus correctement.";
                    if (!Alerte($"« {p.S("nom")} » est déjà installé", m, true, "Réinstaller quand même")) return;
                }
                string titre, msg, bouton;
                if (etat == "maj")
                {
                    titre = $"Mettre à jour « {p.S("nom")} » ?";
                    msg = $"La nouvelle version{taille} est téléchargée, puis remplace l'ancienne. Votre installation actuelle reste en place jusqu'à la fin du téléchargement.";
                    var quoi = NouveautesDepuis(p, VersionInstallee(p, couches));
                    if (quoi.Count > 0)
                    {
                        // Court dans la fenêtre : 3 versions au plus, une ligne chacune
                        var lignes = quoi.Take(3).Select(e =>
                        {
                            string t = Regex.Replace(e.S("texte").Trim(), @"\s*\r?\n\s*", " ");
                            if (t.Length > 160) t = t.Substring(0, 157) + "...";
                            return e.S("version") != "" ? $"Version {e.S("version")} : {t}" : t;
                        });
                        msg = "Nouveautés :\n" + string.Join("\n", lignes) + "\n\n" + msg;
                    }
                    bouton = "Mettre à jour";
                }
                else
                {
                    titre = $"Installer « {p.S("nom")} » ?";
                    msg = "Installation propre : vos anciens mods, ReShade et ENB seront mis de côté (pas supprimés), puis le pack sera installé. Tout reste restaurable depuis Paramètres.";
                    bouton = "Installer";
                }
                if (dejaLa) msg += p.B("local") ? " Ton pack est sur ce PC : c'est prêt en quelques secondes." : " Ce pack est déjà sur ton PC : pas de téléchargement, c'est prêt en quelques secondes.";
                else
                {
                    long partiel = TelechargementInterrompu(p);
                    if (partiel > 0) msg += $" Le téléchargement reprend là où il s'était arrêté ({FormatTaille(partiel)} déjà téléchargés).";
                }
                if (etat != "ajour" && !Alerte(titre, msg, true, bouton)) return;
            }

            if (!Occupe) { PackEnCours = p; NomOperation = p.S("nom"); }
            var pack = PackEnCours ?? p;
            Operation(C.BtnInstaller, etat == "maj" ? "Mise à jour…" : "Installation…", () =>
            {
                InstallerPack(pack, CheminFiveM, true);
                SignalerTelechargement(pack);
                Progression(100, "Installé. Vous pouvez lancer FiveM.");
                ProposerReglagesPack(pack);
            });
        }

        // Fin d'installation : appliquer les réglages graphiques conçus pour le pack, ou garder ceux du joueur
        static void ProposerReglagesPack(JObj pack)
        {
            string nom = pack.S("nom");
            var r = ReglagesDuPack(pack);
            if (r == null || !File.Exists(FichierReglages))
            {
                Alerte("C'est prêt", $"« {nom} » est installé et à jour. Lance FiveM pour en profiter. En cas de souci, passe par Paramètres.");
                return;
            }
            string msg = $"« {nom} » est installé. Ce pack a ses propres réglages graphiques ({r.Libelle}), pensés pour qu'il rende au mieux. Tu peux les appliquer, ou garder les tiens. Si tu les appliques, les tiens sont sauvegardés : tu peux y revenir depuis Paramètres.";
            if (!Alerte("C'est prêt", msg, true, "Appliquer ceux du pack", "Garder les miens")) return;
            try
            {
                SaveReglagesGraphiques(r.Valeurs);
                Alerte("Réglages appliqués", $"Les réglages de « {nom} » seront pris en compte au prochain lancement de FiveM.");
            }
            catch (Exception ex) { Alerte("Réglages non appliqués", ex.Message); }
        }

        // Pack sans lien : il faut être connecté et membre du serveur Discord pour le télécharger
        static void DemanderAccesPack(JObj pack)
        {
            if (Config.S("serveur") == "") { Alerte("Téléchargement indisponible", "Le lien de ce pack n'est pas disponible pour le moment."); return; }
            var s = Session();
            if (s == null)
            {
                if (Alerte("Gratuit pour les membres", "Mes packs sont gratuits pour les membres du serveur Discord 7734. Connecte-toi avec ton compte Discord pour les télécharger.", true, "Se connecter")) DemarrerConnexion();
                return;
            }
            if (!Membre)
            {
                if (Alerte("Réservé aux membres", $"Mes packs sont réservés aux membres du serveur Discord 7734, et ton compte {s.Nom} n'en fait pas partie.", true, "Revérifier"))
                { DeconnecterDiscord(); MettreAJourListePacks(); DemarrerConnexion(); }
                return;
            }
            if (PackPayantBloque(pack)) { AcheterPack(pack); return; }
            Alerte("Lien pas encore disponible", $"Le lien de « {pack.S("nom")} » n'est pas encore en ligne. Réessaie un peu plus tard.");
        }

        // Pack payant (pas VIP, pas encore débloqué) : payer par le lien, puis « J'ai payé » -> je débloque dans 7734 Studio
        static async void AcheterPack(JObj pack)
        {
            string id = pack.S("id"), nom = pack.S("nom"), prix = PrixPack(pack);
            var s = Session();
            if (PaypalActif) { AcheterAvecPaypal(pack); return; }
            if (DemandesAchat.Contains(id))
            {
                if (!Alerte("Paiement en cours de vérification", $"Ta demande pour « {nom} » est bien arrivée. Je débloque le pack dès que je vois ton paiement : il apparaîtra ici tout seul, prêt à installer.", true, "OK", "Annuler ma demande"))
                    await EnvoyerDemandeAchat(id, false);
                return;
            }
            string lien = Config.S("lien_paiement");
            string promo = TextePromo(pack);
            string debut = (promo != "" ? $"En promo : {promo}. " : "") + $"Ce pack est payant ({prix}). ";
            // Lien d'invitation Discord : le paiement se règle sur mon serveur communauté
            bool viaDiscord = Regex.IsMatch(lien, @"^https://(www\.)?(discord\.gg|discord\.com/invite|discordapp\.com/invite)/", RegexOptions.IgnoreCase);
            if (viaDiscord)
            {
                if (!Alerte($"« {nom} »  ·  {prix}", debut + $"Le paiement se fait sur mon Discord : rejoins-le et ouvre un ticket (ou écris-moi) en donnant ton pseudo ({s?.Nom}) et le pack voulu. Dès que le paiement est reçu, je débloque le pack : il apparaît ici, prêt à installer.", true, "Ouvrir le Discord", "Plus tard"))
                    return;
                OuvrirLien(lien);
                // Demande enregistrée : elle apparaît dans 7734 Studio > Achats pour retrouver le joueur facilement
                await EnvoyerDemandeAchat(id, true);
                return;
            }
            string comment = lien != "" ? $"Paie avec le bouton ci-dessous, en indiquant ton pseudo Discord ({s?.Nom}) dans le message du paiement." : "Contacte-moi sur Discord pour le paiement.";
            if (!Alerte($"« {nom} »  ·  {prix}", debut + $"{comment} Ensuite, clique sur « J'ai payé » : je débloque ton accès dès que je vois le paiement.", true, lien != "" ? "Payer" : "J'ai payé", "Plus tard"))
                return;
            if (lien != "")
            {
                OuvrirLien(lien);
                if (!Alerte("Paiement fait ?", $"Une fois le paiement envoyé, clique sur « J'ai payé ». Je débloque « {nom} » pour ton compte {s?.Nom} dès que je le vois.", true, "J'ai payé", "Pas encore")) return;
            }
            await EnvoyerDemandeAchat(id, true);
        }

        // ---- Paiement PayPal : commande créée par le serveur, payée dans le navigateur, pack débloqué tout seul
        static readonly HashSet<string> paiementsEnCours = new HashSet<string>();

        public static bool PaiementEnCours(JObj pack) => pack != null && paiementsEnCours.Contains(pack.S("id"));

        static async void AcheterAvecPaypal(JObj pack)
        {
            string id = pack.S("id"), nom = pack.S("nom"), prix = PrixPack(pack);
            if (paiementsEnCours.Contains(id)) { Alerte("Paiement en cours", $"Termine le paiement de « {nom} » dans ton navigateur. Le pack se débloque ici tout seul dès que PayPal l'a validé."); return; }
            string promo = TextePromo(pack);
            string msg = (promo != "" ? $"En promo : {promo}. " : "") + $"Paiement sécurisé par PayPal ({prix}). Les membres VIP du serveur Discord 7734 l'ont gratuitement. Ton navigateur s'ouvre sur PayPal ; dès que le paiement est validé, le pack se débloque ici, prêt à installer.";
            if (!Alerte($"Acheter « {nom} »", msg, true, "Payer avec PayPal", "Plus tard")) return;

            ReponseServeur r;
            try { r = await Task.Run(() => RequeteServeur("POST", "/paypal/commande", new JObj { ["pack"] = id })); }
            catch { Alerte("Paiement indisponible", "Le serveur ne répond pas. Réessaie dans un moment."); return; }
            if (r.Statut == 409) { Alerte("Déjà débloqué", "Ce pack est déjà à toi."); VerifierEnFond(); return; }
            if (r.Statut == 401) { DeconnecterDiscord(); MettreAJourListePacks(); Alerte("Reconnexion nécessaire", "Ta session a expiré : reconnecte-toi avec Discord."); return; }
            string commande = r.Donnees?.S("id") ?? "", lien = r.Donnees?.S("lien") ?? "";
            if (r.Statut != 201 || commande == "" || !lien.StartsWith("https://")) { Alerte("Paiement indisponible", r.Statut == 429 ? "Trop d'essais d'un coup : attends quelques minutes." : "PayPal n'a pas pu préparer le paiement. Réessaie dans un moment."); return; }

            paiementsEnCours.Add(id);
            AjouterCommandePaypal(commande, id);
            MettreAJourListePacks();
            OuvrirLien(lien);
            try
            {
                // Vérifie toutes les 4 s pendant 20 min : le serveur encaisse et débloque dès que le joueur a payé
                var fin = DateTime.Now.AddMinutes(20);
                while (DateTime.Now < fin)
                {
                    await Task.Delay(4000);
                    ReponseServeur e;
                    try { e = await Task.Run(() => RequeteServeur("GET", "/paypal/commande?id=" + Uri.EscapeDataString(commande))); }
                    catch { continue; }
                    string statut = e.Donnees?.S("statut") ?? "";
                    if (e.Statut == 200 && statut == "paye")
                    {
                        paiementsEnCours.Remove(id);
                        RetirerCommandePaypal(commande);
                        await Task.Run(() => { try { MettreAJourPacksPerso(); } catch { } });
                        MettreAJourListePacks();
                        Montrer();
                        try { Notifier(new Nouveaute { Cle = "achat:" + id, Titre = "Paiement reçu", Texte = $"« {nom} » est à toi : il est prêt à installer.", Pack = nom }); } catch { }
                        if (Alerte("Paiement reçu, merci !", $"« {nom} » est débloqué.", true, "Installer maintenant", "Plus tard"))
                        {
                            int i = Packs.FindIndex(p => p.S("id") == id);
                            if (i >= 0) { C.ListePacks.SelectedIndex = i; InstallerPackIndex(i); }
                        }
                        return;
                    }
                    if (e.Statut == 200 && statut == "annule") { RetirerCommandePaypal(commande); Alerte("Paiement annulé", $"Le paiement de « {nom} » a été annulé chez PayPal. Rien n'a été payé."); return; }
                    if (e.Statut == 401 || e.Statut == 404) { RetirerCommandePaypal(commande); return; }
                }
                Alerte("Pas encore de paiement", $"Aucun paiement reçu pour « {nom} » pour l'instant. Si tu le valides plus tard sur PayPal, 7734 continue de vérifier en arrière-plan et débloquera le pack tout seul.");
            }
            finally
            {
                paiementsEnCours.Remove(id);
                MettreAJourListePacks();
            }
        }

        static async Task EnvoyerDemandeAchat(string id, bool envoyer)
        {
            ReponseServeur r;
            try { r = await Task.Run(() => envoyer ? RequeteServeur("POST", "/achat", new JObj { ["pack"] = id }) : RequeteServeur("DELETE", "/achat?pack=" + Uri.EscapeDataString(id))); }
            catch { Alerte("Demande non envoyée", "Le serveur ne répond pas. Réessaie dans un moment."); return; }
            switch (r.Statut)
            {
                case 200:
                case 201:
                    if (envoyer) { DemandesAchat.Add(id); Alerte("Demande envoyée", "Merci ! Je vérifie ton paiement et je débloque le pack. Tu seras prévenu ici dès qu'il est prêt."); }
                    else DemandesAchat.Remove(id);
                    break;
                case 401: DeconnecterDiscord(); Alerte("Reconnexion nécessaire", "Ta session a expiré : reconnecte-toi avec Discord."); break;
                case 409: Alerte("Déjà débloqué", "Ce pack est déjà à toi. Il sera prêt à installer dans un instant."); VerifierEnFond(); break;
                case 429: Alerte("Trop de demandes", "Attends quelques minutes avant de réessayer."); break;
                default: Alerte("Demande non envoyée", "Le serveur a refusé la demande. Réessaie dans un moment."); break;
            }
            MettreAJourListePacks();
        }

        // Au lancement : le pack installé a-t-il une nouvelle version en ligne ?
        static void VerifierMajPacks()
        {
            if (string.IsNullOrEmpty(CheminFiveM)) return;
            var couches = Couches(CheminFiveM);
            for (int i = 0; i < Packs.Count; i++)
            {
                var p = Packs[i];
                if (EtatPack(p, couches) != "maj") continue;
                string taille = p.S("taille") != "" ? $" ({p.S("taille")} à télécharger)" : "";
                if (Alerte($"Mise à jour de « {p.S("nom")} »", $"Une nouvelle version du pack {p.S("nom")} est disponible{taille}. Votre installation actuelle reste en place jusqu'à la fin du téléchargement.", true, "Mettre à jour"))
                {
                    C.ListePacks.SelectedIndex = i;
                    InstallerPackIndex(i, true);
                }
                return;   // un seul pack installé à la fois
            }
        }

        // ---------------------------------------------------------------- Mise à jour de l'application (GitHub Releases)
        static async Task VerifierMiseAJourApp()
        {
            string depot = Config.S("depot_github");
            MiseAJour maj = null;
            try { maj = await Task.Run(() => MiseAJourDisponible(depot, VersionApp)); } catch { }
            if (maj == null) return;
            string notes = string.Join("\n", Regex.Split(maj.Notes ?? "", "\r?\n").Where(l => l.Trim() != "").Take(4));
            string msg = $"La version {maj.Version} est disponible (vous avez la {VersionApp}). L'application se met à jour puis se relance toute seule.";
            if (notes != "") msg += "\n\n" + notes;
            Montrer();
            if (!Alerte("Mise à jour disponible", msg, true, "Mettre à jour")) return;
            string setup = Path.Combine(Temp, $"7734-Setup-{maj.Version}.exe");
            bool prete = false;
            NomOperation = "Mise à jour de 7734";
            Operation(null, "Téléchargement…", () =>
            {
                Journal($"Téléchargement de la version {maj.Version}…");
                ReceiveFichier(maj.Url, setup, "Téléchargement de la mise à jour");
                prete = true;
            });
            if (prete)
            {
                // Le setup attend la fermeture de 7734, installe en silence et relance l'application
                Process.Start(new ProcessStartInfo(setup, "/silent") { UseShellExecute = true });
                Occupe = false;
                Quitter();
            }
        }

        // ---------------------------------------------------------------- Tutoriel (premier lancement)
        sealed class EtapeTuto { public string Cible, Titre, Texte; public bool Logo; }
        static readonly EtapeTuto[] EtapesTuto =
        {
            new EtapeTuto { Logo = true, Titre = "Bienvenue sur 7734", Texte = "Installez mes packs graphiques FiveM en un clic, sans toucher à un seul fichier. Ce petit tour vous montre l'essentiel en moins d'une minute." },
            new EtapeTuto { Cible = "packs", Titre = "Choisissez un pack", Texte = "Cliquez sur un pack pour voir son aperçu, sa taille et ce qu'il contient." },
            new EtapeTuto { Cible = "installer", Titre = "Installez-le en un clic", Texte = "L'application télécharge le pack et place chaque fichier au bon endroit (FiveM et GTA V). Pensez juste à fermer FiveM avant d'installer." },
            new EtapeTuto { Cible = "outil:PagePacksLocaux", Titre = "Vos propres packs", Texte = "Ajoutez vos packs à vous (mods, plugins, ENB, citizen) : ils sont gardés dans l'appli et s'installent comme les miens, en un clic." },
            new EtapeTuto { Cible = "outil:PageCommu", Titre = "Packs customs", Texte = "Les packs customs : les vôtres et ceux faits pour les autres joueurs. Vous pouvez aussi y commander le vôtre." },
            new EtapeTuto { Cible = "outil:PageParametres", Titre = "Un souci ? Paramètres", Texte = "Passez en vanilla, installez une nouvelle version de QuantV, revenez à n'importe quel point de restauration ou videz le cache de FiveM." },
            new EtapeTuto { Logo = true, Titre = "C'est parti !", Texte = "Choisissez votre pack et cliquez sur Installer. 7734 reste dans la zone de notification (à côté de l'horloge) : un clic sur son icône le rouvre." },
        };
        static List<EtapeTuto> etapesActives;
        static int etapeTuto;
        static string placementTuto;
        static DispatcherTimer suiviTuto;

        static List<FrameworkElement> ElementsCible(string cible)
        {
            if (cible == "packs") return new List<FrameworkElement> { C.ListePacks };
            if (cible == "installer") return new List<FrameworkElement> { C.BtnInstaller };
            if (cible != null && cible.StartsWith("outil:"))
            {
                int n = Outils.FindIndex(o => o.Page == cible.Substring(6));
                if (n >= 0 && C.ListeOutils.ItemContainerGenerator.ContainerFromIndex(n) is FrameworkElement el) return new List<FrameworkElement> { el };
            }
            return new List<FrameworkElement>();
        }

        public static void DemarrerTuto()
        {
            // Les étapes sur la page d'un pack ont besoin qu'un pack soit affiché
            if (Packs.Count > 0 && (C.PagePack.Visibility != Visibility.Visible || C.ListePacks.SelectedIndex < 0)) C.ListePacks.SelectedIndex = 0;
            Fenetre.UpdateLayout();
            etapesActives = EtapesTuto.Where(e => !((e.Cible == "packs" || e.Cible == "installer") && Packs.Count == 0)).ToList();
            etapeTuto = 0;
            C.Tuto.Visibility = Visibility.Visible;
            MontrerEtapeTuto(0);
        }

        static void ArreterTuto()
        {
            C.Tuto.Visibility = Visibility.Collapsed;
            try { SetParametre("tuto_vu", true); } catch { }
        }

        static void MontrerEtapeTuto(int index)
        {
            int n = etapesActives.Count;
            var e = etapesActives[index];
            etapeTuto = index;
            C.TutoLogo.Visibility = e.Logo ? Visibility.Visible : Visibility.Collapsed;
            C.TutoEtape.Visibility = e.Logo ? Visibility.Collapsed : Visibility.Visible;
            C.TutoEtape.Text = $"ÉTAPE {index} SUR {n - 2}";
            C.TutoTitre.Text = e.Titre;
            C.TutoTexte.Text = e.Texte;
            C.TutoPrecedent.Visibility = index > 0 ? Visibility.Visible : Visibility.Collapsed;
            C.TutoPasser.Visibility = index < n - 1 ? Visibility.Visible : Visibility.Collapsed;
            C.TutoSuivant.Content = index == 0 ? "Commencer le tour" : index == n - 1 ? "Terminer" : "Suivant";
            // Capsule d'avancement (animée d'une étape à l'autre)
            C.TutoCarte.UpdateLayout();
            double cible = C.TutoPiste.ActualWidth * (index + 1) / Math.Max(1, n);
            C.TutoRemplissage.BeginAnimation(FrameworkElement.WidthProperty, new DoubleAnimation(cible, TimeSpan.FromMilliseconds(320)) { EasingFunction = new CubicEase() });
            C.TutoCarte.BeginAnimation(UIElement.OpacityProperty, new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(220)));
            placementTuto = "";
            PlacerTuto();
            // La zone éclairée suit l'élément visé même s'il bouge
            if (suiviTuto == null)
            {
                suiviTuto = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(33) };
                suiviTuto.Tick += (s, ev) =>
                {
                    if (C.Tuto.Visibility != Visibility.Visible) { suiviTuto.Stop(); return; }
                    try { PlacerTuto(); } catch { }
                };
            }
            suiviTuto.Start();
        }

        static void PlacerTuto()
        {
            var e = etapesActives[etapeTuto];
            var racine = C.Racine;
            double w = racine.ActualWidth, h = racine.ActualHeight, cw = C.TutoCarte.ActualWidth, ch = C.TutoCarte.ActualHeight;
            var exterieur = new RectangleGeometry(new Rect(0, 0, w, h));
            var elements = ElementsCible(e.Cible).Where(x => x != null && x.IsVisible).ToList();
            string empreinte = $"{w}|{h}|{cw}|{ch}|" + string.Join(";", elements.Select(el =>
            {
                var p = el.TransformToAncestor(racine).Transform(new Point(0, 0));
                return $"{p.X:0}/{p.Y:0}/{el.ActualWidth:0}/{el.ActualHeight:0}";
            }));
            if (empreinte == placementTuto) return;
            placementTuto = empreinte;
            double gauche, haut;
            if (elements.Count > 0)
            {
                double x1 = double.MaxValue, y1 = double.MaxValue, x2 = 0, y2 = 0;
                foreach (var el in elements)
                {
                    var p = el.TransformToAncestor(racine).Transform(new Point(0, 0));
                    x1 = Math.Min(x1, p.X); y1 = Math.Min(y1, p.Y);
                    x2 = Math.Max(x2, p.X + el.ActualWidth); y2 = Math.Max(y2, p.Y + el.ActualHeight);
                }
                const double m = 6;
                var zone = new Rect(x1 - m, y1 - m, x2 - x1 + 2 * m, y2 - y1 + 2 * m);
                C.TutoMasque.Data = new CombinedGeometry(GeometryCombineMode.Exclude, exterieur, new RectangleGeometry(zone, 10, 10));
                C.TutoHalo.Margin = new Thickness(zone.X, zone.Y, 0, 0);
                C.TutoHalo.Width = zone.Width; C.TutoHalo.Height = zone.Height;
                C.TutoHalo.Visibility = Visibility.Visible;
                // Carte : à droite pour la barre latérale, sinon au-dessus ou en dessous
                if (zone.X < 270 && zone.Right + 18 + cw <= w - 16)
                {
                    gauche = zone.Right + 18;
                    haut = Math.Max(16, Math.Min(zone.Y + zone.Height / 2 - ch / 2, h - ch - 16));
                }
                else
                {
                    gauche = Math.Max(286, Math.Min(zone.Right - cw, w - cw - 16));
                    haut = zone.Bottom + 14 + ch <= h - 16 ? zone.Bottom + 14 : Math.Max(16, zone.Y - ch - 14);
                }
            }
            else
            {
                C.TutoMasque.Data = exterieur;
                C.TutoHalo.Visibility = Visibility.Collapsed;
                gauche = (w - cw) / 2; haut = (h - ch) / 2;
            }
            C.TutoCarte.Margin = new Thickness(gauche, haut, 0, 0);
        }

        // ---------------------------------------------------------------- Taille de la fenêtre : fixe, calée sur l'écran
        // Interface dessinée pour 1600 x 960, agrandie d'un bloc : 1080p -> 1600 x 960, 1440p -> 2133 x 1280, 4K -> 3200 x 1920
        const double LargeurRef = 1600, HauteurRef = 960;
        sealed class FormatEcran { public string Nom; public double Reel, Echelle, Dpi; public WinForms.Screen Ecran; }

        static FormatEcran FormatDeLEcran()
        {
            var ecran = WinForms.Screen.FromPoint(WinForms.Cursor.Position);
            double dpi = WinForms.Screen.PrimaryScreen.Bounds.Height / SystemParameters.PrimaryScreenHeight;
            if (dpi <= 0) dpi = 1;
            int hEcran = ecran.Bounds.Height;
            string nom; double hauteur;
            if (hEcran >= 2160) { nom = "4K"; hauteur = 1920; }
            else if (hEcran >= 1440) { nom = "1440p"; hauteur = 1280; }
            else if (hEcran >= 1080) { nom = "1080p"; hauteur = 960; }
            else { nom = "Petit écran"; hauteur = 960; }
            double reel = hauteur / HauteurRef;
            // Écran plus petit que prévu (portable 768p, barre des tâches épaisse) : on réduit pour tout faire tenir
            var wa = ecran.WorkingArea;
            reel = Math.Min(reel, Math.Min(wa.Height / HauteurRef, wa.Width / LargeurRef));
            return new FormatEcran { Nom = nom, Reel = reel, Echelle = reel / dpi, Dpi = dpi, Ecran = ecran };
        }

        static void DefinirTailleFenetre(FormatEcran f)
        {
            double e = f.Echelle;
            C.Cadre.LayoutTransform = new ScaleTransform(e, e);
            Fenetre.Width = LargeurRef * e;
            Fenetre.Height = HauteurRef * e;
            var wa = f.Ecran.WorkingArea; double d = f.Dpi;
            Fenetre.Left = wa.Left / d + (wa.Width / d - Fenetre.Width) / 2;
            Fenetre.Top = Math.Max(wa.Top / d, wa.Top / d + (wa.Height / d - Fenetre.Height) / 2);
        }

        // ---------------------------------------------------------------- Écran d'accueil (premier lancement)
        static string etapeBienvenue;
        static ImageBrush logoBienvenue;

        static string EtapeAccueil()
        {
            if (Config.S("serveur") != "" && Session() == null) return "discord";
            var p = Parametres();
            if (!(p != null && p.B("dossiers_ok")) || string.IsNullOrEmpty(CheminFiveM) || TrouverCheminGta(CheminFiveM) == null) return "dossiers";
            return null;
        }

        static void EtatDossier(TextBlock icone, TextBlock texte, string chemin, string absent)
        {
            if (!string.IsNullOrEmpty(chemin)) { icone.Text = ""; icone.Foreground = Pinceau("#30D158"); texte.Text = chemin; }
            else { icone.Text = ""; icone.Foreground = Pinceau("#FF9F0A"); texte.Text = absent; }
        }

        static void MontrerBienvenue(string etape)
        {
            etapeBienvenue = etape;
            C.Bienvenue.Visibility = Visibility.Visible;
            if (logoBienvenue == null) logoBienvenue = NouvelleImage(FichierLogo, 200);
            if (logoBienvenue != null) C.BienvenueLogo.Background = logoBienvenue;
            bool avecDiscord = Config.S("serveur") != "";
            if (etape == "discord")
            {
                C.BienvenueEtape.Text = "ÉTAPE 1 SUR 2";
                C.BienvenueTitre.Text = "Bienvenue sur 7734";
                C.BienvenueTexte.Text = "Connecte-toi avec ton compte Discord pour accéder à mes packs graphiques FiveM. Ils sont gratuits pour les membres du serveur Discord 7734.";
                C.EtapeDiscord.Visibility = Visibility.Visible; C.EtapeDossiers.Visibility = Visibility.Collapsed;
                if (AttenteDiscord != null)
                {
                    C.TxtBtnBienvenue.Text = "Annuler";
                    C.TxtBienvenueStatut.Text = "Termine la connexion dans ton navigateur, puis reviens ici.";
                }
                else
                {
                    C.TxtBtnBienvenue.Text = "Se connecter avec Discord";
                    C.TxtBienvenueStatut.Text = "Ton navigateur va s'ouvrir sur Discord. 7734 ne voit que ton pseudo, ta photo et ton appartenance au serveur.";
                }
                return;
            }
            var s = Session();
            C.BienvenueEtape.Text = avecDiscord ? "ÉTAPE 2 SUR 2" : "PREMIER LANCEMENT";
            C.BienvenueTitre.Text = s != null && s.Nom != "" ? $"Salut {s.Nom} !" : "Tes dossiers de jeu";
            C.BienvenueTexte.Text = "7734 a cherché FiveM et GTA V sur ton PC. Vérifie les dossiers, ou choisis-les toi-même s'ils sont introuvables.";
            C.EtapeDiscord.Visibility = Visibility.Collapsed; C.EtapeDossiers.Visibility = Visibility.Visible;
            string gta = TrouverCheminGta(CheminFiveM);
            EtatDossier(C.TxtEtatFiveM, C.TxtBienvenueFiveM, CheminFiveM, "Introuvable : choisis le dossier FiveM.app");
            EtatDossier(C.TxtEtatGta, C.TxtBienvenueGta, gta, "Introuvable : choisis le dossier qui contient GTA5.exe");
            C.BtnBienvenueContinuer.IsEnabled = !string.IsNullOrEmpty(CheminFiveM) && gta != null;
        }

        static string ChoisirDossier(string description, string depart)
        {
            using (var dlg = new WinForms.FolderBrowserDialog { Description = description, ShowNewFolderButton = false })
            {
                if (!string.IsNullOrEmpty(depart) && Directory.Exists(depart)) dlg.SelectedPath = depart;
                return dlg.ShowDialog() == WinForms.DialogResult.OK ? dlg.SelectedPath : null;
            }
        }

        static void ChoisirDossierFiveM()
        {
            string d = ChoisirDossier("Sélectionnez le dossier FiveM.app (clic droit sur FiveM > Ouvrir l'emplacement du fichier)", CheminFiveM);
            if (d == null) return;
            string p = ResoudreCheminFiveM(d);
            if (p != null) { CheminFiveM = p; SetParametre("chemin_fivem", p); MettreAJourInstalle(); MettreAJourEtatsPacks(); }
            else Alerte("Dossier invalide", "Ce dossier ne ressemble pas à FiveM.app (il ne contient pas de dossier « citizen »).");
        }

        static void ChoisirDossierGta()
        {
            string d = ChoisirDossier("Sélectionnez le dossier de GTA V (celui qui contient GTA5.exe)", TrouverCheminGta(CheminFiveM));
            if (d == null) return;
            string p = ResoudreCheminGta(d);
            if (p != null) { SetParametre("chemin_gta", p); MettreAJourInstalle(); }
            else Alerte("Dossier invalide", "Ce dossier ne contient pas GTA5.exe. Choisis le dossier d'installation de GTA V.");
        }
    }
}
