<p align="center">
  <img src="logo.png" width="120" alt="7734">
</p>

<h1 align="center">7734 · Packs graphiques FiveM</h1>

<p align="center">
  Installez nos packs graphiques FiveM en un clic, sans toucher à un seul fichier.<br>
  <a href="https://github.com/CR43K3L/7734-packs-fivem/releases/latest"><b>⬇ Télécharger 7734 pour Windows</b></a>
</p>

<p align="center">
  <img src="docs/app.png" width="760" alt="L'application 7734">
</p>

## Installation

1. Téléchargez **`7734.Setup.exe`** depuis la [dernière version](https://github.com/CR43K3L/7734-packs-fivem/releases/latest).
2. Lancez-le et cliquez sur **Installer**. Aucun droit administrateur n'est nécessaire.
3. Ouvrez **7734** depuis le Bureau ou le menu Démarrer et acceptez la demande d'autorisation de Windows : l'application s'ouvre en mode administrateur, car les packs modifient le dossier de GTA V. Un petit tutoriel vous guide au premier lancement.

> Windows peut afficher « Windows a protégé votre ordinateur » au premier lancement, car l'application n'est pas signée.
> Cliquez sur **Informations complémentaires**, puis **Exécuter quand même**.

L'application se met à jour toute seule : quand une nouvelle version sort, elle vous le propose au démarrage.

## Ce que fait l'application

- **Packs en un clic** : California, Las Vegas, New York, Miami et Opti. Chaque fichier est placé au bon endroit (FiveM et dossier de GTA V).
- **Installation propre** : vos anciens mods, ReShade et ENB sont mis de côté (jamais supprimés) pour éviter les mélanges.
- **QuantV update** : glissez le zip QuantV, l'application suit la procédure officielle (Part1, Part2 selon votre carte graphique détectée, options, presets).
- **Paramètres graphiques** : préréglages Performance à Ultra et réglages détaillés de FiveM.
- **Nettoyage du cache** FiveM, sans toucher aux fichiers du jeu.
- **Sauvegardes** : chaque installation est annulable, et « Tout restaurer » remet votre installation d'avant.

<p align="center">
  <img src="docs/quantv.png" width="49%" alt="QuantV update">
  <img src="docs/parametres.png" width="49%" alt="Paramètres graphiques">
</p>
<p align="center">
  <img src="docs/tutoriel.png" width="49%" alt="Tutoriel">
  <img src="docs/setup.png" width="35%" alt="Programme d'installation">
</p>

---

## Pour l'équipe 7734 : publier une mise à jour

Prérequis : Windows, [GitHub CLI](https://cli.github.com/) connecté (`gh auth login`).

**Le plus simple : 7734 Studio.** Lancez `Studio.ps1` (raccourci « 7734 Studio ») pour modifier les liens des packs, ajouter un pack et ses images (couverture, avant / après), écrire des actualités, lancer un sondage Google Forms, puis cliquer sur **Publier**. Les scripts ci-dessous font la même chose en ligne de commande.

**Changer la liste des packs** (lien Drive, description, nouveau pack) : modifiez `packs.json`, puis

```powershell
.\Publier-MiseAJour.ps1 -PacksSeulement
```

Les applications déjà installées lisent `packs.json` sur GitHub au démarrage : pas besoin de nouvelle version.
Pour l'image d'un nouveau pack, ajoutez-la dans `images/` et indiquez dans `packs.json` son adresse complète :
`https://raw.githubusercontent.com/CR43K3L/7734-packs-fivem/main/images/mon-pack.png`.

**Nouvelle version de l'application** (nouvelles fonctions, corrections) :

```powershell
.\Publier-MiseAJour.ps1 -Version 1.0.1 -Notes "Ce qui change dans cette version"
```

Le script construit `7734 Setup.exe`, publie le code et crée la version sur GitHub. Les joueurs reçoivent la mise à jour au prochain lancement.

### Organisation du projet

| Fichier | Rôle |
|---|---|
| `Installateur.ps1` | L'application (interface WPF et moteur d'installation) |
| `packs.json` | Liste des packs, liens Google Drive, couleur, dépôt GitHub |
| `source/Setup.ps1` | Le programme d'installation / désinstallation |
| `source/Lanceur.cs`, `source/SetupLanceur.cs` | Les `.exe` qui lancent l'application et l'installation |
| `Construire-App.ps1` | Construit `sortie/7734.exe` et `sortie/7734 Setup.exe` |
| `version.txt` | Numéro de version de l'application |
