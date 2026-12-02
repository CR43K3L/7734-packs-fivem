# Serveur 7734 : mise en place (une seule fois, environ 15 minutes)

Un petit serveur gratuit (Cloudflare Workers) gère la connexion Discord dans l'appli :

- **Mes packs** : le catalogue (noms, images, descriptions) reste visible par tous dans l'appli, mais les liens
  Google Drive sont sur le serveur et ne sont donnés qu'aux **membres de ton serveur Discord**. Gratuit pour eux.
- **Packs perso** : jamais dans `packs.json`, donnés seulement aux comptes Discord autorisés.
- L'appartenance au serveur Discord est revérifiée toutes les 12 h : un membre parti ou banni perd l'accès.

Tant que l'adresse du serveur n'est pas renseignée dans 7734 Studio, l'appli fonctionne comme avant (sans connexion).

## 1. Préparer deux clés secrètes

Dans PowerShell, lance deux fois cette commande (générateur aléatoire sécurisé de Windows) et garde les deux résultats :

```powershell
$b = New-Object byte[] 32; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b); -join ($b | ForEach-Object { $_.ToString('x2') })
```

- la première sera `CLE_SESSION` (signe et chiffre les connexions des joueurs) ;
- la deuxième sera `CLE_ADMIN` (le mot de passe de 7734 Studio).

Ne les publie jamais (pas sur GitHub, pas sur Discord).

## 2. Créer le serveur sur Cloudflare

1. Crée un compte gratuit sur https://dash.cloudflare.com
2. **Compute** > **Workers & Pages** > **Create application** > **Start with Hello World!** > **Get started**.
3. Nomme-le `7734-packs`, puis **Deploy**.
4. **Edit code** : efface tout, colle le contenu du fichier `serveur/worker.js` de ce dossier, puis **Deploy**.
5. Note l'adresse du Worker, du type `https://7734-packs.ton-nom.workers.dev`.

## 3. Créer le stockage (KV)

1. **Storage & databases** > **Workers KV** : crée un espace nommé `7734-packs`.
2. Retourne sur le Worker `7734-packs` > onglet **Bindings** > **Add binding** > **KV namespace**.
3. **Variable name** : `PACKS` (en majuscules, exactement), choisis l'espace `7734-packs`, puis **Add binding**.

## 4. Créer l'application Discord

1. Va sur https://discord.com/developers/applications > **New Application**, nomme-la `7734`.
2. Onglet **OAuth2** :
   - copie le **Client ID** ;
   - **Reset Secret** puis copie le **Client Secret** (il ne s'affiche qu'une fois) ;
   - **Redirects** > **Add Redirect** : `https://7734-packs.ton-nom.workers.dev/retour`
     (ton adresse de l'étape 2, suivie de `/retour`), puis **Save Changes**.

## 5. L'identifiant de ton serveur Discord

1. Dans Discord : **Paramètres utilisateur** > **Avancés** > active **Mode développeur**.
2. Clic droit sur l'icône de ton serveur 7734 > **Copier l'identifiant du serveur**.

## 6. Donner les réglages au serveur

Sur le Worker `7734-packs` > **Settings** > **Variables and Secrets** > **Add** :

| Nom | Type | Valeur |
|---|---|---|
| `DISCORD_CLIENT_ID` | Text | le Client ID Discord |
| `DISCORD_SERVEUR_ID` | Text | l'identifiant de ton serveur Discord (étape 5) |
| `DISCORD_CLIENT_SECRET` | Secret | le Client Secret Discord |
| `CLE_SESSION` | Secret | la première clé de l'étape 1 |
| `CLE_ADMIN` | Secret | la deuxième clé de l'étape 1 |

Puis **Deploy**.

Vérification : ouvre l'adresse du Worker dans ton navigateur, tu dois voir `{"service":"7734 packs perso","ok":true}`.

## 7. Brancher 7734 Studio et migrer les liens

1. 7734 Studio > **Réglages** > **Packs perso** :
   - **Adresse du serveur** : l'adresse de l'étape 2 ;
   - **Clé admin** : la deuxième clé (`CLE_ADMIN`), gardée chiffrée sur ce PC uniquement.
2. **Tester** : doit afficher « Serveur joignable et clé admin acceptée ».
3. **Publier** : les liens de tes packs partent sur le serveur et disparaissent de `packs.json`.
   Une copie privée des liens reste sur ton PC (`%APPDATA%\7734Studio\liens.json`).
4. Publier ensuite une version de l'appli qui sait se connecter (1.2.6 ou plus) : les joueurs en version plus
   ancienne verront la mise à jour proposée au lancement.

**Important :** les anciens liens restent lisibles dans l'historique GitHub et dans les anciennes versions de l'appli.
Pour qu'ils ne servent plus, remets tes packs en ligne sur Google Drive (nouveaux fichiers, donc nouveaux liens),
colle les nouveaux liens dans 7734 Studio, puis supprime ou rends privés les anciens fichiers sur Drive.

## 8. Recevoir les commandes de packs perso (facultatif)

Dans l'appli, Communauté > **Commander un pack perso** envoie la demande dans un salon de ton Discord.

1. Discord : crée un salon privé (ex. `#commandes`), puis **Modifier le salon** > **Intégrations** > **Webhooks** >
   **Nouveau webhook** > **Copier l'URL du webhook**.
2. Cloudflare : Worker `7734-packs` > **Settings** > **Variables and Secrets** > **Add** :
   `DISCORD_WEBHOOK_COMMANDES`, type **Secret**, valeur = l'URL copiée. Puis **Deploy**.

Chaque demande arrive avec le pseudo du joueur, son identifiant (à coller dans 7734 Studio pour lui attribuer le pack),
le nom du pack, le style, la priorité FPS et son message. Une demande par compte toutes les 30 minutes au maximum.
Sans ce réglage, l'appli affiche « Commandes fermées ».

## Utilisation au quotidien

**Mes packs :** comme avant dans 7734 Studio (lien Google Drive, image, etc.), puis **Publier**.
Dans l'appli, un joueur clique sur Installer : s'il n'est pas connecté ou pas membre du serveur, l'appli lui explique
quoi faire : se connecter avec Discord. Un compte qui n'est pas membre du serveur voit simplement que c'est réservé aux membres (aucune invitation proposée).

**Préparer un pack à l'avance :** dans 7734 Studio, carte **Sortie** du pack :

- **Brouillon** : caché aux joueurs tant que tu ne le passes pas sur **Maintenant** (puis **Publier**).
- **Programmé** : choisis la date et l'heure, puis **Publier** tout de suite. Le pack (et une actualité programmée
  de la même façon) apparaît tout seul dans l'appli à l'heure dite, avec une notification.
  **Le mettre à la une à sa sortie** en fait aussi le pack du mois à ce moment-là.
- Le serveur ne donne le lien Google Drive qu'à partir de la date de sortie (même pour un pack perso programmé).
  Ça demande la version de `worker.js` qui gère les sorties : recolle-la dans Cloudflare (**Edit code**, puis **Deploy**).
- Le nom, l'image et la description d'un pack programmé restent lisibles dans `packs.json` sur GitHub avant sa
  sortie : n'y mets rien que tu veux garder secret jusqu'au jour J.

**Packs perso :**

1. La personne se connecte dans 7734 (carte en bas à gauche) puis clique sur **Copier mon ID Discord** et te l'envoie.
2. Dans 7734 Studio > **Packs** > **+ Ajouter** : active **Pack perso (privé)**, colle son identifiant, remplis le pack
   comme d'habitude, puis **Publier**. Plusieurs personnes : identifiants séparés par des virgules.
3. Au prochain lancement, la personne voit son pack avec la pastille **PERSO** et l'installe
   (même si elle n'est pas membre du serveur Discord).

**Rendre un pack perso gratuit pour les membres** (avec l'accord de la personne) : coupe l'interrupteur
**Pack perso**, confirme, puis **Publier**. Il rejoint ton catalogue, avec les mêmes règles que tes packs.

## Ce qui est protégé, et ce qui ne l'est pas

- Les liens Google Drive ne sont envoyés qu'aux membres du serveur (mes packs) ou aux comptes autorisés (packs perso).
- Le secret Discord, la clé de session et la clé admin restent chez Cloudflare (et la clé admin, chiffrée, sur ton PC).
- Un membre peut quand même repartager un lien Drive à quelqu'un d'autre : c'est une question de confiance.
- Les images (couvertures, galeries) sont dans `images/` sur GitHub, donc visibles publiquement.
- Plan gratuit Cloudflare : 100 000 requêtes par jour, largement assez pour une communauté FiveM.
