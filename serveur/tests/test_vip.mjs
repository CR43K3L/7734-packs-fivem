// Usage : node serveur/tests/test_vip.mjs serveur/worker.js
// Test des VIP, packs payants et compteurs de téléchargements : Discord et KV simulés
import { pathToFileURL } from 'node:url';
const worker = (await import(pathToFileURL(process.argv[2]).href)).default;

let ok = 0, ko = 0;
const verif = (nom, cond) => { if (cond) { ok++; console.log('  OK   ' + nom); } else { ko++; console.log('  FAIL ' + nom); } };

const stock = new Map();
const env = {
  DISCORD_CLIENT_ID: '111', DISCORD_CLIENT_SECRET: 'secret-discord', DISCORD_SERVEUR_ID: '999', DISCORD_ROLE_VIP: '555',
  CLE_SESSION: 'cle-session-de-test-tres-longue', CLE_ADMIN: 'admin-test',
  PACKS: { get: async (k, t) => { const v = stock.get(k); return v == null ? null : (t === 'json' ? JSON.parse(v) : v); }, put: async (k, v) => { stock.set(k, v); }, delete: async k => { stock.delete(k); } },
};
// Joueurs (ids Discord à 18 chiffres) : VIP (rôle 555), MEMBRE (sans rôle), DEHORS (pas sur le serveur)
const VIP = '100000000000000001', MEMBRE = '100000000000000002', DEHORS = '100000000000000003';
const roles = { [VIP]: ['555', '777'], [MEMBRE]: ['777'] };
const COMMU = '100000000000000004';
const commu = { [COMMU]: ['555'], [VIP]: [] };   // serveur communauté 888 : même id de rôle que le VIP, ne doit rien donner
const codes = { V: VIP, M: MEMBRE, D: DEHORS, C: COMMU };
const webhooks = [];
const vraiFetch = globalThis.fetch;
globalThis.fetch = async (url, opts = {}) => {
  url = String(url);
  if (url === 'https://discord.com/api/oauth2/token') {
    const p = new URLSearchParams(opts.body.toString());
    const qui = p.get('grant_type') === 'authorization_code' ? codes[p.get('code')] : (p.get('refresh_token') || '').replace(/^rt-/, '');
    if (!qui) return new Response('{}', { status: 400 });
    return new Response(JSON.stringify({ access_token: 'acc-' + qui, refresh_token: 'rt-' + qui }));
  }
  const qui = (opts.headers?.Authorization || '').replace('Bearer acc-', '');
  if (url === 'https://discord.com/api/v10/users/@me') return new Response(JSON.stringify({ id: qui, username: 'j' + qui, global_name: 'Joueur ' + qui.slice(-1), avatar: null }));
  if (url === 'https://discord.com/api/v10/users/@me/guilds/999/member') return roles[qui] ? new Response(JSON.stringify({ roles: roles[qui] })) : new Response('{}', { status: 404 });
  if (url === 'https://discord.com/api/v10/users/@me/guilds/888/member') return commu[qui] ? new Response(JSON.stringify({ roles: commu[qui] })) : new Response('{}', { status: 404 });
  if (url === 'https://webhook.test') { webhooks.push(JSON.parse(opts.body)); return new Response('', { status: 204 }); }
  return vraiFetch(url, opts);
};
const req = (chemin, init) => worker.fetch(new Request('https://w.test' + chemin, init), env);
const loc = r => new URL(r.headers.get('Location'));
async function connecter(code) {
  const a = loc(await req('/connexion?port=5000&etat=abcdefgh12'));
  const r = await req(`/retour?code=${code}&state=` + encodeURIComponent(a.searchParams.get('state')));
  return loc(r).searchParams.get('jeton');
}
const auth = j => ({ Authorization: 'Bearer ' + j, 'Content-Type': 'application/json' });
const packs = async j => (await req('/packs', { headers: auth(j) })).json();
const adminPacks = (methode, corps) => req('/admin/packs', { method: methode, headers: { 'X-Cle-Admin': 'admin-test', 'Content-Type': 'application/json' }, body: corps ? JSON.stringify(corps) : undefined });
const adminAchats = (methode, chemin = '', corps) => req('/admin/achats' + chemin, { method: methode, headers: { 'X-Cle-Admin': 'admin-test', 'Content-Type': 'application/json' }, body: corps ? JSON.stringify(corps) : undefined });
const charge = j => JSON.parse(Buffer.from(j.split('.')[0], 'base64url').toString());

console.log('== Catalogue : un pack gratuit, un pack payant');
verif('prix trop long refusé', (await adminPacks('PUT', { packs: [], liens: {}, prix: { miami: 'x'.repeat(31) } })).status === 400);
verif('écriture avec prix', (await adminPacks('PUT', { packs: [], liens: { california: 'https://drive/cal', miami: 'https://drive/mia' }, prix: { miami: '4,99 €', vide: '' } })).status === 200);
verif('prix relus par le Studio (vides retirés)', JSON.stringify((await (await adminPacks('GET')).json()).prix) === '{"miami":"4,99 €"}');
verif('Studio sans prix : prix gardés', (await adminPacks('PUT', { packs: [], liens: { california: 'https://drive/cal', miami: 'https://drive/mia' } })).status === 200
  && (await (await adminPacks('GET')).json()).prix.miami === '4,99 €');

console.log('== VIP');
const jv = await connecter('V');
verif('rôle VIP détecté à la connexion', charge(jv).vip === true && charge(jv).membre === true);
let d = await packs(jv);
verif('VIP : lien du pack payant', d.utilisateur.vip === true && d.liens.miami === 'https://drive/mia' && d.acces.miami === 'vip');
verif('VIP : pack gratuit aussi', d.liens.california && d.acces.california === 'gratuit');

console.log('== Membre sans rôle');
const jm = await connecter('M');
verif('membre non VIP', charge(jm).vip === false && charge(jm).membre === true);
d = await packs(jm);
verif('membre : pack gratuit donné', d.liens.california === 'https://drive/cal' && d.acces.california === 'gratuit');
verif('membre : pack payant sans lien', !d.liens.miami && d.acces.miami === 'payant' && d.prix.miami === '4,99 €');

console.log('== Pas sur le serveur');
const jd = await connecter('D');
d = await packs(jd);
verif('hors serveur : aucun lien', Object.keys(d.liens).length === 0 && d.utilisateur.vip === false);
verif('hors serveur : demande d\'achat refusée', (await req('/achat', { method: 'POST', headers: auth(jd), body: JSON.stringify({ pack: 'miami' }) })).status === 403);

console.log('== Demande d\'achat');
verif('pack gratuit : pas de demande', (await req('/achat', { method: 'POST', headers: auth(jm), body: JSON.stringify({ pack: 'california' }) })).status === 400);
verif('pack inconnu refusé', (await req('/achat', { method: 'POST', headers: auth(jm), body: JSON.stringify({ pack: '../x' }) })).status === 404);
verif('VIP : déjà débloqué', (await req('/achat', { method: 'POST', headers: auth(jv), body: JSON.stringify({ pack: 'miami' }) })).status === 409);
verif('sans webhook : demande enregistrée', (await req('/achat', { method: 'POST', headers: auth(jm), body: JSON.stringify({ pack: 'miami' }) })).status === 201);
verif('double demande : pas de doublon', (await (await req('/achat', { method: 'POST', headers: auth(jm), body: JSON.stringify({ pack: 'miami' }) })).json()).deja === true);
d = await packs(jm);
verif('le joueur voit sa demande en attente', d.demandes.length === 1 && d.demandes[0] === 'miami' && !d.liens.miami);
let a = await (await adminAchats('GET')).json();
verif('Studio : demande listée', a.demandes.length === 1 && a.demandes[0].uid === MEMBRE && a.demandes[0].pack === 'miami' && a.role_vip === true);
verif('Studio : mauvaise clé refusée', (await req('/admin/achats', { headers: { 'X-Cle-Admin': 'faux' } })).status === 403);
verif('annuler sa demande', (await req('/achat?pack=miami', { method: 'DELETE', headers: auth(jm) })).status === 200
  && (await (await adminAchats('GET')).json()).demandes.length === 0);
env.DISCORD_WEBHOOK_COMMANDES = 'https://webhook.test';
await req('/achat', { method: 'POST', headers: auth(jm), body: JSON.stringify({ pack: 'miami' }) });
verif('webhook prévenu, sans mention qui notifie', webhooks.length === 1 && webhooks[0].allowed_mentions.parse.length === 0 && JSON.stringify(webhooks[0]).includes(MEMBRE));

console.log('== Déblocage dans le Studio');
verif('id invalide refusé', (await adminAchats('POST', '', { uid: 'abc', pack: 'miami' })).status === 400);
verif('débloquer', (await adminAchats('POST', '', { uid: MEMBRE, pack: 'miami' })).status === 200);
a = await (await adminAchats('GET')).json();
verif('demande retirée, achat gardé avec le nom', a.demandes.length === 0 && a.achats[MEMBRE].packs[0] === 'miami' && a.achats[MEMBRE].nom === 'Joueur 2');
d = await packs(jm);
verif('membre : lien après déblocage', d.liens.miami === 'https://drive/mia' && d.acces.miami === 'achete' && d.demandes.length === 0);
verif('retirer l\'accès', (await adminAchats('DELETE', `?uid=${MEMBRE}&pack=miami`)).status === 200);
d = await packs(jm);
verif('lien retiré', !d.liens.miami && d.acces.miami === 'payant');
await req('/achat', { method: 'POST', headers: auth(jm), body: JSON.stringify({ pack: 'miami' }) });
verif('refuser une demande', (await adminAchats('DELETE', `?uid=${MEMBRE}&pack=miami&demande=1`)).status === 200
  && (await (await adminAchats('GET')).json()).demandes.length === 0);

console.log('== Rôle VIP retiré sur Discord');
roles[VIP] = ['777'];
const vraiNow = Date.now;
Date.now = () => vraiNow() + 13 * 3600 * 1000;
const rep = await (await req('/packs', { headers: auth(jv) })).json();
Date.now = vraiNow;
verif('après revérification : plus VIP, plus de lien payant', rep.utilisateur.vip === false && !rep.liens.miami && rep.jeton);

console.log('== Compteurs de téléchargements');
verif('pack inconnu refusé', (await req('/telechargement', { method: 'POST', headers: auth(jm), body: JSON.stringify({ pack: 'inconnu' }) })).status === 404);
verif('installation comptée', (await (await req('/telechargement', { method: 'POST', headers: auth(jm), body: JSON.stringify({ pack: 'california' }) })).json()).telechargements === 1);
verif('même joueur : compté une fois', (await (await req('/telechargement', { method: 'POST', headers: auth(jm), body: JSON.stringify({ pack: 'california' }) })).json()).telechargements === 1);
await req('/telechargement', { method: 'POST', headers: auth(jv), body: JSON.stringify({ pack: 'california' }) });
const cpt = await (await req('/compteurs')).json();
verif('compteurs publics, sans les ids', cpt.telechargements.california === 2 && !JSON.stringify(cpt).includes(MEMBRE));
verif('sans session : refusé', (await req('/telechargement', { method: 'POST', body: '{"pack":"california"}' })).status === 401);

console.log('== Serveur communauté');
const jc0 = await connecter('C');
verif('sans DISCORD_SERVEUR_COMMU_ID : pas membre', charge(jc0).membre === false);
env.DISCORD_SERVEUR_COMMU_ID = '888';
const jc = await connecter('C');
verif('membre du serveur communauté : accès, jamais VIP', charge(jc).membre === true && charge(jc).vip === false);
d = await packs(jc);
verif('communauté : pack gratuit donné, payant à acheter', d.liens.california === 'https://drive/cal' && d.acces.miami === 'payant');
verif('communauté : demande d\'achat acceptée', (await req('/achat', { method: 'POST', headers: auth(jc), body: JSON.stringify({ pack: 'miami' }) })).status === 201);
roles[VIP] = ['555'];
verif('VIP du serveur privé : reste VIP', charge(await connecter('V')).vip === true);
verif('hors des deux serveurs : pas membre', charge(await connecter('D')).membre === false);
delete env.DISCORD_SERVEUR_COMMU_ID;

console.log(`RESULTAT : ${ok} OK, ${ko} FAIL`);
process.exit(ko ? 1 : 0);
