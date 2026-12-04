// Usage : node serveur/tests/test_worker.mjs serveur/worker.js
// Test du Worker v2 : Discord et KV simulés
import { pathToFileURL } from 'node:url';
const worker = (await import(pathToFileURL(process.argv[2]).href)).default;

let ok = 0, ko = 0;
const verif = (nom, cond) => { if (cond) { ok++; console.log('  OK   ' + nom); } else { ko++; console.log('  FAIL ' + nom); } };

const stock = new Map();
const env = {
  DISCORD_CLIENT_ID: '111', DISCORD_CLIENT_SECRET: 'secret-discord', DISCORD_SERVEUR_ID: '999',
  CLE_SESSION: 'cle-session-de-test-tres-longue', CLE_ADMIN: 'admin-test',
  PACKS: { get: async (k, t) => { const v = stock.get(k); return v == null ? null : (t === 'json' ? JSON.parse(v) : v); }, put: async (k, v) => { stock.set(k, v); }, delete: async k => { stock.delete(k); } },
};
// Faux Discord : code BON = joueur 42 membre, code AUTRE = joueur 7 non membre
const membres = new Set(['42', '43']);
const avatars = { '42': 'a_ancien', '7': null, '43': null };
const refreshValides = new Map([['rt-42', '42'], ['rt-7', '7']]);
let dernierCorps = null;
const vraiFetch = globalThis.fetch;
globalThis.fetch = async (url, opts = {}) => {
  url = String(url);
  if (url === 'https://discord.com/api/oauth2/token') {
    const p = new URLSearchParams(opts.body.toString()); dernierCorps = p;
    if (p.get('grant_type') === 'authorization_code') {
      const qui = { BON: '42', AUTRE: '7', TROIS: '43' }[p.get('code')];
      if (!qui) return new Response('{}', { status: 400 });
      return new Response(JSON.stringify({ access_token: 'acc-' + qui, refresh_token: 'rt-' + qui }));
    }
    const qui = refreshValides.get(p.get('refresh_token'));
    if (!qui) return new Response('{}', { status: 400 });
    refreshValides.delete(p.get('refresh_token')); refreshValides.set('rt2-' + qui, qui);   // Discord renouvelle le jeton
    return new Response(JSON.stringify({ access_token: 'acc-' + qui, refresh_token: 'rt2-' + qui }));
  }
  const qui = (opts.headers?.Authorization || '').replace('Bearer acc-', '');
  if (url === 'https://discord.com/api/v10/users/@me') return new Response(JSON.stringify({ id: qui, username: 'j' + qui, global_name: 'Joueur ' + qui, avatar: avatars[qui] }));
  if (url === 'https://discord.com/api/v10/users/@me/guilds/999/member') return membres.has(qui) ? new Response('{}') : new Response('{}', { status: 404 });
  return vraiFetch(url, opts);
};
const req = (chemin, init) => worker.fetch(new Request('https://w.test' + chemin, init), env);
const loc = r => new URL(r.headers.get('Location'));
async function connecter(code) {
  const a = loc(await req('/connexion?port=5000&etat=abcdefgh12'));
  const r = await req(`/retour?code=${code}&state=` + encodeURIComponent(a.searchParams.get('state')));
  return { r, jeton: r.status === 302 ? loc(r).searchParams.get('jeton') : null, scope: a.searchParams.get('scope') };
}
const packs = jeton => req('/packs', { headers: { Authorization: 'Bearer ' + jeton } });
const admin = (methode, corps, cleA = 'admin-test') => req('/admin/packs', { method: methode, headers: { 'X-Cle-Admin': cleA, 'Content-Type': 'application/json' }, body: corps ? JSON.stringify(corps) : undefined });

console.log('== Admin');
verif('mauvaise clé refusée', (await admin('GET', null, 'faux')).status === 403);
verif('format invalide refusé', (await admin('PUT', { packs: [], liens: { a: 1 } })).status === 400);
verif('écriture packs + liens', (await admin('PUT', {
  packs: [{ nom: 'Perso 42', lien: 'https://drive/p42', proprietaires: ['42'] }, { nom: 'Perso 7', lien: 'https://drive/p7', proprietaires: ['7'] }],
  liens: { california: 'https://drive/cal', miami: 'https://drive/mia' },
})).status === 200);
const lu = await (await admin('GET')).json();
verif('lecture complète', lu.packs.length === 2 && lu.liens.california === 'https://drive/cal');

console.log('== Connexion');
const m = await connecter('BON');
verif('demande la vérification du serveur Discord', m.scope === 'identify guilds.members.read');
verif('retour vers l\'appli', m.r.status === 302 && loc(m.r).href.startsWith('http://127.0.0.1:5000/retour?'));
const charge = JSON.parse(Buffer.from(m.jeton.split('.')[0], 'base64url').toString());
verif('jeton Discord chiffré dans la session (illisible)', charge.rt && !JSON.stringify(charge).includes('rt-42'));
verif('membre détecté', charge.membre === true);

console.log('== Accès');
let d = await (await packs(m.jeton)).json();
verif('membre : liens de mes packs', d.utilisateur.membre && d.liens.california === 'https://drive/cal' && d.liens.miami);
verif('avatar transmis', d.utilisateur.avatar === 'a_ancien');
verif('membre : seulement son pack perso', d.packs.length === 1 && d.packs[0].nom === 'Perso 42' && !d.packs[0].proprietaires);
const n = await connecter('AUTRE');
d = await (await packs(n.jeton)).json();
verif('non membre : aucun lien de mes packs', !d.utilisateur.membre && Object.keys(d.liens).length === 0);
verif('non membre : reçoit quand même son pack perso', d.packs.length === 1 && d.packs[0].nom === 'Perso 7');
verif('sans jeton : refusé', (await req('/packs')).status === 401);
const [c, s] = m.jeton.split('.');
const faux = Buffer.from(JSON.stringify({ ...charge, id: '7', membre: true })).toString('base64url') + '.' + s;
verif('jeton falsifié (se dire membre) : refusé', (await packs(faux)).status === 401);

console.log('== Revérification après 12 h');
const vraiNow = Date.now;
Date.now = () => vraiNow() + 13 * 3600 * 1000;
membres.delete('42');   // banni ou parti du serveur
avatars['42'] = 'a_nouveau';
let r = await packs(m.jeton);
d = await r.json();
verif('plus membre : liens retirés', r.status === 200 && !d.utilisateur.membre && Object.keys(d.liens).length === 0);
verif('photo de profil mise à jour à la revérification', d.utilisateur.avatar === 'a_nouveau');
verif('nouveau jeton renvoyé à l\'appli', typeof d.jeton === 'string' && d.jeton !== m.jeton);
verif('jeton de rafraîchissement utilisé côté serveur', dernierCorps.get('grant_type') === 'refresh_token' && dernierCorps.get('client_secret') === 'secret-discord');
membres.add('42');
Date.now = () => vraiNow() + 26 * 3600 * 1000;
d = await (await packs(d.jeton)).json();
verif('redevenu membre : liens rendus', d.utilisateur.membre && d.liens.california);
refreshValides.clear();   // accès révoqué dans Discord
Date.now = () => vraiNow() + 40 * 3600 * 1000;
verif('accès révoqué sur Discord : reconnexion demandée', (await packs(d.jeton)).status === 401);
Date.now = () => vraiNow() + 31 * 24 * 3600 * 1000;
verif('session expirée après 30 jours', (await packs(m.jeton)).status === 401);
Date.now = vraiNow;
console.log('== Avis');
const av = (methode, pack, jeton, corps) => req('/avis?pack=' + pack, { method: methode, headers: Object.assign({ 'Content-Type': 'application/json' }, jeton ? { Authorization: 'Bearer ' + jeton } : {}), body: corps ? JSON.stringify(corps) : undefined });
verif('pack inconnu refusé', (await av('GET', 'inexistant')).status === 404);
verif('lecture publique vide', (await (await av('GET', 'california')).json()).nombre === 0);
verif('sans connexion : refusé', (await av('POST', 'california', null, { note: 5, texte: 'x' })).status === 401);
verif('non membre : refusé', (await av('POST', 'california', n.jeton, { note: 5, texte: 'x' })).status === 403);
verif('note invalide refusée', (await av('POST', 'california', m.jeton, { note: 9 })).status === 400);
let ra = await (await av('POST', 'california', m.jeton, { note: 4, texte: '  Super pack !  ' })).json();
verif('membre : avis publié', ra.nombre === 1 && ra.moyenne === 4 && ra.avis[0].texte === 'Super pack !' && ra.avis[0].nom === 'Joueur 42');
ra = await (await av('POST', 'california', m.jeton, { note: 5, texte: 'Encore mieux', })).json();
verif('un seul avis par membre (modifié)', ra.nombre === 1 && ra.moyenne === 5);
ra = await (await av('POST', 'california', m.jeton, { note: 3, texte: 'x'.repeat(900) })).json();
verif('texte limité à 500 caractères', ra.avis[0].texte.length === 500);
verif('admin : mauvaise clé refusée', (await req('/admin/avis?pack=california&uid=42', { method: 'DELETE', headers: { 'X-Cle-Admin': 'faux' } })).status === 403);
ra = await (await req('/admin/avis?pack=california&uid=42', { method: 'DELETE', headers: { 'X-Cle-Admin': 'admin-test' } })).json();
verif('modération : avis supprimé', ra.nombre === 0);
await av('POST', 'miami', m.jeton, { note: 2, texte: 'bof' });
ra = await (await av('DELETE', 'miami', m.jeton)).json();
verif('l\'auteur peut supprimer son avis', ra.nombre === 0);
console.log('== Commande de pack perso');
const cmd = (jeton, corps) => req('/commande', { method: 'POST', headers: { Authorization: 'Bearer ' + jeton, 'Content-Type': 'application/json' }, body: JSON.stringify(corps) });
verif('fermé sans webhook', (await cmd(m.jeton, { ambiance: 'Miami', message: 'salut' })).status === 503);
env.DISCORD_WEBHOOK_COMMANDES = 'https://discord.com/api/webhooks/1/abc';
const envois = [];
const fetchAvant = globalThis.fetch;
globalThis.fetch = async (url, opts = {}) => {
  if (String(url) === env.DISCORD_WEBHOOK_COMMANDES) { envois.push(JSON.parse(opts.body)); return new Response(null, { status: 204 }); }
  return fetchAvant(url, opts);
};
verif('sans session : refusé', (await req('/commande', { method: 'POST', body: '{}' })).status === 401);
verif('champs manquants : refusé', (await cmd(m.jeton, { ambiance: '', message: '' })).status === 400);
let rc = await cmd(m.jeton, { ambiance: 'Los Santos @everyone', style: 'Sombre', fps: 'Max FPS', message: 'Un pack `nuit` très sombre' });
verif('demande envoyée', rc.status === 200 && envois.length === 1);
const e = envois[0];
const champs = Object.fromEntries(e.embeds[0].fields.map(f => [f.name, f.value]));
verif('mention du joueur et ID', champs['Joueur'].includes('<@42>') && champs['Joueur'].includes('42'));
verif('personne n\'est notifié', Array.isArray(e.allowed_mentions.parse) && e.allowed_mentions.parse.length === 0);
verif('@ et ` retirés du texte', !champs['Nom du pack'].includes('@') && !champs['Message'].includes('`'));
verif('membre indiqué', champs['Membre du serveur'] === 'Oui');
verif('deuxième demande trop tôt : refusée', (await cmd(m.jeton, { ambiance: 'X', message: 'Y' })).status === 429 && envois.length === 1);
verif('non membre peut commander', (await cmd(n.jeton, { ambiance: 'Paris', message: 'idée' })).status === 200 && envois.length === 2);
console.log('== Sorties programmées');
const futur = new Date(Date.now() + 86400000).toISOString(), passe = new Date(Date.now() - 60000).toISOString();
verif('sorties invalides refusées', (await admin('PUT', { packs: [], liens: {}, sorties: { a: 1 } })).status === 400);
verif('ancien Studio (sans sorties) accepté', (await admin('PUT', { packs: [], liens: { california: 'https://drive/cal' } })).status === 200);
verif('écriture avec sorties', (await admin('PUT', {
  packs: [{ nom: 'Perso futur', lien: 'x', proprietaires: ['42'], sortie: futur }, { nom: 'Perso brouillon', lien: 'y', proprietaires: ['42'], sortie: 'brouillon' }, { nom: 'Perso sorti', lien: 'z', proprietaires: ['42'], sortie: passe }],
  liens: { california: 'https://drive/cal', mexico: 'https://drive/mex', tokyo: 'https://drive/tok', rome: 'https://drive/rom' },
  sorties: { mexico: futur, tokyo: 'brouillon', rome: passe },
})).status === 200);
d = await (await packs(m.jeton)).json();
verif('lien d\'un pack programmé pas encore donné', !d.liens.mexico);
verif('lien d\'un brouillon pas donné', !d.liens.tokyo);
verif('liens des packs sortis donnés', d.liens.california && d.liens.rome);
verif('pack perso programmé ou brouillon caché', d.packs.length === 1 && d.packs[0].nom === 'Perso sorti');
verif('le Studio relit tout (sorties comprises)', (await (await admin('GET')).json()).sorties.mexico === futur);
console.log('== Communauté : mes packs');
const t = await connecter('TROIS');
const appel = (methode, chemin, jeton, corps) => req(chemin, { method: methode, headers: Object.assign({ 'Content-Type': 'application/json' }, jeton ? { Authorization: 'Bearer ' + jeton } : {}), body: corps === undefined ? undefined : (typeof corps === 'string' ? corps : JSON.stringify(corps)) });
const recette = { nom: '  Nuit à Vinewood  ', description: 'Routes sombres\net néons', elements: ['el-routes-hd', 'el-neons'], reshade: 'el-reshade-nuit', public: false };
verif('sans session : refusé', (await appel('GET', '/mes-packs')).status === 401);
verif('non membre : création refusée', (await appel('POST', '/mes-packs', n.jeton, recette)).status === 403);
let rp = await appel('POST', '/mes-packs', m.jeton, { ...recette, auteur: { id: '7', pseudo: 'Usurpateur' }, id: 'jp-aaaaaaaaaa', likes: ['1', '2'] });
let jp = await rp.json();
verif('création : 201 et id généré par le serveur', rp.status === 201 && /^jp-[a-z0-9]{10}$/.test(jp.pack.id) && jp.pack.id !== 'jp-aaaaaaaaaa');
verif('auteur pris de la session, jamais du client', jp.pack.auteur.id === '42' && jp.pack.auteur.pseudo === 'Joueur 42');
verif('compteurs non falsifiables à la création', jp.pack.likes === 0 && jp.pack.installations === 0);
verif('nom nettoyé, description gardée, enb absent = null', jp.pack.nom === 'Nuit à Vinewood' && jp.pack.description === 'Routes sombres\net néons' && jp.pack.enb === null);
const idPrive = jp.pack.id;
const invalide = async (corps, code) => { const r = await appel('POST', '/mes-packs', m.jeton, corps); return r.status === 400 && (await r.json()).erreur === code; };
verif('nom vide refusé', await invalide({ ...recette, nom: '   ' }, 'NOM_INVALIDE'));
verif('nom trop long refusé', await invalide({ ...recette, nom: 'x'.repeat(41) }, 'NOM_INVALIDE'));
verif('description trop longue refusée', await invalide({ ...recette, description: 'x'.repeat(501) }, 'DESCRIPTION_INVALIDE'));
verif('aucun élément refusé', await invalide({ ...recette, elements: [] }, 'ELEMENTS_INVALIDES'));
verif('id d\'élément hors format refusé', await invalide({ ...recette, elements: ['routes'] }, 'ELEMENTS_INVALIDES'));
verif('majuscules ou caractères spéciaux refusés', await invalide({ ...recette, elements: ['el-Routes'] }, 'ELEMENTS_INVALIDES') && await invalide({ ...recette, elements: ['el-a/../b'] }, 'ELEMENTS_INVALIDES'));
verif('doublon d\'élément refusé', await invalide({ ...recette, elements: ['el-a', 'el-a'] }, 'ELEMENTS_INVALIDES'));
verif('trop d\'éléments refusé', await invalide({ ...recette, elements: Array.from({ length: 151 }, (_, i) => 'el-e' + i) }, 'ELEMENTS_INVALIDES'));
verif('reshade hors format refusé', await invalide({ ...recette, reshade: 'http://x' }, 'RESHADE_INVALIDE'));
verif('enb hors format refusé', await invalide({ ...recette, enb: 5 }, 'ENB_INVALIDE'));
verif('public non booléen refusé', await invalide({ ...recette, public: 'oui' }, 'PUBLIC_INVALIDE'));
verif('JSON cassé refusé', (await appel('POST', '/mes-packs', m.jeton, '{pas du json')).status === 400);
verif('corps trop gros refusé', (await appel('POST', '/mes-packs', m.jeton, { ...recette, bourrage: 'x'.repeat(20000) })).status === 413);
rp = await appel('POST', '/mes-packs', m.jeton, { ...recette, nom: 'Soleil', public: true, enb: 'el-enb-soleil' });
const idPublic = (await rp.json()).pack.id;
let mp = await (await appel('GET', '/mes-packs', m.jeton)).json();
verif('mes packs : privés compris', mp.packs.length === 2 && mp.packs.some(p => p.id === idPrive && !p.public) && mp.max === 10);
verif('un autre membre ne voit pas mes packs', (await (await appel('GET', '/mes-packs', t.jeton)).json()).packs.length === 0);

console.log('== Communauté : liste et fiche');
verif('non membre : liste refusée', (await appel('GET', '/communaute', n.jeton)).status === 403);
let lc = await (await appel('GET', '/communaute', t.jeton)).json();
verif('seuls les packs publics sont listés', lc.packs.length === 1 && lc.packs[0].id === idPublic && lc.packs[0].elements.length === 2);
verif('liste sans les uids des likes', !JSON.stringify(lc).includes('"likes":[') && lc.packs[0].likes === 0);
verif('fiche publique lisible', (await (await appel('GET', '/communaute/pack?id=' + idPublic, t.jeton)).json()).pack.nom === 'Soleil');
verif('fiche privée d\'un autre : introuvable', (await appel('GET', '/communaute/pack?id=' + idPrive, t.jeton)).status === 404);
verif('fiche privée de l\'auteur : lisible', (await appel('GET', '/communaute/pack?id=' + idPrive, m.jeton)).status === 200);
verif('id inventé : introuvable', (await appel('GET', '/communaute/pack?id=../commu', t.jeton)).status === 404);

console.log('== Communauté : modifier, publier, supprimer');
verif('modifier le pack d\'un autre : refusé', (await appel('PUT', '/mes-packs?id=' + idPrive, t.jeton, recette)).status === 404);
rp = await appel('PUT', '/mes-packs?id=' + idPrive, m.jeton, { ...recette, nom: 'Nuit 2', public: true });
jp = await rp.json();
verif('publier son pack', rp.status === 200 && jp.pack.public && jp.pack.nom === 'Nuit 2' && jp.pack.cree <= jp.pack.modifie);
lc = await (await appel('GET', '/communaute', t.jeton)).json();
verif('pack publié visible dans la Communauté', lc.packs.length === 2 && lc.packs.some(p => p.id === idPrive && p.nom === 'Nuit 2'));
await appel('PUT', '/mes-packs?id=' + idPrive, m.jeton, { ...recette, public: false });
lc = await (await appel('GET', '/communaute', t.jeton)).json();
verif('repasser en privé le retire de la Communauté', lc.packs.length === 1 && lc.packs[0].id === idPublic);
verif('supprimer le pack d\'un autre : refusé', (await appel('DELETE', '/mes-packs?id=' + idPublic, t.jeton)).status === 404);

console.log('== Communauté : likes et installations');
let rl = await (await appel('POST', '/communaute/like?id=' + idPublic, t.jeton)).json();
verif('like', rl.likes === 1 && rl.aime === true);
rl = await (await appel('POST', '/communaute/like?id=' + idPublic, t.jeton)).json();
verif('un seul like par membre', rl.likes === 1);
await appel('POST', '/communaute/like?id=' + idPublic, m.jeton);
let fiche = (await (await appel('GET', '/communaute/pack?id=' + idPublic, t.jeton)).json()).pack;
verif('likes visibles sur la fiche', fiche.likes === 2 && fiche.aime === true);
rl = await (await appel('DELETE', '/communaute/like?id=' + idPublic, t.jeton)).json();
verif('retirer son like', rl.likes === 1 && rl.aime === false);
verif('non membre : like refusé', (await appel('POST', '/communaute/like?id=' + idPublic, n.jeton)).status === 403);
verif('like d\'un pack privé d\'un autre : refusé', (await appel('POST', '/communaute/like?id=' + idPrive, t.jeton)).status === 404);
let ri = await (await appel('POST', '/communaute/installation?id=' + idPublic, t.jeton)).json();
verif('installation comptée', ri.installations === 1 && ri.installe === true);
ri = await (await appel('POST', '/communaute/installation?id=' + idPublic, t.jeton)).json();
verif('une seule installation par membre', ri.installations === 1);
verif('installation : pas de DELETE', (await appel('DELETE', '/communaute/installation?id=' + idPublic, t.jeton)).status === 405);
lc = await (await appel('GET', '/communaute', t.jeton)).json();
verif('likes et installations dans la liste', lc.packs[0].likes === 1 && lc.packs[0].installations === 1 && lc.packs[0].installe && !lc.packs[0].aime);

console.log('== Communauté : limites');
for (let i = 0; i < 8; i++) await appel('POST', '/mes-packs', m.jeton, { ...recette, nom: 'Pack ' + i });
rp = await appel('POST', '/mes-packs', m.jeton, recette);
verif('10 packs max par membre', rp.status === 409 && (await rp.json()).erreur === 'TROP_DE_PACKS');
let spam = 0;
for (let i = 0; i < 70; i++) { const r = await appel(i % 2 ? 'DELETE' : 'POST', '/communaute/like?id=' + idPublic, t.jeton); if (r.status === 429) spam++; }
verif('anti-spam des likes (429 après 60 actions en 10 min)', spam > 0);
Date.now = () => vraiNow() + 11 * 60 * 1000;
verif('quota rendu après 10 min', (await appel('POST', '/communaute/like?id=' + idPublic, t.jeton)).status === 200);
Date.now = vraiNow;

console.log('== Communauté : modération');
const adm = (methode, chemin, cleA = 'admin-test') => req(chemin, { method: methode, headers: { 'X-Cle-Admin': cleA } });
verif('admin : mauvaise clé refusée', (await adm('DELETE', '/admin/communaute?id=' + idPublic, 'faux')).status === 403);
verif('admin : liste des packs publics', (await (await adm('GET', '/admin/communaute')).json()).packs.length === 1);
verif('admin : retirer un pack public', (await (await adm('DELETE', '/admin/communaute?id=' + idPublic)).json()).retire === true);
verif('pack retiré absent de la Communauté', (await (await appel('GET', '/communaute', t.jeton)).json()).packs.length === 0);
verif('pack retiré : fiche introuvable pour les autres', (await appel('GET', '/communaute/pack?id=' + idPublic, t.jeton)).status === 404);
const vueAuteur = (await (await appel('GET', '/communaute/pack?id=' + idPublic, m.jeton)).json()).pack;
verif('l\'auteur le garde, marqué modéré', vueAuteur && vueAuteur.modere === true && vueAuteur.public === false);
verif('republier un pack modéré : refusé', (await appel('PUT', '/mes-packs?id=' + idPublic, m.jeton, { ...recette, public: true })).status === 403);
verif('admin : suppression complète', (await (await adm('DELETE', '/admin/communaute?id=' + idPublic + '&supprimer=1')).json()).supprime === true);
mp = await (await appel('GET', '/mes-packs', m.jeton)).json();
verif('pack supprimé retiré de mes packs', mp.packs.length === 9 && !mp.packs.some(p => p.id === idPublic));
verif('l\'auteur supprime son pack', (await (await appel('DELETE', '/mes-packs?id=' + idPrive, m.jeton)).json()).ok === true);
verif('pack supprimé : introuvable', (await appel('GET', '/communaute/pack?id=' + idPrive, m.jeton)).status === 404);
verif('routes existantes intactes', (await packs(m.jeton)).status === 200 && (await req('/')).status === 200);
console.log(`RESULTAT : ${ok} OK, ${ko} FAIL`);
