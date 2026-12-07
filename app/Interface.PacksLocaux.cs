using System;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using static Sept734.Appli;

namespace Sept734
{
    // Page « Tes propres packs » : le joueur montre ses dossiers (mods, plugins, ENB, citizen),
    // l'appli les garde sur ce PC et les installe comme mes packs (couche restaurable).
    public static partial class Interface
    {
        static readonly SourcesPackLocal sources = new SourcesPackLocal();

        static void PreparerPacksLocaux()
        {
            void Brancher(Button choisir, Button retirer, string quoi, string description, Action<string> definir, Func<string> lire)
            {
                choisir.Click += (s, e) =>
                {
                    string d = ChoisirDossier(description, lire());
                    if (d == null) return;
                    if (quoi == "enb" && !DossierEnbValable(d))
                    {
                        Alerte("Pas d'ENB dans ce dossier", "Choisis le dossier où se trouvent les fichiers de ton ENB (d3d11.dll, enbseries.ini, enblocal.ini...).");
                        return;
                    }
                    definir(quoi == "enb" ? d : DossierAttendu(d, quoi));
                    AfficherSourcesPackLocal();
                };
                retirer.Click += (s, e) => { definir(null); AfficherSourcesPackLocal(); };
            }
            Brancher(C.BtnSrcMods, C.BtnSansMods, "mods", "Choisis le dossier « mods » de ton pack", v => sources.Mods = v, () => sources.Mods);
            Brancher(C.BtnSrcPlugins, C.BtnSansPlugins, "plugins", "Choisis le dossier « plugins » de ton pack", v => sources.Plugins = v, () => sources.Plugins);
            Brancher(C.BtnSrcEnb, C.BtnSansEnb, "enb", "Choisis le dossier qui contient ton ENB (d3d11.dll, enbseries.ini...)", v => sources.Enb = v, () => sources.Enb);
            Brancher(C.BtnSrcCitizen, C.BtnSansCitizen, "citizen", "Choisis le dossier « citizen » de ton pack", v => sources.Citizen = v, () => sources.Citizen);
            C.TxtNomPackLocal.TextChanged += (s, e) => AfficherSourcesPackLocal();
            C.BtnAjouterPackLocal.Click += (s, e) => AjouterPackLocal();
            AfficherSourcesPackLocal();
        }

        static void AfficherSourcesPackLocal()
        {
            void Ligne(TextBlock t, Button choisir, Button retirer, string chemin, string vide)
            {
                bool ok = !string.IsNullOrEmpty(chemin);
                t.Text = ok ? chemin : vide;
                choisir.Content = ok ? "Changer…" : "Choisir…";
                retirer.Visibility = ok ? Visibility.Visible : Visibility.Collapsed;
            }
            Ligne(C.TxtSrcMods, C.BtnSrcMods, C.BtnSansMods, sources.Mods, "Pas de mods");
            Ligne(C.TxtSrcPlugins, C.BtnSrcPlugins, C.BtnSansPlugins, sources.Plugins, "Pas de plugins");
            Ligne(C.TxtSrcEnb, C.BtnSrcEnb, C.BtnSansEnb, sources.Enb, "Pas d'ENB");
            Ligne(C.TxtSrcCitizen, C.BtnSrcCitizen, C.BtnSansCitizen, sources.Citizen, "Pas de citizen");
            bool unDossier = new[] { sources.Mods, sources.Plugins, sources.Enb, sources.Citizen }.Any(x => !string.IsNullOrEmpty(x));
            bool nom = C.TxtNomPackLocal.Text.Trim() != "";
            C.BtnAjouterPackLocal.IsEnabled = unDossier && nom;
            C.TxtInfoPackLocal.Text = !nom ? "Donne un nom à ton pack." : !unDossier ? "Choisis au moins un dossier." : "Les fichiers sont copiés dans l'appli : ça peut prendre quelques minutes pour un gros pack.";
        }

        static void AjouterPackLocal()
        {
            string nom = C.TxtNomPackLocal.Text.Trim();
            if (PacksLocaux().Any(p => p.S("nom").Equals(nom, StringComparison.OrdinalIgnoreCase)))
            {
                Alerte("Nom déjà pris", "Tu as déjà un pack avec ce nom. Choisis-en un autre.");
                return;
            }
            sources.Nom = nom;
            var copie = new SourcesPackLocal { Nom = nom, Mods = sources.Mods, Plugins = sources.Plugins, Enb = sources.Enb, Citizen = sources.Citizen };
            JObj cree = null;
            NomOperation = nom;
            Operation(C.BtnAjouterPackLocal, "Enregistrement…", () => { cree = CreerPackLocal(copie); });
            if (cree == null) return;
            sources.Mods = sources.Plugins = sources.Enb = sources.Citizen = null;
            C.TxtNomPackLocal.Text = "";
            AfficherSourcesPackLocal();
            MettreAJourListePacks();
            MettreAJourPacksLocaux();
            if (Alerte("Pack ajouté", $"« {nom} » est gardé dans l'appli. Tu peux l'installer maintenant, ou plus tard depuis cette page.", true, "Installer maintenant", "Plus tard"))
            {
                int i = Packs.FindIndex(p => p.S("id") == cree.S("id"));
                if (i >= 0) { C.ListePacks.SelectedIndex = i; InstallerPackIndex(i, true); }
            }
        }

        public static void MettreAJourPacksLocaux()
        {
            var liste = C.ListePacksLocaux;
            if (liste == null) return;
            liste.Children.Clear();
            var couches = Couches(CheminFiveM);
            for (int i = 0; i < Packs.Count; i++)
            {
                var p = Packs[i];
                if (!p.B("local")) continue;
                bool installe = EtatPack(p, couches) == "ajour";
                string contenu = string.Join(" + ", p.A("elements").Select(Json.Texte));
                var bloc = new StackPanel { Margin = new Thickness(0, 0, 12, 16) };
                var carte = NouvelleCartePack(p, $"TON PACK  ·  {(installe ? "Installé  ✓" : contenu)}", i, "#5BE584");
                carte.Margin = new Thickness(0);
                bloc.Children.Add(carte);
                var actions = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(-6, 6, 0, 0) };
                var b1 = new Button { Style = RessourceXaml<Style>("Lien"), Content = installe ? "Réinstaller" : "Installer", Tag = i };
                b1.Click += (s, e) => { int k = (int)((Button)s).Tag; C.ListePacks.SelectedIndex = k; InstallerPackIndex(k); };
                var b2 = new Button { Style = RessourceXaml<Style>("Lien"), Content = "Supprimer", Foreground = Pinceau("#FF453A"), Tag = p };
                b2.Click += (s, e) => SupprimerPackLocalUi((JObj)((Button)s).Tag);
                actions.Children.Add(b1); actions.Children.Add(b2);
                bloc.Children.Add(actions);
                liste.Children.Add(bloc);
            }
            C.TxtAucunPackLocal.Visibility = liste.Children.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
        }

        static void SupprimerPackLocalUi(JObj pack)
        {
            if (Occupe) { Alerte("Une opération est en cours", $"Attends la fin de « {NomOperation} »."); return; }
            bool enPlace = EtatPack(pack, Couches(CheminFiveM)) == "ajour";
            string msg = $"Les fichiers de « {pack.S("nom")} » gardés dans l'appli seront supprimés ({pack.S("taille")}). Tes dossiers d'origine ne sont pas touchés."
                + (enPlace ? " Le pack reste installé dans ton jeu : « Annuler » dans Paramètres le retire." : "");
            if (!Alerte("Supprimer ce pack ?", msg, true, "Supprimer")) return;
            try { SupprimerPackLocal(pack); }
            catch (Exception ex) { Alerte("Suppression impossible", ex.Message); return; }
            IndexPack = -1;
            MettreAJourListePacks();
            MettreAJourPacksLocaux();
        }
    }
}
