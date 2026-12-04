// Usage : node serveur/tests/serveur_local.mjs serveur/worker.js
// Le vrai Worker servi en local (port 8787). Discord simulé : code BON = joueur 42 (membre), code AUTRE = joueur 7 (non membre)
import http from 'node:http';
import { pathToFileURL } from 'node:url';
const worker = (await import(pathToFileURL(process.argv[2]).href)).default;
const stock = new Map();
const env = {
  DISCORD_CLIENT_ID: '111', DISCORD_CLIENT_SECRET: 's', DISCORD_SERVEUR_ID: '999', CLE_SESSION: 'cle-session-locale-de-test', CLE_ADMIN: 'admin-test',
  PACKS: { get: async (k, t) => { const v = stock.get(k); return v == null ? null : (t === 'json' ? JSON.parse(v) : v); }, put: async (k, v) => { stock.set(k, v); }, delete: async k => { stock.delete(k); } },
};
const noms = { '42': 'Esteban', '7': 'Lucas' };
const vraiFetch = globalThis.fetch;
globalThis.fetch = async (url, opts = {}) => {
  url = String(url);
  if (url === 'https://discord.com/api/oauth2/token') {
    const p = new URLSearchParams(opts.body.toString());
    const qui = p.get('grant_type') === 'authorization_code' ? { BON: '42', AUTRE: '7' }[p.get('code')] : (p.get('refresh_token') || '').replace(/^rt-/, '');
    if (!noms[qui]) return new Response('{}', { status: 400 });
    return new Response(JSON.stringify({ access_token: 'acc-' + qui, refresh_token: 'rt-' + qui }));
  }
  const qui = (opts.headers?.Authorization || '').replace('Bearer acc-', '');
  if (url === 'https://discord.com/api/v10/users/@me') return new Response(JSON.stringify({ id: qui, username: 'j' + qui, global_name: noms[qui], avatar: qui === '42' ? 'avatartest' : null }));
  if (url === 'https://discord.com/api/v10/users/@me/guilds/999/member') return qui === '42' ? new Response('{}') : new Response('{}', { status: 404 });
  return vraiFetch(url, opts);
};
http.createServer(async (req, res) => {
  const morceaux = []; for await (const m of req) morceaux.push(m);
  const corps = morceaux.length ? Buffer.concat(morceaux) : undefined;
  const r = await worker.fetch(new Request('http://127.0.0.1:8787' + req.url, { method: req.method, headers: req.headers, body: corps }), env);
  res.writeHead(r.status, Object.fromEntries(r.headers));
  res.end(Buffer.from(await r.arrayBuffer()));
}).listen(8787, '127.0.0.1', () => console.log('pret'));
