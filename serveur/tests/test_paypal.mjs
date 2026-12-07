// Usage : node serveur/tests/test_paypal.mjs serveur/worker.js
// Test du paiement PayPal (déblocage immédiat) et des promos : Discord, PayPal et KV simulés
import { pathToFileURL } from 'node:url';
const worker = (await import(pathToFileURL(process.argv[2]).href)).default;

let ok = 0, ko = 0;
const verif = (nom, cond) => { if (cond) { ok++; console.log('  OK   ' + nom); } else { ko++; console.log('  FAIL ' + nom); } };

const stock = new Map();
const env = {
  DISCORD_CLIENT_ID: '111', DISCORD_CLIENT_SECRET: 'secret-discord', DISCORD_SERVEUR_ID: '999', DISCORD_ROLE_VIP: '555',
  CLE_SESSION: 'cle-session-de-test-tres-longue', CLE_ADMIN: 'admin-test',
  PAYPAL_CLIENT_ID: 'pp-id', PAYPAL_SECRET: 'pp-secret',
  PACKS: { get: async (k, t) => { const v = stock.get(k); return v == null ? null : (t === 'json' ? JSON.parse(v) : v); }, put: async (k, v) => { stock.set(k, v); }, delete: async k => { stock.delete(k); } },
};
const VIP = '100000000000000001', MEMBRE = '100000000000000002', AUTRE = '100000000000000004';
const roles = { [VIP]: ['555'], [MEMBRE]: [], [AUTRE]: [] };
const codes = { V: VIP, M: MEMBRE, A: AUTRE };

// Faux PayPal : commandes en mémoire. approuver(id) simule le joueur qui paie.
const commandes = new Map();
let nCaptures = 0, montantCapture = null, dernierCreer = null, dernieresEntetes = null;
const approuver = id => { commandes.get(id).status = 'APPROVED'; };
const vraiFetch = globalThis.fetch;
const repJson = (d, s = 200) => new Response(JSON.stringify(d), { status: s });
globalThis.fetch = async (url, opts = {}) => {
  url = String(url);
  if (url.startsWith('https://api-m.sandbox.paypal.com')) {
    const chemin = url.slice('https://api-m.sandbox.paypal.com'.length);
    if (chemin === '/v1/oauth2/token') {
      const ok = opts.headers.Authorization === 'Basic ' + btoa('pp-id:pp-secret') && opts.body === 'grant_type=client_credentials';
      return ok ? repJson({ access_token: 'A21', token_type: 'Bearer', expires_in: 30000 }) : repJson({ error: 'invalid_client' }, 401);
    }
    if (opts.headers.Authorization !== 'Bearer A21') return repJson({}, 401);
    dernieresEntetes = opts.headers;
    if (chemin === '/v2/checkout/orders' && opts.method === 'POST') {
      const b = JSON.parse(opts.body); dernierCreer = b;
      const id = 'ORD' + (commandes.size + 1) + 'X';
      commandes.set(id, { id, status: 'PAYER_ACTION_REQUIRED', pu: b.purchase_units[0], captures: [] });
      return repJson({ id, status: 'PAYER_ACTION_REQUIRED', links: [{ href: 'https://www.sandbox.paypal.com/checkoutnow?token=' + id, rel: 'payer-action', method: 'GET' }] });
    }
    const m = /^\/v2\/checkout\/orders\/([A-Z0-9]+)(\/capture)?$/.exec(chemin);
    const c = m && commandes.get(m[1]);
    if (!c) return repJson({ name: 'RESOURCE_NOT_FOUND' }, 404);
    const vue = () => ({ id: c.id, status: c.status, purchase_units: [{ reference_id: c.pu.reference_id, payments: { captures: c.captures } }] });
    if (!m[2]) return repJson(vue());
    if (c.status === 'COMPLETED') return repJson({ name: 'UNPROCESSABLE_ENTITY', details: [{ issue: 'ORDER_ALREADY_CAPTURED' }] }, 422);
    if (c.status !== 'APPROVED') return repJson({ name: 'UNPROCESSABLE_ENTITY', details: [{ issue: 'ORDER_NOT_APPROVED' }] }, 422);
    nCaptures++;
    c.status = 'COMPLETED';
    c.captures = [{ id: 'CAP1', status: c.capStatus || 'COMPLETED', amount: { currency_code: 'EUR', value: montantCapture || c.pu.amount.value } }];
    if (c.capStatus === 'PENDING') c.status = 'COMPLETED';
    return repJson(vue(), 201);
  }
  if (url === 'https://discord.com/api/oauth2/token') {
    const p = new URLSearchParams(opts.body.toString());
    const qui = p.get('grant_type') === 'authorization_code' ? codes[p.get('code')] : (p.get('refresh_token') || '').replace(/^rt-/, '');
    return qui ? repJson({ access_token: 'acc-' + qui, refresh_token: 'rt-' + qui }) : repJson({}, 400);
  }
  const qui = (opts.headers?.Authorization || '').replace('Bearer acc-', '');
  if (url === 'https://discord.com/api/v10/users/@me') return repJson({ id: qui, username: 'j' + qui, global_name: 'Joueur ' + qui.slice(-1), avatar: null });
  if (url === 'https://discord.com/api/v10/users/@me/guilds/999/member') return roles[qui] ? repJson({ roles: roles[qui] }) : repJson({}, 404);
  return vraiFetch(url, opts);
};
const req = (chemin, init) => worker.fetch(new Request('https://w.test' + chemin, init), env);
const loc = r => new URL(r.headers.get('Location'));
async function connecter(code) {
  const a = loc(await req('/connexion?port=5000&etat=abcdefgh12'));
  return loc(await req(`/retour?code=${code}&state=` + encodeURIComponent(a.searchParams.get('state')))).searchParams.get('jeton');
}
const auth = j => ({ Authorization: 'Bearer ' + j, 'Content-Type': 'application/json' });
const packs = async j => (await req('/packs', { headers: auth(j) })).json();
const commander = (j, pack) => req('/paypal/commande', { method: 'POST', headers: auth(j), body: JSON.stringify({ pack }) });
const etat = async (j, id) => (await req('/paypal/commande?id=' + id, { headers: auth(j) })).json();
const adminPut = corps => req('/admin/packs', { method: 'PUT', headers: { 'X-Cle-Admin': 'admin-test', 'Content-Type': 'application/json' }, body: JSON.stringify(corps) });

const dansUnJour = new Date(Date.now() + 86400000).toISOString(), hier = new Date(Date.now() - 86400000).toISOString();
await adminPut({ packs: [], liens: { miami: 'https://drive/mia', vegas: 'https://drive/veg', california: 'https://drive/cal' }, prix: { miami: '4,99 €', vegas: '6 €' }, promos: { vegas: { prix: '3,50 €', fin: dansUnJour }, miami: { prix: '1 €', fin: hier } } });
const jm = await connecter('M'), jv = await connecter('V'), ja = await connecter('A');

console.log('== Prix et promos');
verif('promo invalide refusée', (await adminPut({ packs: [], liens: {}, promos: { vegas: { prix: '1 €', fin: 'pas une date' } } })).status === 400);
let d = await packs(jm);
verif('PayPal annoncé à l\'appli', d.paypal === true);
verif('promo active : prix réduit + prix normal + fin', d.prix.vegas === '3,50 €' && d.promos.vegas.normal === '6 €' && d.promos.vegas.fin === dansUnJour);
verif('promo terminée : prix normal', d.prix.miami === '4,99 €' && !d.promos.miami);

console.log('== Commande PayPal');
verif('pack gratuit : pas de commande', (await commander(jm, 'california')).status === 400);
verif('VIP : déjà débloqué', (await commander(jv, 'miami')).status === 409);
let r = await commander(jm, 'vegas');
let c = await r.json();
verif('commande créée avec lien de paiement', r.status === 201 && c.lien.includes('token=' + c.id) && c.montant === '3.50');
verif('montant en euros, prix promo, 2 décimales', dernierCreer.intent === 'CAPTURE' && dernierCreer.purchase_units[0].amount.currency_code === 'EUR' && dernierCreer.purchase_units[0].amount.value === '3.50');
verif('retour et annulation vers le Worker', dernierCreer.payment_source.paypal.experience_context.return_url === 'https://w.test/paypal/retour' && dernierCreer.payment_source.paypal.experience_context.shipping_preference === 'NO_SHIPPING');
verif('PayPal-Request-Id envoyé à la création', /^commande-/.test(dernieresEntetes['PayPal-Request-Id']));
verif('pas encore payé : en attente, pas de lien', (await etat(jm, c.id)).statut === 'attente' && !(await packs(jm)).liens.vegas);
verif('commande d\'un autre joueur : invisible', (await req('/paypal/commande?id=' + c.id, { headers: auth(ja) })).status === 404);

console.log('== Paiement puis retour navigateur');
approuver(c.id);
const page = await req('/paypal/retour?token=' + c.id + '&PayerID=XYZ');
verif('page de retour : paiement reçu', page.status === 200 && (await page.text()).includes('Paiement reçu'));
verif('encaissé une seule fois, avec PayPal-Request-Id stable', nCaptures === 1 && dernieresEntetes['PayPal-Request-Id'] === 'capture-' + c.id);
d = await packs(jm);
verif('pack débloqué tout de suite', d.liens.vegas === 'https://drive/veg' && d.acces.vegas === 'achete');
verif('l\'appli voit « payé »', (await etat(jm, c.id)).statut === 'paye');
verif('pas de deuxième encaissement', nCaptures === 1);
verif('déjà acheté : nouvelle commande refusée', (await commander(jm, 'vegas')).status === 409);

console.log('== Navigateur fermé : l\'appli finalise');
c = await (await commander(jm, 'miami')).json();
approuver(c.id);
verif('appli : payé sans passer par la page de retour', (await etat(jm, c.id)).statut === 'paye' && (await packs(jm)).acces.miami === 'achete');

console.log('== Encaissement concurrent (page + appli en même temps)');
c = await (await commander(ja, 'miami')).json();
approuver(c.id);
const [a1, a2] = await Promise.all([req('/paypal/retour?token=' + c.id), etat(ja, c.id)]);
verif('les deux finalisations aboutissent', a1.status === 200 && a2.statut === 'paye');
const ventes = (await (await req('/admin/achats', { headers: { 'X-Cle-Admin': 'admin-test' } })).json()).ventes;
verif('une seule vente par commande', ventes.filter(v => v.commande === c.id).length === 1 && ventes.length === 3);
verif('Studio : mode PayPal visible', (await (await req('/admin/achats', { headers: { 'X-Cle-Admin': 'admin-test' } })).json()).paypal === 'sandbox');

console.log('== Mauvais montant encaissé');
const jx = await connecter('A');
roles[AUTRE] = [];
c = await (await commander(jx, 'vegas')).json();
approuver(c.id); montantCapture = '0.01';
verif('montant différent : pas de déblocage', (await etat(jx, c.id)).statut === 'erreur' && (await packs(jx)).acces.vegas === 'payant');
montantCapture = null;

console.log('== Annulation et retours inconnus');
c = await (await commander(jx, 'miami').catch(() => null));
verif('pack déjà acheté par ce joueur : refus', c.status === 409);
verif('retour sans token : page neutre', (await req('/paypal/retour')).status === 200);
verif('retour avec faux token : rien de débloqué', (await (await req('/paypal/retour?token=FAUX123')).text()).includes('Retourne dans 7734'));
verif('page d\'annulation', (await req('/paypal/annule')).status === 200);

console.log('== PayPal non réglé');
delete env.PAYPAL_CLIENT_ID;
verif('appli prévenue (repli sur la demande manuelle)', (await packs(jm)).paypal === false && (await commander(jm, 'vegas')).status === 503);

console.log(`RESULTAT : ${ok} OK, ${ko} FAIL`);
process.exit(ko ? 1 : 0);
