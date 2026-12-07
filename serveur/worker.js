// Serveur de 7734 (Cloudflare Worker) : connexion Discord et accès aux packs.
//
// - Mes packs : le catalogue (noms, images, descriptions) est public dans packs.json, mais les liens Google Drive
//   sont ici et ne sont donnés qu'aux membres du serveur Discord.
// - Packs perso : entièrement ici, donnés seulement aux comptes Discord autorisés.
// - L'appartenance au serveur Discord est revérifiée toutes les 12 h : un membre parti ou banni perd l'accès.
//
// - Communauté (v2.0) : les joueurs composent leurs packs (recettes d'éléments el-...), privés ou publiés, avec likes.
//
// Routes : /connexion -> Discord -> /retour (renvoie un jeton à l'appli), /packs (joueur), /vitrine, /admin/packs (7734 Studio),
//          /avis, /commande, /mes-packs, /communaute[/pack|/like|/installation], /admin/communaute (voir GUIDE.md)
//
// Réglages Cloudflare (Settings > Variables and Secrets) :
//   DISCORD_CLIENT_ID      identifiant de l'application Discord (texte)
//   DISCORD_SERVEUR_ID     identifiant de ton serveur Discord (texte)
//   DISCORD_CLIENT_SECRET  secret de l'application Discord (secret)
//   CLE_SESSION            longue chaîne aléatoire qui signe et chiffre les jetons (secret)
//   CLE_ADMIN              mot de passe de 7734 Studio (secret)
//   DISCORD_ROLE_VIP       identifiant du rôle VIP du serveur Discord (texte, facultatif) : ses membres ont tous les packs
//   DISCORD_SERVEUR_COMMU_ID identifiant du serveur Discord communauté (texte, facultatif) : ses membres ont aussi accès (jamais VIP)
//   PAYPAL_CLIENT_ID       identifiant de l'appli REST PayPal (texte, facultatif) : paiement PayPal avec déblocage immédiat
//   PAYPAL_SECRET          secret de l'appli REST PayPal (secret)
//   PAYPAL_MODE            "live" pour les vrais paiements ; absent = sandbox (tests sans vrai argent)
// Liaison KV (Bindings) : PACKS
//
// Packs payants (v2.2) : un de mes packs avec un prix (7734 Studio) n'est donné qu'aux VIP et aux joueurs pour qui
// je l'ai débloqué après paiement. Routes : /achat, /telechargement, /compteurs, /admin/achats

const DISCORD_AUTORISATION = 'https://discord.com/oauth2/authorize';
const DISCORD_JETON = 'https://discord.com/api/oauth2/token';
const DISCORD_API = 'https://discord.com/api/v10';
const CLE_KV_PACKS = 'packs_perso';
const CLE_KV_LIENS = 'liens';
const CLE_KV_SORTIES = 'sorties';
const DUREE_SESSION = 30 * 24 * 3600;   // 30 jours
const DUREE_ETAT = 10 * 60;             // 10 minutes pour se connecter
const REVERIFICATION = 12 * 3600;       // appartenance au serveur revérifiée toutes les 12 h

const enc = new TextEncoder();
const dec = new TextDecoder();
const maintenant = () => Math.floor(Date.now() / 1000);

// ---- Encodage, signature (HMAC SHA-256) et chiffrement (AES-GCM)

function b64url(octets) {
  let s = '';
  for (const o of new Uint8Array(octets)) s += String.fromCharCode(o);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function deB64url(texte) {
  const s = texte.replace(/-/g, '+').replace(/_/g, '/');
  const bin = atob(s + '==='.slice((s.length + 3) % 4));
  return Uint8Array.from(bin, c => c.charCodeAt(0));
}

async function cleHmac(secret) {
  return crypto.subtle.importKey('raw', enc.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign', 'verify']);
}

async function cleAes(secret) {
  // Clé de chiffrement distincte, dérivée du même secret
  const brut = await crypto.subtle.digest('SHA-256', enc.encode('7734-chiffrement:' + secret));
  return crypto.subtle.importKey('raw', brut, { name: 'AES-GCM' }, false, ['encrypt', 'decrypt']);
}

async function chiffrer(texte, secret) {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const c = await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, await cleAes(secret), enc.encode(texte));
  const tout = new Uint8Array(12 + c.byteLength);
  tout.set(iv); tout.set(new Uint8Array(c), 12);
  return b64url(tout);
}

async function dechiffrer(texte, secret) {
  try {
    const tout = deB64url(texte);
    const clair = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: tout.slice(0, 12) }, await cleAes(secret), tout.slice(12));
    return dec.decode(clair);
  } catch { return null; }
}

async function signer(donnees, secret) {
  const corps = b64url(enc.encode(JSON.stringify(donnees)));
  const sig = await crypto.subtle.sign('HMAC', await cleHmac(secret), enc.encode(corps));
  return corps + '.' + b64url(sig);
}

async function verifier(jeton, secret) {
  if (typeof jeton !== 'string') return null;
  const [corps, sig] = jeton.split('.');
  if (!corps || !sig) return null;
  let ok = false;
  try { ok = await crypto.subtle.verify('HMAC', await cleHmac(secret), deB64url(sig), enc.encode(corps)); } catch { return null; }
  if (!ok) return null;
  let donnees;
  try { donnees = JSON.parse(dec.decode(deB64url(corps))); } catch { return null; }
  if (!donnees.exp || donnees.exp < maintenant()) return null;
  return donnees;
}

async function egal(a, b) {
  // Comparaison à durée constante de la clé admin
  if (typeof a !== 'string' || typeof b !== 'string' || !b) return false;
  const [ha, hb] = await Promise.all([a, b].map(t => crypto.subtle.digest('SHA-256', enc.encode(t))));
  const x = new Uint8Array(ha), y = new Uint8Array(hb);
  let diff = 0;
  for (let i = 0; i < x.length; i++) diff |= x[i] ^ y[i];
  return diff === 0;
}

// ---- Réponses

function json(donnees, statut = 200) {
  return new Response(JSON.stringify(donnees), { status: statut, headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' } });
}

function page(titre, texte, statut = 200) {
  const html = `<!doctype html><html lang="fr"><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>${titre}</title><body style="margin:0;height:100vh;display:grid;place-items:center;background:#1c1c1e;color:#f5f5f7;font-family:Segoe UI,system-ui,sans-serif">
<div style="text-align:center;max-width:420px;padding:24px"><h1 style="font-size:22px">${titre}</h1><p style="color:#98989f;line-height:1.5">${texte}</p></div></body></html>`;
  return new Response(html, { status: statut, headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' } });
}

const estObjet = o => o && typeof o === 'object' && !Array.isArray(o);

async function lireDonnees(env) {
  const [packs, liens, sorties] = await Promise.all([
    env.PACKS.get(CLE_KV_PACKS, 'json'), env.PACKS.get(CLE_KV_LIENS, 'json'), env.PACKS.get(CLE_KV_SORTIES, 'json'),
  ]);
  return { packs: Array.isArray(packs) ? packs : [], liens: estObjet(liens) ? liens : {}, sorties: estObjet(sorties) ? sorties : {} };
}

// Sortie programmée depuis 7734 Studio : '' = déjà sorti, 'brouillon' = caché, sinon date ISO avec fuseau.
// Avant la date, ni le pack perso ni le lien d'un de mes packs ne sont donnés (même à une appli modifiée).
function estSorti(sortie) {
  if (!sortie) return true;
  if (sortie === 'brouillon') return false;
  const t = Date.parse(sortie);
  return !Number.isNaN(t) && t <= Date.now();
}

// ---- Discord

async function demanderJeton(env, parametres) {
  const r = await fetch(DISCORD_JETON, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ ...parametres, client_id: env.DISCORD_CLIENT_ID, client_secret: env.DISCORD_CLIENT_SECRET }),
  });
  if (!r.ok) return null;
  return r.json();
}

async function estMembre(env, accessToken) {
  // 200 = membre du serveur ; toute autre réponse (absent, banni, erreur) = pas d'accès.
  // VIP = membre du serveur privé qui a le rôle DISCORD_ROLE_VIP (champ roles du membre renvoyé par Discord).
  // Serveur communauté (DISCORD_SERVEUR_COMMU_ID, facultatif) : ses membres ont accès comme les autres, jamais VIP.
  const lire = id => fetch(`${DISCORD_API}/users/@me/guilds/${id}/member`, { headers: { Authorization: 'Bearer ' + accessToken } });
  const r = await lire(env.DISCORD_SERVEUR_ID);
  if (r.ok) {
    let roles = [];
    try { const m = await r.json(); if (Array.isArray(m.roles)) roles = m.roles.map(String); } catch { }
    return { membre: true, vip: !!env.DISCORD_ROLE_VIP && roles.includes(String(env.DISCORD_ROLE_VIP)) };
  }
  if (env.DISCORD_SERVEUR_COMMU_ID && String(env.DISCORD_SERVEUR_COMMU_ID) !== String(env.DISCORD_SERVEUR_ID)) {
    const c = await lire(env.DISCORD_SERVEUR_COMMU_ID);
    if (c.ok) return { membre: true, vip: false };
  }
  return { membre: false, vip: false };
}

async function nouvelleSession(env, utilisateur, statut, refreshToken, exp) {
  return signer({
    t: 'session', id: String(utilisateur.id), nom: utilisateur.nom, av: utilisateur.av || null,
    membre: !!statut.membre, vip: !!statut.vip, verifie: maintenant(),
    rt: refreshToken ? await chiffrer(refreshToken, env.CLE_SESSION) : null,
    exp: exp || maintenant() + DUREE_SESSION,
  }, env.CLE_SESSION);
}

// ---- Routes

async function connexion(url, env) {
  const port = Number(url.searchParams.get('port'));
  const etat = url.searchParams.get('etat') || '';
  if (!Number.isInteger(port) || port < 1024 || port > 65535 || !/^[A-Za-z0-9]{8,64}$/.test(etat)) {
    return page('Lien invalide', 'Relance la connexion depuis l\'application 7734.', 400);
  }
  const state = await signer({ t: 'etat', port, etat, exp: maintenant() + DUREE_ETAT }, env.CLE_SESSION);
  const cible = new URL(DISCORD_AUTORISATION);
  cible.searchParams.set('response_type', 'code');
  cible.searchParams.set('client_id', env.DISCORD_CLIENT_ID);
  cible.searchParams.set('scope', 'identify guilds.members.read');
  cible.searchParams.set('state', state);
  cible.searchParams.set('redirect_uri', url.origin + '/retour');
  return Response.redirect(cible.toString(), 302);
}

async function retour(url, env) {
  const state = await verifier(url.searchParams.get('state'), env.CLE_SESSION);
  if (!state || state.t !== 'etat') return page('Connexion expirée', 'Relance la connexion depuis l\'application 7734.', 400);
  const code = url.searchParams.get('code');
  if (!code) return page('Connexion annulée', 'Tu peux fermer cet onglet et revenir sur 7734.', 400);

  const jetons = await demanderJeton(env, { grant_type: 'authorization_code', code, redirect_uri: url.origin + '/retour' });
  if (!jetons || !jetons.access_token) return page('Connexion impossible', 'Discord a refusé la connexion. Réessaie depuis l\'application 7734.', 502);
  const moi = await fetch(`${DISCORD_API}/users/@me`, { headers: { Authorization: 'Bearer ' + jetons.access_token } });
  if (!moi.ok) return page('Connexion impossible', 'Impossible de lire ton profil Discord.', 502);
  const u = await moi.json();
  const statut = await estMembre(env, jetons.access_token);

  // L'appli reçoit un jeton 7734 signé ; le jeton de rafraîchissement Discord y est chiffré (illisible pour l'appli)
  const jeton = await nouvelleSession(env, { id: u.id, nom: u.global_name || u.username, av: u.avatar }, statut, jetons.refresh_token);
  const vers = new URL(`http://127.0.0.1:${state.port}/retour`);
  vers.searchParams.set('jeton', jeton);
  vers.searchParams.set('etat', state.etat);
  return Response.redirect(vers.toString(), 302);
}

async function sessionAJour(request, env) {
  // Session du joueur, avec revérification périodique de l'appartenance au serveur Discord (rien n'est stocké côté serveur).
  // Renvoie { session, membre, vip, nouveauJeton } ou null si la session est invalide ou l'accès Discord retiré
  const auth = request.headers.get('Authorization') || '';
  const session = await verifier(auth.replace(/^Bearer\s+/i, ''), env.CLE_SESSION);
  if (!session || session.t !== 'session') return null;
  let membre = !!session.membre, vip = !!session.vip;
  let nouveauJeton = null;
  // Jeton d'avant les VIP (sans champ vip) : revérifié tout de suite pour lire les rôles
  if (maintenant() - (session.verifie || 0) > REVERIFICATION || session.vip === undefined) {
    const rt = session.rt ? await dechiffrer(session.rt, env.CLE_SESSION) : null;
    const jetons = rt ? await demanderJeton(env, { grant_type: 'refresh_token', refresh_token: rt }) : null;
    if (!jetons || !jetons.access_token) return null;   // accès retiré sur Discord : reconnexion
    const statut = await estMembre(env, jetons.access_token);
    membre = statut.membre; vip = statut.vip;
    // Profil relu au passage : nom et photo de profil à jour s'ils ont changé sur Discord
    let profil = session;
    const moi = await fetch(`${DISCORD_API}/users/@me`, { headers: { Authorization: 'Bearer ' + jetons.access_token } });
    if (moi.ok) { const u = await moi.json(); profil = { id: session.id, nom: u.global_name || u.username, av: u.avatar }; }
    nouveauJeton = await nouvelleSession(env, profil, statut, jetons.refresh_token || rt, session.exp);
    session.nom = profil.nom; session.av = profil.av;
  }
  return { session, membre, vip, nouveauJeton };
}

async function packsDuJoueur(request, env) {
  const s = await sessionAJour(request, env);
  if (!s) return json({ erreur: 'SESSION_INVALIDE' }, 401);
  const { session, membre, vip, nouveauJeton } = s;

  const [{ packs, liens, sorties }, prix, achats, demandes, promos] = await Promise.all([
    lireDonnees(env), lireObjet(env, CLE_KV_PRIX), lireObjet(env, CLE_KV_ACHATS), lireListe(env, CLE_KV_DEMANDES), lireObjet(env, CLE_KV_PROMOS),
  ]);
  const siens = packs
    .filter(p => Array.isArray(p.proprietaires) && p.proprietaires.map(String).includes(session.id) && estSorti(p.sortie))
    .map(({ proprietaires, ...reste }) => reste);   // la liste des autres propriétaires n'est jamais envoyée
  const achetes = achatsDe(achats, session.id);
  // Accès à chaque pack sorti : gratuit (pas de prix), vip, acheté, ou payant (pas de lien)
  const acces = {};
  for (const id of Object.keys(liens)) {
    if (!estSorti(sorties[id])) continue;
    acces[id] = !prixDe(prix, id) ? 'gratuit' : vip ? 'vip' : achetes.includes(id) ? 'achete' : 'payant';
  }
  const liensDonnes = membre ? Object.fromEntries(Object.entries(liens).filter(([id]) => acces[id] && acces[id] !== 'payant')) : {};
  const reponse = {
    utilisateur: { id: session.id, nom: session.nom, avatar: session.av || null, membre, vip },
    packs: siens, liens: liensDonnes, acces,
    // prix = à payer maintenant ; promos = prix normal et fin de la promo pour les packs en promo
    prix: Object.fromEntries(Object.keys(prixPublics(prix)).map(id => [id, prixDe(prix, id, promos)])),
    promos: Object.fromEntries(Object.keys(prixPublics(prix)).map(id => [id, promoActive(promos, id)]).filter(([, p]) => p)
      .map(([id, p]) => [id, { normal: prixNormal(prix, id), fin: p.fin }])),
    paypal: paypalActif(env),
    demandes: demandes.filter(d => estObjet(d) && d.uid === session.id).map(d => d.pack),
  };
  if (nouveauJeton) reponse.jeton = nouveauJeton;
  return json(reponse);
}

// ---- VIP et packs payants
//
// Stockage KV :
//   prix              { idPack: "4,99 €" }  envoyé par 7734 Studio ; un pack sans prix est gratuit pour les membres
//   achats            { uid: { nom, packs: [idPack] } }  packs débloqués à la main dans 7734 Studio après paiement
//   demandes_achat    [ { uid, nom, av, pack, date } ]  « J'ai payé » envoyé depuis l'appli, à valider dans le Studio
//   telechargements   { idPack: [uid] }  installations réussies (un joueur compte une fois par pack)
// Les VIP (rôle Discord DISCORD_ROLE_VIP) ont tous les packs.

const CLE_KV_PRIX = 'prix';
const CLE_KV_ACHATS = 'achats';
const CLE_KV_DEMANDES = 'demandes_achat';
const CLE_KV_TELECHARGEMENTS = 'telechargements';
const CLE_KV_PROMOS = 'promos';
const CLE_KV_VENTES = 'ventes';
const MAX_DEMANDES = 200;
const RE_ID_CATALOGUE = /^[a-z0-9][a-z0-9-]{0,63}$/;

async function lireObjet(env, cle) {
  const o = await env.PACKS.get(cle, 'json');
  return estObjet(o) ? o : {};
}
const prixNormal = (prix, id) => (typeof prix[id] === 'string' ? prix[id].trim() : '');
const prixPublics = prix => Object.fromEntries(Object.entries(prix).filter(([, v]) => typeof v === 'string' && v.trim()));

// Promo : { idPack: { prix: "2,99 €", fin: date ISO } } ; active tant que la date de fin n'est pas passée
function promoActive(promos, id) {
  const p = promos && promos[id];
  if (!estObjet(p) || typeof p.prix !== 'string' || !p.prix.trim()) return null;
  const fin = Date.parse(p.fin || '');
  if (Number.isNaN(fin) || fin <= Date.now()) return null;
  return { prix: p.prix.trim(), fin: new Date(fin).toISOString() };
}
// Prix à payer maintenant (promo comprise) ; '' = gratuit
const prixDe = (prix, id, promos) => { const n = prixNormal(prix, id); if (!n) return ''; const p = promoActive(promos, id); return p ? p.prix : n; };

// « 4,99 € » -> « 4.99 » (montant PayPal en euros, deux décimales) ; null si illisible ou nul
function montantDe(texte) {
  const m = /(\d{1,5})(?:[.,](\d{1,2}))?/.exec(String(texte || ''));
  if (!m) return null;
  const v = `${Number(m[1])}.${(m[2] || '00').padEnd(2, '0')}`;
  return Number(v) > 0 ? v : null;
}
const achatsDe = (achats, uid) => (estObjet(achats[uid]) && Array.isArray(achats[uid].packs) ? achats[uid].packs.map(String) : []);

async function achat(request, url, env) {
  // POST : le joueur signale qu'il a payé un pack (demande à valider) ; DELETE ?pack= : il annule sa demande
  const s = await sessionAJour(request, env);
  if (!s) return json({ erreur: 'SESSION_INVALIDE' }, 401);
  const extra = s.nouveauJeton ? { jeton: s.nouveauJeton } : {};
  if (!s.membre) return json({ erreur: 'RESERVE_AUX_MEMBRES', ...extra }, 403);
  const uid = s.session.id;
  let pack;
  if (request.method === 'POST') {
    const c = await lireCorps(request);
    if (c.erreur) return json({ erreur: c.erreur, ...extra }, c.statut);
    pack = estObjet(c.d) && typeof c.d.pack === 'string' ? c.d.pack : '';
  } else if (request.method === 'DELETE') pack = url.searchParams.get('pack') || '';
  else return json({ erreur: 'METHODE', ...extra }, 405);
  if (!RE_ID_CATALOGUE.test(pack)) return json({ erreur: 'PACK_INCONNU', ...extra }, 404);

  const demandes = (await lireListe(env, CLE_KV_DEMANDES)).filter(estObjet);
  const sienne = demandes.some(d => d.uid === uid && d.pack === pack);
  if (request.method === 'DELETE') {
    if (sienne) await env.PACKS.put(CLE_KV_DEMANDES, JSON.stringify(demandes.filter(d => !(d.uid === uid && d.pack === pack))));
    return json({ ok: true, ...extra });
  }

  const [prix, achats, { sorties }, promos] = await Promise.all([lireObjet(env, CLE_KV_PRIX), lireObjet(env, CLE_KV_ACHATS), lireDonnees(env), lireObjet(env, CLE_KV_PROMOS)]);
  if (!prixDe(prix, pack) || !estSorti(sorties[pack])) return json({ erreur: 'PACK_NON_PAYANT', ...extra }, 400);
  if (s.vip || achatsDe(achats, uid).includes(pack)) return json({ erreur: 'DEJA_DEBLOQUE', ...extra }, 409);
  if (sienne) return json({ ok: true, deja: true, ...extra });
  if (demandes.length >= MAX_DEMANDES) return json({ erreur: 'TROP_DE_DEMANDES', ...extra }, 429);
  if (!(await quota(env, 'ecriture', uid))) return json({ erreur: 'TROP_DE_REQUETES', ...extra }, 429);
  await env.PACKS.put(CLE_KV_DEMANDES, JSON.stringify([...demandes, { uid, nom: s.session.nom, av: s.session.av || null, pack, date: maintenant() }]));

  // Prévenu sur Discord (même salon que les commandes), si le webhook est réglé
  if (env.DISCORD_WEBHOOK_COMMANDES) {
    try {
      await fetch(env.DISCORD_WEBHOOK_COMMANDES, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          username: '7734 Achats',
          allowed_mentions: { parse: [] },
          embeds: [{
            title: 'Paiement à vérifier',
            color: 0xF5A623,
            fields: [
              { name: 'Joueur', value: `<@${uid}> (${String(s.session.nom).replace(/[`@]/g, '')})\nID : ${uid}`, inline: false },
              { name: 'Pack', value: pack, inline: true },
              { name: 'Prix', value: prixDe(prix, pack, promos), inline: true },
            ],
            footer: { text: 'À débloquer dans 7734 Studio > Achats une fois le paiement reçu' },
            timestamp: new Date().toISOString(),
          }],
        }),
      });
    } catch { }
  }
  return json({ ok: true, ...extra }, 201);
}

async function telechargement(request, env) {
  // L'appli signale une installation réussie d'un de mes packs (compteur public, un joueur compte une fois)
  if (request.method !== 'POST') return json({ erreur: 'METHODE' }, 405);
  const s = await sessionAJour(request, env);
  if (!s) return json({ erreur: 'SESSION_INVALIDE' }, 401);
  const extra = s.nouveauJeton ? { jeton: s.nouveauJeton } : {};
  const c = await lireCorps(request);
  if (c.erreur) return json({ erreur: c.erreur, ...extra }, c.statut);
  const pack = estObjet(c.d) && typeof c.d.pack === 'string' ? c.d.pack : '';
  const { liens } = await lireDonnees(env);
  if (!RE_ID_CATALOGUE.test(pack) || !liens[pack]) return json({ erreur: 'PACK_INCONNU', ...extra }, 404);
  const tous = await lireObjet(env, CLE_KV_TELECHARGEMENTS);
  const liste = Array.isArray(tous[pack]) ? tous[pack].map(String) : [];
  if (!liste.includes(s.session.id)) {
    if (!(await quota(env, 'reaction', s.session.id))) return json({ erreur: 'TROP_DE_REQUETES', ...extra }, 429);
    tous[pack] = [...liste, s.session.id].slice(-MAX_COMPTEUR);
    await env.PACKS.put(CLE_KV_TELECHARGEMENTS, JSON.stringify(tous));
  }
  return json({ ok: true, telechargements: (tous[pack] || liste).length, ...extra });
}

async function compteurs(env) {
  // Public : nombre de joueurs qui ont installé chacun de mes packs (jamais les uids)
  const tous = await lireObjet(env, CLE_KV_TELECHARGEMENTS);
  return json({ telechargements: Object.fromEntries(Object.entries(tous).filter(([, l]) => Array.isArray(l)).map(([id, l]) => [id, l.length])) });
}

// ---- PayPal : le joueur paie, le pack se débloque tout seul (API Orders v2, intent CAPTURE)
//
// 1. POST /paypal/commande {pack}  (appli)    -> commande PayPal créée ici au bon prix, lien de paiement renvoyé
// 2. le joueur paie dans son navigateur ; PayPal le renvoie sur /paypal/retour
// 3. /paypal/retour et GET /paypal/commande?id= (l'appli vérifie toutes les quelques secondes) finalisent :
//    lecture de la commande chez PayPal, encaissement si approuvée, contrôle du montant, puis déblocage.
// Rien ne vient du navigateur : la commande, le joueur, le pack et le montant sont gardés ici (KV paypal:<id>).
// Réglages : PAYPAL_CLIENT_ID (texte), PAYPAL_SECRET (secret), PAYPAL_MODE = "live" (sinon : sandbox de test).

const DUREE_COMMANDE_PAYPAL = 3 * 24 * 3600;
const MAX_VENTES = 1000;
const paypalActif = env => !!(env.PAYPAL_CLIENT_ID && env.PAYPAL_SECRET);
const basePaypal = env => (env.PAYPAL_MODE === 'live' ? 'https://api-m.paypal.com' : 'https://api-m.sandbox.paypal.com');
const clePaypal = id => 'paypal:' + id;
const RE_ID_PAYPAL = /^[A-Z0-9]{5,40}$/;

async function jetonPaypal(env) {
  const r = await fetch(basePaypal(env) + '/v1/oauth2/token', {
    method: 'POST',
    headers: { Authorization: 'Basic ' + btoa(env.PAYPAL_CLIENT_ID + ':' + env.PAYPAL_SECRET), 'Content-Type': 'application/x-www-form-urlencoded' },
    body: 'grant_type=client_credentials',
  });
  if (!r.ok) throw new Error('PAYPAL_AUTH');
  const d = await r.json();
  if (!d.access_token) throw new Error('PAYPAL_AUTH');
  return d.access_token;
}

async function appelPaypal(env, methode, chemin, corps, entetes = {}) {
  const jeton = await jetonPaypal(env);
  const r = await fetch(basePaypal(env) + chemin, {
    method: methode,
    headers: { Authorization: 'Bearer ' + jeton, 'Content-Type': 'application/json', ...entetes },
    body: corps === undefined ? undefined : JSON.stringify(corps),
  });
  let d = null;
  try { d = await r.json(); } catch { }
  return { statut: r.status, d: d || {} };
}

// Encaissement terminé et au bon montant ? (captures de la première unité d'achat)
function captureValide(commande, rec) {
  const pu = Array.isArray(commande.purchase_units) ? commande.purchase_units[0] : null;
  const caps = pu && pu.payments && Array.isArray(pu.payments.captures) ? pu.payments.captures : [];
  const c = caps.find(x => x && x.status === 'COMPLETED');
  if (!c || !c.amount) return caps.length ? 'en_cours' : null;
  return c.amount.currency_code === rec.devise && Number(c.amount.value) === Number(rec.montant) ? 'ok' : 'montant';
}

async function debloquerAchat(env, rec, idCommande) {
  const achats = await lireObjet(env, CLE_KV_ACHATS);
  const packs = achatsDe(achats, rec.uid);
  achats[rec.uid] = { nom: rec.nom, packs: packs.includes(rec.pack) ? packs : [...packs, rec.pack] };
  const ventes = (await lireListe(env, CLE_KV_VENTES)).filter(estObjet);
  const dejaVendu = ventes.some(v => v.commande === idCommande);
  await Promise.all([
    env.PACKS.put(CLE_KV_ACHATS, JSON.stringify(achats)),
    env.PACKS.put(clePaypal(idCommande), JSON.stringify({ ...rec, paye: maintenant() })),
    ...(dejaVendu ? [] : [env.PACKS.put(CLE_KV_VENTES, JSON.stringify([{ commande: idCommande, uid: rec.uid, nom: rec.nom, pack: rec.pack, montant: rec.montant, devise: rec.devise, date: maintenant() }, ...ventes].slice(0, MAX_VENTES)))]),
  ]);
  // Une demande manuelle éventuelle pour ce pack n'a plus lieu d'être
  const demandes = (await lireListe(env, CLE_KV_DEMANDES)).filter(estObjet);
  if (demandes.some(d => d.uid === rec.uid && d.pack === rec.pack)) {
    await env.PACKS.put(CLE_KV_DEMANDES, JSON.stringify(demandes.filter(d => !(d.uid === rec.uid && d.pack === rec.pack))));
  }
  if (!dejaVendu && env.DISCORD_WEBHOOK_COMMANDES) {
    try {
      await fetch(env.DISCORD_WEBHOOK_COMMANDES, {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          username: '7734 Ventes', allowed_mentions: { parse: [] },
          embeds: [{ title: 'Pack vendu (PayPal)', color: 0x30D158, timestamp: new Date().toISOString(), fields: [
            { name: 'Joueur', value: `<@${rec.uid}> (${String(rec.nom).replace(/[`@]/g, '')})`, inline: false },
            { name: 'Pack', value: rec.pack, inline: true },
            { name: 'Montant', value: `${rec.montant} ${rec.devise}`, inline: true },
            { name: 'Commande PayPal', value: idCommande, inline: false },
          ] }],
        }),
      });
    } catch { }
  }
}

// Renvoie 'paye' | 'attente' (pas encore payé) | 'encaissement' (PayPal traite le paiement) | 'annule' | 'erreur' | null (inconnue)
async function finaliserPaypal(env, id) {
  if (!RE_ID_PAYPAL.test(id)) return null;
  const rec = await env.PACKS.get(clePaypal(id), 'json');
  if (!estObjet(rec)) return null;
  if (rec.paye) return 'paye';
  let { statut, d } = await appelPaypal(env, 'GET', '/v2/checkout/orders/' + id);
  if (statut !== 200) return 'erreur';
  if (d.status === 'APPROVED') {
    // Même PayPal-Request-Id à chaque essai : deux finalisations en même temps n'encaissent qu'une fois
    const c = await appelPaypal(env, 'POST', `/v2/checkout/orders/${id}/capture`, undefined, { 'PayPal-Request-Id': 'capture-' + id, Prefer: 'return=representation' });
    if (c.statut === 200 || c.statut === 201) d = c.d;
    else {
      // Déjà encaissée entre-temps (autre finalisation) : on relit la commande
      const relu = await appelPaypal(env, 'GET', '/v2/checkout/orders/' + id);
      if (relu.statut !== 200) return 'erreur';
      d = relu.d;
    }
  }
  if (d.status === 'COMPLETED') {
    const v = captureValide(d, rec);
    if (v === 'ok') { await debloquerAchat(env, rec, id); return 'paye'; }
    return v === 'montant' ? 'erreur' : 'encaissement';
  }
  if (d.status === 'CREATED' || d.status === 'PAYER_ACTION_REQUIRED' || d.status === 'SAVED' || d.status === 'APPROVED') return 'attente';
  return 'annule';
}

async function paypalCommande(request, url, env) {
  const s = await sessionAJour(request, env);
  if (!s) return json({ erreur: 'SESSION_INVALIDE' }, 401);
  const extra = s.nouveauJeton ? { jeton: s.nouveauJeton } : {};
  if (!paypalActif(env)) return json({ erreur: 'PAYPAL_INACTIF', ...extra }, 503);
  const uid = s.session.id;

  if (request.method === 'GET') {
    const id = url.searchParams.get('id') || '';
    const rec = RE_ID_PAYPAL.test(id) ? await env.PACKS.get(clePaypal(id), 'json') : null;
    if (!estObjet(rec) || rec.uid !== uid) return json({ erreur: 'COMMANDE_INCONNUE', ...extra }, 404);
    let statut;
    try { statut = await finaliserPaypal(env, id); } catch { statut = 'erreur'; }
    return json({ statut, pack: rec.pack, ...extra });
  }

  if (request.method !== 'POST') return json({ erreur: 'METHODE', ...extra }, 405);
  if (!s.membre) return json({ erreur: 'RESERVE_AUX_MEMBRES', ...extra }, 403);
  const c = await lireCorps(request);
  if (c.erreur) return json({ erreur: c.erreur, ...extra }, c.statut);
  const pack = estObjet(c.d) && typeof c.d.pack === 'string' ? c.d.pack : '';
  if (!RE_ID_CATALOGUE.test(pack)) return json({ erreur: 'PACK_INCONNU', ...extra }, 404);
  const [prix, promos, achats, { sorties }] = await Promise.all([lireObjet(env, CLE_KV_PRIX), lireObjet(env, CLE_KV_PROMOS), lireObjet(env, CLE_KV_ACHATS), lireDonnees(env)]);
  const montant = montantDe(prixDe(prix, pack, promos));
  if (!montant || !estSorti(sorties[pack])) return json({ erreur: 'PACK_NON_PAYANT', ...extra }, 400);
  if (s.vip || achatsDe(achats, uid).includes(pack)) return json({ erreur: 'DEJA_DEBLOQUE', ...extra }, 409);
  if (!(await quota(env, 'ecriture', uid))) return json({ erreur: 'TROP_DE_REQUETES', ...extra }, 429);

  let r;
  try {
    r = await appelPaypal(env, 'POST', '/v2/checkout/orders', {
      intent: 'CAPTURE',
      purchase_units: [{ reference_id: pack, description: ('7734 - pack ' + pack).slice(0, 120), custom_id: (uid + ':' + pack).slice(0, 120), amount: { currency_code: 'EUR', value: montant } }],
      payment_source: { paypal: { experience_context: {
        brand_name: '7734', user_action: 'PAY_NOW', shipping_preference: 'NO_SHIPPING', locale: 'fr-FR',
        return_url: url.origin + '/paypal/retour', cancel_url: url.origin + '/paypal/annule',
      } } },
    }, { 'PayPal-Request-Id': 'commande-' + crypto.randomUUID() });
  } catch { return json({ erreur: 'PAYPAL', ...extra }, 502); }
  const liens = Array.isArray(r.d.links) ? r.d.links : [];
  const lien = (liens.find(l => l && (l.rel === 'payer-action' || l.rel === 'approve')) || {}).href;
  if ((r.statut !== 200 && r.statut !== 201) || !r.d.id || !RE_ID_PAYPAL.test(r.d.id) || !lien) return json({ erreur: 'PAYPAL', ...extra }, 502);
  await env.PACKS.put(clePaypal(r.d.id), JSON.stringify({ uid, nom: s.session.nom, pack, montant, devise: 'EUR', cree: maintenant() }), { expirationTtl: DUREE_COMMANDE_PAYPAL });
  return json({ id: r.d.id, lien, montant, ...extra }, 201);
}

async function paypalRetour(url, env) {
  // Page vue dans le navigateur après le paiement. token = identifiant de la commande (si PayPal le donne)
  const id = url.searchParams.get('token') || '';
  let statut = null;
  try { statut = await finaliserPaypal(env, id); } catch { statut = 'erreur'; }
  if (statut === 'paye') return page('Paiement reçu, merci !', 'Ton pack est débloqué. Retourne dans l\'application 7734 : il est prêt à installer.');
  if (statut === 'encaissement') return page('Paiement en cours chez PayPal', 'PayPal traite encore ton paiement. Le pack se débloquera tout seul dans 7734 dès qu\'il est validé.');
  if (statut === 'erreur') return page('Vérification impossible', 'Ton paiement n\'a pas pu être vérifié pour le moment. Retourne dans 7734 : la vérification continue toute seule. Si rien ne bouge, contacte-moi sur Discord.', 502);
  return page('Retourne dans 7734', 'Tu peux fermer cet onglet : l\'application vérifie ton paiement et débloque le pack toute seule.');
}

async function adminAchats(request, url, env) {
  // 7734 Studio : demandes en attente, packs débloqués, compteurs ; débloquer / retirer / refuser
  if (!(await egal(request.headers.get('X-Cle-Admin') || '', env.CLE_ADMIN))) return json({ erreur: 'CLE_ADMIN_INVALIDE' }, 403);
  const [achats, demandes] = await Promise.all([lireObjet(env, CLE_KV_ACHATS), lireListe(env, CLE_KV_DEMANDES)]);
  if (request.method === 'GET') {
    const tous = await lireObjet(env, CLE_KV_TELECHARGEMENTS);
    const telechargements = Object.fromEntries(Object.entries(tous).filter(([, l]) => Array.isArray(l)).map(([id, l]) => [id, l.length]));
    const ventes = (await lireListe(env, CLE_KV_VENTES)).filter(estObjet);
    return json({ demandes: demandes.filter(estObjet), achats, telechargements, ventes, role_vip: !!env.DISCORD_ROLE_VIP, paypal: paypalActif(env) ? (env.PAYPAL_MODE === 'live' ? 'live' : 'sandbox') : '' });
  }
  if (request.method === 'POST') {
    // Débloquer un pack pour un joueur : { uid, pack, nom? } ; retire sa demande pour ce pack
    const c = await lireCorps(request);
    if (c.erreur) return json({ erreur: c.erreur }, c.statut);
    const uid = estObjet(c.d) ? String(c.d.uid || '') : '', pack = estObjet(c.d) ? String(c.d.pack || '') : '';
    if (!/^\d{15,22}$/.test(uid) || !RE_ID_CATALOGUE.test(pack)) return json({ erreur: 'FORMAT_INVALIDE' }, 400);
    const demande = demandes.find(d => estObjet(d) && d.uid === uid && d.pack === pack);
    const nom = texteJoueur(c.d.nom, 80, false) || (demande && demande.nom) || (estObjet(achats[uid]) && achats[uid].nom) || uid;
    const packs = achatsDe(achats, uid);
    achats[uid] = { nom, packs: packs.includes(pack) ? packs : [...packs, pack] };
    await Promise.all([
      env.PACKS.put(CLE_KV_ACHATS, JSON.stringify(achats)),
      env.PACKS.put(CLE_KV_DEMANDES, JSON.stringify(demandes.filter(d => !(estObjet(d) && d.uid === uid && d.pack === pack)))),
    ]);
    return json({ ok: true, achats: achats[uid] });
  }
  if (request.method === 'DELETE') {
    // ?uid=&pack= : retire un pack débloqué ; avec &demande=1 : refuse seulement la demande
    const uid = url.searchParams.get('uid') || '', pack = url.searchParams.get('pack') || '';
    if (url.searchParams.get('demande') === '1') {
      await env.PACKS.put(CLE_KV_DEMANDES, JSON.stringify(demandes.filter(d => !(estObjet(d) && d.uid === uid && d.pack === pack))));
      return json({ ok: true });
    }
    if (!estObjet(achats[uid])) return json({ erreur: 'INCONNU' }, 404);
    const restants = achatsDe(achats, uid).filter(x => x !== pack);
    if (restants.length) achats[uid].packs = restants; else delete achats[uid];
    await env.PACKS.put(CLE_KV_ACHATS, JSON.stringify(achats));
    return json({ ok: true });
  }
  return json({ erreur: 'METHODE' }, 405);
}

// ---- Vitrine : les packs perso de tout le monde, en image seulement (jamais le lien ni les propriétaires)

const CHAMPS_VITRINE = ['nom', 'image', 'description', 'version', 'taille', 'id', 'performance'];

async function vitrine(env) {
  const { packs } = await lireDonnees(env);
  const liste = packs
    .filter(p => p && typeof p.nom === 'string' && estSorti(p.sortie))
    .map(p => {
      const v = Object.fromEntries(CHAMPS_VITRINE.filter(c => typeof p[c] === 'string' && p[c]).map(c => [c, p[c]]));
      if (Array.isArray(p.galerie)) v.galerie = p.galerie.filter(u => typeof u === 'string').slice(0, 1);
      return v;
    });
  return json({ packs: liste });
}

// ---- Avis : un avis par membre et par pack (note de 1 à 5 + commentaire), modifiable et supprimable

const MAX_AVIS = 200;
const cleAvis = pack => 'avis:' + pack;

async function lireAvis(env, pack) {
  const l = await env.PACKS.get(cleAvis(pack), 'json');
  return Array.isArray(l) ? l : [];
}

function resumeAvis(liste) {
  const n = liste.length;
  const moyenne = n ? Math.round((liste.reduce((s, a) => s + a.note, 0) / n) * 10) / 10 : 0;
  return { nombre: n, moyenne, avis: [...liste].sort((a, b) => b.date - a.date) };
}

async function avis(request, url, env) {
  const pack = url.searchParams.get('pack') || '';
  if (!/^[a-z0-9-]{1,64}$/.test(pack)) return json({ erreur: 'PACK_INVALIDE' }, 400);
  // Seuls les packs du catalogue (qui ont un lien sur le serveur) ont des avis : pas de clés inventées
  const { liens } = await lireDonnees(env);
  if (!Object.prototype.hasOwnProperty.call(liens, pack)) return json({ erreur: 'PACK_INCONNU' }, 404);

  if (request.method === 'GET') return json(resumeAvis(await lireAvis(env, pack)));

  const s = await sessionAJour(request, env);
  if (!s) return json({ erreur: 'SESSION_INVALIDE' }, 401);
  const extra = s.nouveauJeton ? { jeton: s.nouveauJeton } : {};
  let liste = await lireAvis(env, pack);

  if (request.method === 'DELETE') {
    liste = liste.filter(a => a.uid !== s.session.id);
    await env.PACKS.put(cleAvis(pack), JSON.stringify(liste));
    return json({ ...resumeAvis(liste), ...extra });
  }
  if (request.method === 'POST') {
    if (!s.membre) return json({ erreur: 'RESERVE_AUX_MEMBRES', ...extra }, 403);
    let d;
    try { d = await request.json(); } catch { return json({ erreur: 'JSON_INVALIDE' }, 400); }
    const note = Number(d && d.note);
    const texte = typeof (d && d.texte) === 'string' ? d.texte.trim().slice(0, 500) : '';
    if (!Number.isInteger(note) || note < 1 || note > 5) return json({ erreur: 'NOTE_INVALIDE' }, 400);
    const a = { uid: s.session.id, nom: s.session.nom, av: s.session.av || null, note, texte, date: maintenant() };
    liste = [a, ...liste.filter(x => x.uid !== a.uid)].slice(0, MAX_AVIS);
    await env.PACKS.put(cleAvis(pack), JSON.stringify(liste));
    return json({ ...resumeAvis(liste), ...extra });
  }
  return json({ erreur: 'METHODE' }, 405);
}

async function adminAvis(request, url, env) {
  // Modération depuis 7734 Studio : supprimer l'avis d'un membre
  if (!(await egal(request.headers.get('X-Cle-Admin') || '', env.CLE_ADMIN))) return json({ erreur: 'CLE_ADMIN_INVALIDE' }, 403);
  const pack = url.searchParams.get('pack') || '';
  if (!/^[a-z0-9-]{1,64}$/.test(pack)) return json({ erreur: 'PACK_INVALIDE' }, 400);
  if (request.method !== 'DELETE') return json({ erreur: 'METHODE' }, 405);
  const uid = url.searchParams.get('uid') || '';
  const liste = (await lireAvis(env, pack)).filter(a => a.uid !== uid);
  await env.PACKS.put(cleAvis(pack), JSON.stringify(liste));
  return json(resumeAvis(liste));
}

// ---- Commande de pack perso : formulaire de l'appli -> salon Discord (webhook DISCORD_WEBHOOK_COMMANDES)

const DELAI_COMMANDE = 30 * 60;   // une demande par compte toutes les 30 min (anti-spam)
const champ = (d, k, max) => (typeof (d && d[k]) === 'string' ? d[k].replace(/[`@]/g, '').trim().slice(0, max) : '');

async function commande(request, env) {
  if (request.method !== 'POST') return json({ erreur: 'METHODE' }, 405);
  if (!env.DISCORD_WEBHOOK_COMMANDES) return json({ erreur: 'COMMANDES_FERMEES' }, 503);
  const s = await sessionAJour(request, env);
  if (!s) return json({ erreur: 'SESSION_INVALIDE' }, 401);
  const extra = s.nouveauJeton ? { jeton: s.nouveauJeton } : {};
  let d;
  try { d = await request.json(); } catch { return json({ erreur: 'JSON_INVALIDE', ...extra }, 400); }
  const ambiance = champ(d, 'ambiance', 80), style = champ(d, 'style', 40), fps = champ(d, 'fps', 40), message = champ(d, 'message', 1000);
  if (!ambiance || !message) return json({ erreur: 'CHAMPS_MANQUANTS', ...extra }, 400);
  const cle = 'commande:' + s.session.id;
  if (await env.PACKS.get(cle)) return json({ erreur: 'TROP_TOT', ...extra }, 429);

  const r = await fetch(env.DISCORD_WEBHOOK_COMMANDES, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      username: '7734 Commandes',
      allowed_mentions: { parse: [] },   // la mention s'affiche (lien vers le profil) sans notifier personne
      embeds: [{
        title: 'Nouvelle demande de pack perso',
        color: 0x5865F2,
        fields: [
          { name: 'Joueur', value: `<@${s.session.id}> (${s.session.nom})\nID : ${s.session.id}`, inline: false },
          { name: 'Nom du pack', value: ambiance, inline: true },
          { name: 'Style', value: style || '-', inline: true },
          { name: 'FPS', value: fps || '-', inline: true },
          { name: 'Membre du serveur', value: s.membre ? 'Oui' : 'Non', inline: true },
          { name: 'Message', value: message, inline: false },
        ],
        timestamp: new Date().toISOString(),
      }],
    }),
  });
  if (!r.ok) return json({ erreur: 'DISCORD', ...extra }, 502);
  await env.PACKS.put(cle, '1', { expirationTtl: DELAI_COMMANDE });
  return json({ ok: true, ...extra });
}

// ---- Communauté (v2.0) : packs composés par les joueurs à partir du catalogue d'éléments (ids el-...)
//
// Stockage KV :
//   jpack:<id>     le pack complet (source de vérité), avec la liste privée des likes et installations (uids)
//   jmembre:<uid>  ids des packs du membre
//   commu          copie des packs publics (pour lister en une seule lecture)
//   quota:<type>:<uid>  compteur anti-spam
// L'auteur vient toujours de la session Discord, jamais du corps de la requête.

const MAX_PACKS_MEMBRE = 10;
const MAX_ELEMENTS = 150;
const MAX_NOM = 40;
const MAX_DESCRIPTION = 500;
const MAX_CORPS = 16 * 1024;          // octets
const MAX_COMPTEUR = 5000;            // likes ou installations gardés par pack
const CLE_KV_COMMU = 'commu';
const FENETRE_QUOTA = 10 * 60;        // 10 minutes
const QUOTAS = { ecriture: 30, reaction: 60 };   // créer/modifier/supprimer ; liker/installer
const RE_ELEMENT = /^el-[a-z0-9-]{1,60}$/;
const RE_ID_PACK = /^jp-[a-z0-9]{10}$/;
const cleJPack = id => 'jpack:' + id;
const cleMembre = uid => 'jmembre:' + uid;

function nouvelId() {
  const alpha = 'abcdefghijklmnopqrstuvwxyz0123456789';
  return 'jp-' + Array.from(crypto.getRandomValues(new Uint8Array(10)), o => alpha[o % 36]).join('');
}

// Texte d'un joueur : caractères de contrôle retirés, espaces en trop coupés ; null si trop long ou pas une chaîne
function texteJoueur(v, max, multiligne) {
  if (v === undefined || v === null) return '';
  if (typeof v !== 'string') return null;
  let t = v.replace(multiligne ? /[\u0000-\u0009\u000B-\u001F\u007F]/g : /[\u0000-\u001F\u007F]/g, '').trim();
  if (multiligne) t = t.replace(/\n{3,}/g, '\n\n');
  return t.length > max ? null : t;
}

// Validation stricte de la recette envoyée par l'appli. Renvoie { pack } ou { erreur }
function validerRecette(d) {
  if (!estObjet(d)) return { erreur: 'FORMAT_INVALIDE' };
  const nom = texteJoueur(d.nom, MAX_NOM, false);
  if (!nom) return { erreur: 'NOM_INVALIDE' };
  const description = texteJoueur(d.description, MAX_DESCRIPTION, true);
  if (description === null) return { erreur: 'DESCRIPTION_INVALIDE' };
  const el = d.elements;
  if (!Array.isArray(el) || el.length < 1 || el.length > MAX_ELEMENTS) return { erreur: 'ELEMENTS_INVALIDES' };
  if (!el.every(x => typeof x === 'string' && RE_ELEMENT.test(x)) || new Set(el).size !== el.length) return { erreur: 'ELEMENTS_INVALIDES' };
  const option = v => (v === undefined || v === null || v === '' ? null : (typeof v === 'string' && RE_ELEMENT.test(v) ? v : undefined));
  const reshade = option(d.reshade), enb = option(d.enb);
  if (reshade === undefined) return { erreur: 'RESHADE_INVALIDE' };
  if (enb === undefined) return { erreur: 'ENB_INVALIDE' };
  if (d.public !== undefined && typeof d.public !== 'boolean') return { erreur: 'PUBLIC_INVALIDE' };
  return { pack: { nom, description, elements: [...el], reshade, enb, public: d.public === true } };
}

// Ce que voit un joueur : sans les listes d'uids, avec les compteurs et son propre état
function vuePack(p, uid) {
  const likes = Array.isArray(p.likes) ? p.likes : [], installs = Array.isArray(p.installations) ? p.installations : [];
  const v = {
    id: p.id, nom: p.nom, description: p.description, auteur: p.auteur, elements: p.elements, reshade: p.reshade, enb: p.enb,
    public: p.public, cree: p.cree, modifie: p.modifie,
    likes: likes.length, installations: installs.length, aime: likes.includes(uid), installe: installs.includes(uid),
  };
  if (p.modere && p.auteur && p.auteur.id === uid) v.modere = true;
  return v;
}

async function lireJPack(env, id) {
  if (!RE_ID_PACK.test(id)) return null;
  const p = await env.PACKS.get(cleJPack(id), 'json');
  return estObjet(p) ? p : null;
}

async function lireListe(env, cle) {
  const l = await env.PACKS.get(cle, 'json');
  return Array.isArray(l) ? l : [];
}

// Garde la copie "commu" alignée sur le pack (ajout, mise à jour ou retrait)
async function majCommu(env, p, retirerId) {
  let liste = (await lireListe(env, CLE_KV_COMMU)).filter(x => estObjet(x) && x.id !== (p ? p.id : retirerId));
  if (p && p.public && !p.modere) liste = [p, ...liste];
  await env.PACKS.put(CLE_KV_COMMU, JSON.stringify(liste));
}

async function quota(env, type, uid) {
  // Anti-spam simple : au plus QUOTAS[type] actions par fenêtre de 10 minutes et par membre
  const cle = `quota:${type}:${uid}`;
  const q = await env.PACKS.get(cle, 'json');
  const debut = q && q.debut && maintenant() - q.debut < FENETRE_QUOTA ? q.debut : maintenant();
  const n = q && q.debut === debut ? q.n : 0;
  if (n >= QUOTAS[type]) return false;
  await env.PACKS.put(cle, JSON.stringify({ debut, n: n + 1 }), { expirationTtl: FENETRE_QUOTA + 60 });
  return true;
}

async function lireCorps(request) {
  const brut = await request.text();
  if (enc.encode(brut).length > MAX_CORPS) return { erreur: 'TROP_GROS', statut: 413 };
  try { return { d: JSON.parse(brut) }; } catch { return { erreur: 'JSON_INVALIDE', statut: 400 }; }
}

async function mesPacks(request, url, env) {
  const s = await sessionAJour(request, env);
  if (!s) return json({ erreur: 'SESSION_INVALIDE' }, 401);
  const extra = s.nouveauJeton ? { jeton: s.nouveauJeton } : {};
  const uid = s.session.id;
  const auteur = { id: uid, pseudo: s.session.nom, avatar: s.session.av || null };

  if (request.method === 'GET') {
    const ids = await lireListe(env, cleMembre(uid));
    const packs = (await Promise.all(ids.map(id => lireJPack(env, id)))).filter(Boolean);
    return json({ packs: packs.sort((a, b) => b.modifie - a.modifie).map(p => vuePack(p, uid)), max: MAX_PACKS_MEMBRE, ...extra });
  }

  if (request.method === 'DELETE') {
    const id = url.searchParams.get('id') || '';
    const p = await lireJPack(env, id);
    if (!p || !p.auteur || p.auteur.id !== uid) return json({ erreur: 'PACK_INCONNU', ...extra }, 404);
    if (!(await quota(env, 'ecriture', uid))) return json({ erreur: 'TROP_DE_REQUETES', ...extra }, 429);
    await env.PACKS.delete(cleJPack(id));
    await env.PACKS.put(cleMembre(uid), JSON.stringify((await lireListe(env, cleMembre(uid))).filter(x => x !== id)));
    if (p.public) await majCommu(env, null, id);
    return json({ ok: true, ...extra });
  }

  if (request.method !== 'POST' && request.method !== 'PUT') return json({ erreur: 'METHODE', ...extra }, 405);
  if (!s.membre) return json({ erreur: 'RESERVE_AUX_MEMBRES', ...extra }, 403);
  const c = await lireCorps(request);
  if (c.erreur) return json({ erreur: c.erreur, ...extra }, c.statut);
  const v = validerRecette(c.d);
  if (v.erreur) return json({ erreur: v.erreur, ...extra }, 400);

  let p;
  if (request.method === 'POST') {
    const ids = await lireListe(env, cleMembre(uid));
    if (ids.length >= MAX_PACKS_MEMBRE) return json({ erreur: 'TROP_DE_PACKS', max: MAX_PACKS_MEMBRE, ...extra }, 409);
    if (!(await quota(env, 'ecriture', uid))) return json({ erreur: 'TROP_DE_REQUETES', ...extra }, 429);
    p = { id: nouvelId(), ...v.pack, auteur, cree: maintenant(), modifie: maintenant(), likes: [], installations: [] };
    await env.PACKS.put(cleJPack(p.id), JSON.stringify(p));
    await env.PACKS.put(cleMembre(uid), JSON.stringify([...ids, p.id]));
  } else {
    const id = url.searchParams.get('id') || '';
    const ancien = await lireJPack(env, id);
    if (!ancien || !ancien.auteur || ancien.auteur.id !== uid) return json({ erreur: 'PACK_INCONNU', ...extra }, 404);
    if (ancien.modere && v.pack.public) return json({ erreur: 'PACK_MODERE', ...extra }, 403);
    if (!(await quota(env, 'ecriture', uid))) return json({ erreur: 'TROP_DE_REQUETES', ...extra }, 429);
    p = { ...ancien, ...v.pack, auteur, modifie: maintenant() };
    await env.PACKS.put(cleJPack(id), JSON.stringify(p));
  }
  if (p.public || request.method === 'PUT') await majCommu(env, p);
  return json({ pack: vuePack(p, uid), ...extra }, request.method === 'POST' ? 201 : 200);
}

async function communaute(request, url, env, action) {
  const s = await sessionAJour(request, env);
  if (!s) return json({ erreur: 'SESSION_INVALIDE' }, 401);
  const extra = s.nouveauJeton ? { jeton: s.nouveauJeton } : {};
  if (!s.membre) return json({ erreur: 'RESERVE_AUX_MEMBRES', ...extra }, 403);
  const uid = s.session.id;

  if (action === 'liste') {
    if (request.method !== 'GET') return json({ erreur: 'METHODE', ...extra }, 405);
    const liste = (await lireListe(env, CLE_KV_COMMU)).filter(estObjet);
    return json({ packs: liste.sort((a, b) => b.modifie - a.modifie).map(p => vuePack(p, uid)), ...extra });
  }

  // Un pack lisible : public (et pas modéré), ou le sien
  const p = await lireJPack(env, url.searchParams.get('id') || '');
  const lisible = p && ((p.public && !p.modere) || (p.auteur && p.auteur.id === uid));
  if (!lisible) return json({ erreur: 'PACK_INCONNU', ...extra }, 404);

  if (action === 'fiche') {
    if (request.method !== 'GET') return json({ erreur: 'METHODE', ...extra }, 405);
    return json({ pack: vuePack(p, uid), ...extra });
  }

  const champ = action === 'like' ? 'likes' : 'installations';
  const liste = Array.isArray(p[champ]) ? p[champ] : [];
  const deja = liste.includes(uid);
  let nouvelle;
  if (action === 'like' && request.method === 'DELETE') nouvelle = deja ? liste.filter(x => x !== uid) : null;
  else if (request.method === 'POST') nouvelle = deja ? null : [...liste, uid].slice(-MAX_COMPTEUR);
  else return json({ erreur: 'METHODE', ...extra }, 405);

  if (nouvelle) {
    // Seuls les vrais changements comptent dans le quota (un double clic ne coûte rien)
    if (!(await quota(env, 'reaction', uid))) return json({ erreur: 'TROP_DE_REQUETES', ...extra }, 429);
    p[champ] = nouvelle;
    await env.PACKS.put(cleJPack(p.id), JSON.stringify(p));
    if (p.public && !p.modere) await majCommu(env, p);
  }
  const vue = vuePack(p, uid);
  return json({ id: p.id, likes: vue.likes, installations: vue.installations, aime: vue.aime, installe: vue.installe, ...extra });
}

async function adminCommu(request, url, env) {
  // Modération depuis 7734 Studio : lister les packs publics, retirer un pack de la Communauté (ou le supprimer)
  if (!(await egal(request.headers.get('X-Cle-Admin') || '', env.CLE_ADMIN))) return json({ erreur: 'CLE_ADMIN_INVALIDE' }, 403);
  if (request.method === 'GET') {
    const liste = (await lireListe(env, CLE_KV_COMMU)).filter(estObjet);
    return json({ packs: liste.map(p => vuePack(p, '')) });
  }
  if (request.method !== 'DELETE') return json({ erreur: 'METHODE' }, 405);
  const id = url.searchParams.get('id') || '';
  const p = await lireJPack(env, id);
  if (!p) return json({ erreur: 'PACK_INCONNU' }, 404);
  if (url.searchParams.get('supprimer') === '1') {
    await env.PACKS.delete(cleJPack(id));
    if (p.auteur && p.auteur.id) {
      await env.PACKS.put(cleMembre(p.auteur.id), JSON.stringify((await lireListe(env, cleMembre(p.auteur.id))).filter(x => x !== id)));
    }
    await majCommu(env, null, id);
    return json({ ok: true, supprime: true });
  }
  p.public = false; p.modere = true;
  await env.PACKS.put(cleJPack(id), JSON.stringify(p));
  await majCommu(env, null, id);
  return json({ ok: true, retire: true });
}

async function admin(request, env) {
  if (!(await egal(request.headers.get('X-Cle-Admin') || '', env.CLE_ADMIN))) return json({ erreur: 'CLE_ADMIN_INVALIDE' }, 403);
  if (request.method === 'GET') return json({ ...(await lireDonnees(env)), prix: await lireObjet(env, CLE_KV_PRIX) });
  if (request.method === 'PUT') {
    let d;
    try { d = await request.json(); } catch { return json({ erreur: 'JSON_INVALIDE' }, 400); }
    const packsOk = d && Array.isArray(d.packs) && d.packs.every(p => p && typeof p.nom === 'string' && Array.isArray(p.proprietaires));
    const liensOk = d && d.liens && typeof d.liens === 'object' && !Array.isArray(d.liens) && Object.values(d.liens).every(v => typeof v === 'string');
    const sorties = d && d.sorties !== undefined ? d.sorties : {};
    const sortiesOk = estObjet(sorties) && Object.values(sorties).every(v => typeof v === 'string');
    // prix : facultatif (Studio d'avant les VIP) ; absent = prix inchangés
    const prixOk = d.prix === undefined || (estObjet(d.prix) && Object.entries(d.prix).every(([k, v]) => RE_ID_CATALOGUE.test(k) && typeof v === 'string' && v.length <= 30));
    // promos : facultatif ; { idPack: { prix: "2,99 €", fin: date ISO } }
    const promosOk = d.promos === undefined || (estObjet(d.promos) && Object.entries(d.promos).every(([k, v]) =>
      RE_ID_CATALOGUE.test(k) && estObjet(v) && typeof v.prix === 'string' && v.prix.length <= 30 && typeof v.fin === 'string' && !Number.isNaN(Date.parse(v.fin))));
    if (!packsOk || !liensOk || !sortiesOk || !prixOk || !promosOk) return json({ erreur: 'FORMAT_INVALIDE' }, 400);
    await Promise.all([
      env.PACKS.put(CLE_KV_PACKS, JSON.stringify(d.packs)), env.PACKS.put(CLE_KV_LIENS, JSON.stringify(d.liens)),
      env.PACKS.put(CLE_KV_SORTIES, JSON.stringify(sorties)),
      ...(d.prix !== undefined ? [env.PACKS.put(CLE_KV_PRIX, JSON.stringify(prixPublics(d.prix)))] : []),
      ...(d.promos !== undefined ? [env.PACKS.put(CLE_KV_PROMOS, JSON.stringify(d.promos))] : []),
    ]);
    return json({ ok: true, packs: d.packs.length, liens: Object.keys(d.liens).length });
  }
  return json({ erreur: 'METHODE' }, 405);
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    try {
      if (url.pathname === '/connexion' && request.method === 'GET') return await connexion(url, env);
      if (url.pathname === '/retour' && request.method === 'GET') return await retour(url, env);
      if (url.pathname === '/packs' && request.method === 'GET') return await packsDuJoueur(request, env);
      if (url.pathname === '/vitrine' && request.method === 'GET') return await vitrine(env);
      if (url.pathname === '/admin/packs') return await admin(request, env);
      if (url.pathname === '/avis') return await avis(request, url, env);
      if (url.pathname === '/admin/avis') return await adminAvis(request, url, env);
      if (url.pathname === '/commande') return await commande(request, env);
      if (url.pathname === '/mes-packs') return await mesPacks(request, url, env);
      if (url.pathname === '/communaute') return await communaute(request, url, env, 'liste');
      if (url.pathname === '/communaute/pack') return await communaute(request, url, env, 'fiche');
      if (url.pathname === '/communaute/like') return await communaute(request, url, env, 'like');
      if (url.pathname === '/communaute/installation') return await communaute(request, url, env, 'installation');
      if (url.pathname === '/admin/communaute') return await adminCommu(request, url, env);
      if (url.pathname === '/achat') return await achat(request, url, env);
      if (url.pathname === '/telechargement') return await telechargement(request, env);
      if (url.pathname === '/compteurs' && request.method === 'GET') return await compteurs(env);
      if (url.pathname === '/admin/achats') return await adminAchats(request, url, env);
      if (url.pathname === '/paypal/commande') return await paypalCommande(request, url, env);
      if (url.pathname === '/paypal/retour' && request.method === 'GET') return await paypalRetour(url, env);
      if (url.pathname === '/paypal/annule' && request.method === 'GET') return page('Paiement annulé', 'Rien n\'a été payé. Tu peux fermer cet onglet et revenir sur 7734.');
      if (url.pathname === '/') return json({ service: '7734 packs perso', ok: true });
      return json({ erreur: 'INTROUVABLE' }, 404);
    } catch (e) {
      return json({ erreur: 'SERVEUR' }, 500);
    }
  },
};
