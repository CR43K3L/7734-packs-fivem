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

## 9. VIP et packs payants (v2.2)

Un de mes packs **sans prix** reste gratuit pour tous les membres du serveur. Un pack **avec un prix** n'est donné
qu'aux membres qui ont le rôle VIP, et aux joueurs pour qui tu l'as débloqué après paiement.

1. **Mettre à jour le Worker** : Cloudflare > Worker `7734-packs` > **Edit code**, colle le nouveau `serveur/worker.js`, **Deploy**.
2. **Rôle VIP** : sur Discord, active le **mode développeur** (Paramètres utilisateur > Avancés), puis Paramètres du serveur >
   **Rôles** > clic droit sur ton rôle VIP > **Copier l'identifiant du rôle**.
   Cloudflare : **Settings** > **Variables and Secrets** > **Add** : `DISCORD_ROLE_VIP`, type **Text**, valeur = l'identifiant. **Deploy**.
3. **7734 Studio** > Réglages : colle ton **lien de paiement** (PayPal.me, Ko-fi...). Page Packs : remplis le **Prix** des packs payants.
   Puis **Publier** (les prix partent sur le serveur à ce moment-là).

Au quotidien :
- Donner ou retirer le rôle VIP sur Discord suffit. L'appli le voit à la reconnexion, ou au plus tard 12 h après.
- Un joueur non VIP clique sur un pack payant : l'appli affiche le prix, ouvre ton lien de paiement, puis il clique sur
  **J'ai payé**. La demande arrive dans le salon des commandes (si le webhook de la section 8 est réglé) et dans
  7734 Studio > **Achats**. Vérifie le paiement, puis **Débloquer** : le joueur est prévenu dans l'appli et peut installer.
- **Retirer** coupe l'accès au téléchargement (ce qui est déjà installé chez lui reste en place).
- Statistiques > **Installations par pack** : combien de joueurs ont installé chacun de mes packs (affiché aussi dans l'appli).

## 10. Paiement PayPal avec déblocage immédiat (v2.2)

Sans PayPal configuré, l'appli garde le paiement manuel de la section 9. Avec PayPal, le joueur paie et le pack
se débloque tout seul, sans que tu aies à intervenir.

1. **Créer l'appli PayPal** : https://developer.paypal.com > connecte-toi avec ton compte PayPal (Business conseillé) >
   **Apps & Credentials**. En haut, choisis **Sandbox** pour commencer. **Create App**, type *Merchant*.
   Note le **Client ID** et le **Secret** (ne les colle jamais dans Discord ni sur GitHub).
2. **Cloudflare** : Worker `7734-packs` > **Settings** > **Variables and Secrets** > **Add** :
   - `PAYPAL_CLIENT_ID`, type **Text**, valeur = Client ID
   - `PAYPAL_SECRET`, type **Secret**, valeur = Secret
   Puis **Edit code**, colle le nouveau `serveur/worker.js`, **Deploy**.
3. **Tester en sandbox** : sur developer.paypal.com > **Sandbox accounts**, un compte *Personal* de test existe déjà
   (email et mot de passe dans ses détails). Dans l'appli, avec un compte Discord sans rôle VIP, achète un pack payant
   et paie avec ce compte de test : le pack doit se débloquer tout seul, et la vente apparaît dans 7734 Studio > **Achats**.
4. **Passer aux vrais paiements** : sur developer.paypal.com, bascule en **Live**, crée une appli Live et remplace
   `PAYPAL_CLIENT_ID` et `PAYPAL_SECRET` par les valeurs Live. Ajoute `PAYPAL_MODE` (Text) = `live`. **Deploy**.
   7734 Studio > Achats indique le mode actif (test ou réel).

Comment ça marche :
- Le serveur crée la commande PayPal au prix enregistré (promo comprise). Le prix envoyé par l'appli n'est jamais utilisé.
- Après paiement, le serveur encaisse la commande et vérifie que PayPal confirme le paiement **et** que le montant et la
  devise sont exacts, puis débloque le pack. Une même commande ne peut débloquer qu'une fois.
- Si le joueur ferme son navigateur trop tôt, l'appli termine la vérification toute seule au prochain contrôle.
- Chaque vente est notée dans 7734 Studio > Achats et envoyée dans le salon des commandes si le webhook
  de la section 8 est réglé.
- Remboursement : rembourse depuis ton compte PayPal, puis **Retirer** l'accès dans 7734 Studio > Achats.

**Promo** : page Packs, sous le Prix, remplis **Prix promo** et **Fin de la promo** (ex. `24/12/2026 23:59`), puis **Publier**.
L'appli affiche l'ancien prix barré et la date de fin. À la date de fin, le prix normal revient tout seul.

## 11. Serveur Discord communauté et paiement sur Discord (v2.2.1)

Mon serveur privé garde le rôle VIP pour mes potes. Un second serveur, la communauté, donne aussi accès à l'appli
(packs gratuits, achat des packs payants), mais jamais le VIP.

1. **Identifiant du serveur communauté** : mode développeur activé, clic droit sur l'icône du serveur > **Copier l'identifiant du serveur**.
2. **Cloudflare** : Worker `7734-packs` > **Settings** > **Variables and Secrets** > **Add** : `DISCORD_SERVEUR_COMMU_ID`, type **Text**,
   valeur = l'identifiant. Colle le nouveau `serveur/worker.js` (**Edit code**) puis **Deploy**.
3. **Sans PayPal automatique** : supprime `PAYPAL_CLIENT_ID` et `PAYPAL_SECRET` (sinon l'appli ouvre PayPal).
4. **7734 Studio** > Réglages : **Lien de paiement** = invitation permanente du serveur communauté (`https://discord.gg/...`).
   Champ **Discord** = la même invitation si les nouveaux joueurs doivent rejoindre la communauté. **Publier**.

Au quotidien : un joueur clique sur le prix d'un pack, l'appli ouvre le Discord communauté et enregistre sa demande
(7734 Studio > **Achats**, avec son pseudo et son ID). Il te paie, tu cliques **Débloquer** : il est prévenu dans l'appli.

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

## Communauté : packs des joueurs (v2.0)

Les joueurs composent leurs packs à partir du catalogue d'éléments (ids `el-...` de la clé `catalogue` de
`packs.json`), les gardent privés ou les publient dans la Communauté. Le serveur ne stocke que la recette : les liens
Drive des éléments restent dans la carte `liens` donnée par `/packs` aux membres.
Recolle la version de `worker.js` qui contient ces routes dans Cloudflare (**Edit code**, puis **Deploy**) : rien à
régler en plus (même stockage KV `PACKS`).

### Règles communes

- Toutes les routes joueur demandent l'en-tête `Authorization: Bearer <jeton>` (le jeton reçu à la connexion).
  Sans session valide : `401 {"erreur":"SESSION_INVALIDE"}`.
- Comme pour `/packs`, si la réponse contient `jeton`, l'appli doit garder ce nouveau jeton à la place de l'ancien.
- Réservé aux **membres** du serveur Discord (`403 {"erreur":"RESERVE_AUX_MEMBRES"}`), sauf lister et supprimer ses
  propres packs, pour qu'un ancien membre puisse faire le ménage.
- Corps en JSON (`Content-Type: application/json`), 16 Ko au maximum (`413 TROP_GROS`), sinon `400 JSON_INVALIDE`.
- Erreurs : `{"erreur":"CODE"}` avec le statut HTTP indiqué. Méthode non prévue : `405 METHODE`.
- Dates : secondes Unix (comme `date` dans les avis).

### Le pack tel que le renvoie le serveur

```json
{
  "id": "jp-k3v9x0q2ma",
  "nom": "Nuit à Vinewood",
  "description": "Routes sombres et néons",
  "auteur": { "id": "42", "pseudo": "Esteban", "avatar": "hash-avatar-discord-ou-null" },
  "elements": ["el-routes-hd", "el-neons"],
  "reshade": "el-reshade-nuit",
  "enb": null,
  "public": true,
  "cree": 1796351407,
  "modifie": 1796351407,
  "likes": 3,
  "installations": 7,
  "aime": true,
  "installe": false
}
```

- `aime` / `installe` : ce que le joueur connecté a fait sur ce pack.
- `modere: true` n'apparaît que pour l'auteur, quand l'admin a retiré son pack de la Communauté.
- Qui a liké ou installé n'est jamais envoyé, seulement les nombres.

### Recette envoyée par l'appli (création et modification)

```json
{ "nom": "Nuit à Vinewood", "description": "...", "elements": ["el-routes-hd", "el-neons"],
  "reshade": "el-reshade-nuit", "enb": null, "public": false }
```

| Champ | Règle | Erreur (400) |
|---|---|---|
| `nom` | texte, 1 à 40 caractères (espaces autour retirés) | `NOM_INVALIDE` |
| `description` | texte facultatif, 500 caractères max, retours à la ligne gardés | `DESCRIPTION_INVALIDE` |
| `elements` | 1 à 150 ids `el-[a-z0-9-]` (60 caractères max après `el-`), sans doublon | `ELEMENTS_INVALIDES` |
| `reshade` | facultatif : un id `el-...` ou `null` | `RESHADE_INVALIDE` |
| `enb` | facultatif : un id `el-...` ou `null` | `ENB_INVALIDE` |
| `public` | facultatif, booléen (`false` par défaut) | `PUBLIC_INVALIDE` |

Tout autre champ est ignoré : `id`, `auteur`, `cree`, `modifie`, likes et installations sont fixés par le serveur
(l'auteur vient toujours de la session Discord). Le serveur vérifie le format des ids, pas qu'ils existent dans le
catalogue : l'appli ignore ceux qu'elle ne connaît pas.

### Routes joueur

| Route | Rôle | Réponse |
|---|---|---|
| `GET /mes-packs` | mes packs, privés compris (les plus récents d'abord) | `{"packs":[pack...],"max":10}` |
| `POST /mes-packs` | créer un pack (corps = recette) | `201 {"pack":pack}` |
| `PUT /mes-packs?id=<id>` | modifier son pack (corps = recette complète, remplace l'ancienne) | `{"pack":pack}` |
| `DELETE /mes-packs?id=<id>` | supprimer son pack | `{"ok":true}` |
| `GET /communaute` | packs publics de la Communauté (les plus récents d'abord) | `{"packs":[pack...]}` |
| `GET /communaute/pack?id=<id>` | fiche d'un pack public (ou d'un de mes packs) | `{"pack":pack}` |
| `POST /communaute/like?id=<id>` | liker | `{"id","likes","installations","aime","installe"}` |
| `DELETE /communaute/like?id=<id>` | retirer son like | idem |
| `POST /communaute/installation?id=<id>` | signaler une installation | idem |

- Un pack d'un autre joueur qui n'est pas public (ou qui a été retiré) : `404 PACK_INCONNU`, comme un id inexistant.
  Modifier ou supprimer le pack d'un autre : `404 PACK_INCONNU` aussi.
- Passer `public` à `true` publie le pack, à `false` le retire de la Communauté (likes et installations gardés).
- Un like par membre et par pack ; une installation comptée au plus une fois par membre et par pack. Répéter
  l'appel ne change rien et ne renvoie pas d'erreur : l'appli peut signaler chaque installation sans se poser de question.

### Limites

- 10 packs par membre (`409 {"erreur":"TROP_DE_PACKS","max":10}`).
- Anti-spam, par membre et par tranche de 10 minutes : 30 créations / modifications / suppressions, 60 likes,
  retraits de like ou installations (`429 TROP_DE_REQUETES`). Un appel qui ne change rien ne compte pas.
- Un pack retiré par l'admin ne peut pas être republié par son auteur (`403 PACK_MODERE`) ; il reste dans ses packs.

### Modération (7734 Studio, en-tête `X-Cle-Admin`)

| Route | Rôle | Réponse |
|---|---|---|
| `GET /admin/communaute` | tous les packs publics | `{"packs":[pack...]}` |
| `DELETE /admin/communaute?id=<id>` | retirer le pack de la Communauté (il redevient privé, marqué modéré) | `{"ok":true,"retire":true}` |
| `DELETE /admin/communaute?id=<id>&supprimer=1` | supprimer complètement le pack | `{"ok":true,"supprime":true}` |

Mauvaise clé : `403 CLE_ADMIN_INVALIDE`. Id inconnu : `404 PACK_INCONNU`.

### Tests

`node serveur/tests/test_worker.mjs serveur/worker.js` lance tous les tests (Discord et KV simulés).
`node serveur/tests/test_vip.mjs serveur/worker.js` teste les VIP, les packs payants et les compteurs.
`node serveur/tests/test_paypal.mjs serveur/worker.js` teste PayPal (simulé), les promos et les ventes.
`node serveur/tests/serveur_local.mjs serveur/worker.js` sert le Worker sur `http://127.0.0.1:8787` pour brancher
l'appli en local (code Discord `BON` = membre, `AUTRE` = non membre).

## Ce qui est protégé, et ce qui ne l'est pas

- Les liens Google Drive ne sont envoyés qu'aux membres du serveur (mes packs) ou aux comptes autorisés (packs perso).
- Le secret Discord, la clé de session et la clé admin restent chez Cloudflare (et la clé admin, chiffrée, sur ton PC).
- Un membre peut quand même repartager un lien Drive à quelqu'un d'autre : c'est une question de confiance.
- Les images (couvertures, galeries) sont dans `images/` sur GitHub, donc visibles publiquement.
- Plan gratuit Cloudflare : 100 000 requêtes par jour, largement assez pour une communauté FiveM.
