// Serveur de 7734 (Cloudflare Worker) : connexion Discord et accès aux packs.
//
// - Mes packs : le catalogue (noms, images, descriptions) est public dans packs.json, mais les liens Google Drive
//   sont ici et ne sont donnés qu'aux membres du serveur Discord.
// - Packs perso : entièrement ici, donnés seulement aux comptes Discord autorisés.
// - L'appartenance au serveur Discord est revérifiée toutes les 12 h : un membre parti ou banni perd l'accès.
//
// Routes : /connexion -> Discord -> /retour (renvoie un jeton à l'appli), /packs (joueur), /admin/packs (7734 Studio)
//
// Réglages Cloudflare (Settings > Variables and Secrets) :
//   DISCORD_CLIENT_ID      identifiant de l'application Discord (texte)
//   DISCORD_SERVEUR_ID     identifiant de ton serveur Discord (texte)
//   DISCORD_CLIENT_SECRET  secret de l'application Discord (secret)
//   CLE_SESSION            longue chaîne aléatoire qui signe et chiffre les jetons (secret)
//   CLE_ADMIN              mot de passe de 7734 Studio (secret)
// Liaison KV (Bindings) : PACKS

const DISCORD_AUTORISATION = 'https://discord.com/oauth2/authorize';
const DISCORD_JETON = 'https://discord.com/api/oauth2/token';
const DISCORD_API = 'https://discord.com/api/v10';
const CLE_KV_PACKS = 'packs_perso';
const CLE_KV_LIENS = 'liens';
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

async function lireDonnees(env) {
  const [packs, liens] = await Promise.all([env.PACKS.get(CLE_KV_PACKS, 'json'), env.PACKS.get(CLE_KV_LIENS, 'json')]);
  return { packs: Array.isArray(packs) ? packs : [], liens: liens && typeof liens === 'object' && !Array.isArray(liens) ? liens : {} };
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
  // 200 = membre du serveur ; toute autre réponse (absent, banni, erreur) = pas d'accès
  const r = await fetch(`${DISCORD_API}/users/@me/guilds/${env.DISCORD_SERVEUR_ID}/member`, { headers: { Authorization: 'Bearer ' + accessToken } });
  return r.ok;
}

async function nouvelleSession(env, utilisateur, membre, refreshToken, exp) {
  return signer({
    t: 'session', id: String(utilisateur.id), nom: utilisateur.nom, av: utilisateur.av || null, membre: !!membre, verifie: maintenant(),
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
  const membre = await estMembre(env, jetons.access_token);

  // L'appli reçoit un jeton 7734 signé ; le jeton de rafraîchissement Discord y est chiffré (illisible pour l'appli)
  const jeton = await nouvelleSession(env, { id: u.id, nom: u.global_name || u.username, av: u.avatar }, membre, jetons.refresh_token);
  const vers = new URL(`http://127.0.0.1:${state.port}/retour`);
  vers.searchParams.set('jeton', jeton);
  vers.searchParams.set('etat', state.etat);
  return Response.redirect(vers.toString(), 302);
}

async function packsDuJoueur(request, env) {
  const auth = request.headers.get('Authorization') || '';
  const session = await verifier(auth.replace(/^Bearer\s+/i, ''), env.CLE_SESSION);
  if (!session || session.t !== 'session') return json({ erreur: 'SESSION_INVALIDE' }, 401);

  // Revérification périodique de l'appartenance au serveur Discord (sans rien stocker côté serveur)
  let membre = !!session.membre;
  let nouveauJeton = null;
  if (maintenant() - (session.verifie || 0) > REVERIFICATION) {
    const rt = session.rt ? await dechiffrer(session.rt, env.CLE_SESSION) : null;
    const jetons = rt ? await demanderJeton(env, { grant_type: 'refresh_token', refresh_token: rt }) : null;
    if (!jetons || !jetons.access_token) return json({ erreur: 'SESSION_INVALIDE' }, 401);   // accès retiré sur Discord : reconnexion
    membre = await estMembre(env, jetons.access_token);
    // Profil relu au passage : nom et photo de profil à jour s'ils ont changé sur Discord
    let profil = session;
    const moi = await fetch(`${DISCORD_API}/users/@me`, { headers: { Authorization: 'Bearer ' + jetons.access_token } });
    if (moi.ok) { const u = await moi.json(); profil = { id: session.id, nom: u.global_name || u.username, av: u.avatar }; }
    nouveauJeton = await nouvelleSession(env, profil, membre, jetons.refresh_token || rt, session.exp);
    session.nom = profil.nom; session.av = profil.av;
  }

  const { packs, liens } = await lireDonnees(env);
  const siens = packs
    .filter(p => Array.isArray(p.proprietaires) && p.proprietaires.map(String).includes(session.id))
    .map(({ proprietaires, ...reste }) => reste);   // la liste des autres propriétaires n'est jamais envoyée
  const reponse = { utilisateur: { id: session.id, nom: session.nom, avatar: session.av || null, membre }, packs: siens, liens: membre ? liens : {} };
  if (nouveauJeton) reponse.jeton = nouveauJeton;
  return json(reponse);
}

async function admin(request, env) {
  if (!(await egal(request.headers.get('X-Cle-Admin') || '', env.CLE_ADMIN))) return json({ erreur: 'CLE_ADMIN_INVALIDE' }, 403);
  if (request.method === 'GET') return json(await lireDonnees(env));
  if (request.method === 'PUT') {
    let d;
    try { d = await request.json(); } catch { return json({ erreur: 'JSON_INVALIDE' }, 400); }
    const packsOk = d && Array.isArray(d.packs) && d.packs.every(p => p && typeof p.nom === 'string' && Array.isArray(p.proprietaires));
    const liensOk = d && d.liens && typeof d.liens === 'object' && !Array.isArray(d.liens) && Object.values(d.liens).every(v => typeof v === 'string');
    if (!packsOk || !liensOk) return json({ erreur: 'FORMAT_INVALIDE' }, 400);
    await Promise.all([env.PACKS.put(CLE_KV_PACKS, JSON.stringify(d.packs)), env.PACKS.put(CLE_KV_LIENS, JSON.stringify(d.liens))]);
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
      if (url.pathname === '/admin/packs') return await admin(request, env);
      if (url.pathname === '/') return json({ service: '7734 packs perso', ok: true });
      return json({ erreur: 'INTROUVABLE' }, 404);
    } catch (e) {
      return json({ erreur: 'SERVEUR' }, 500);
    }
  },
};
