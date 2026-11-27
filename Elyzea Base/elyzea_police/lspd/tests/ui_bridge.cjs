// Test du relais page police → interface LSPD (cadre html/lspd/) : messages, souris, requêtes « lspd_… »
// NODE_PATH=$(npm root -g) node lspd/tests/ui_bridge.cjs [dossier captures]
const { chromium } = require('playwright');
const path = require('path');
const out = process.argv[2] || path.join(__dirname, 'shots');
require('fs').mkdirSync(out, { recursive: true });
let fails = 0;
const check = (c, l) => { console.log(`  ${c ? 'ok  ' : 'ÉCHEC'} ${l}`); if (!c) fails++; };
(async () => {
  const b = await chromium.launch({ args: ['--allow-file-access-from-files'] });
  const p = await b.newPage({ viewport: { width: 1600, height: 900 } });
  const errs = []; p.on('pageerror', (e) => errs.push(e.message));
  const calls = [];
  await p.route(/^https:\/\/fonts/, (r) => r.abort());
  await p.route('https://elyzea_police/**', async (r) => {
    const name = r.request().url().split('/').pop();
    calls.push({ name, body: JSON.parse(r.request().postData() || '{}') });
    const body = name === 'lspd_req' ? { error: 'Identifiant ou code incorrect.' } : {};
    r.fulfill({ contentType: 'application/json', body: JSON.stringify(body) });
  });
  await p.goto('file://' + path.join(__dirname, '..', '..', 'html', 'index.html'));
  await p.waitForTimeout(800);
  const frameEl = await p.$('#lspdFrame');
  check(frameEl !== null, 'cadre LSPD présent dans la page de la police');
  const active = () => p.$eval('#lspdFrame', (f) => f.classList.contains('active'));
  const pe = () => p.$eval('#lspdFrame', (f) => getComputedStyle(f).pointerEvents);
  check(!(await active()) && (await pe()) === 'none', 'au repos : le cadre ne prend ni la souris ni le clavier (interface police utilisable)');
  // message du client Lua (enveloppé par LspdNUI)
  await p.evaluate(() => window.postMessage({ __lspd: { action: 'os', show: true, computer: 'Accueil Mission Row' } }, '*'));
  await p.waitForTimeout(300);
  const f = p.frames().find((x) => x.url().includes('/lspd/index.html'));
  check(f && await f.isVisible('#os'), 'message transmis : l\'ordinateur LSPD s\'affiche');
  await f.waitForSelector('#lg', { timeout: 4000 });
  check((await f.textContent('#screen')).includes('Accueil Mission Row'), 'poste affiché (après le démarrage du PC)');
  check(await active() && (await pe()) === 'auto', 'écran LSPD ouvert : le cadre prend la souris');
  await p.screenshot({ path: path.join(out, 'bridge_ordinateur.png') });
  // MDT ouvert depuis le bureau : l'ordinateur passe en veille et rend la souris à la page de la police
  await p.evaluate(() => window.postMessage({ __lspd: { action: 'suspend', on: true } }, '*')); await p.waitForTimeout(200);
  check(!(await active()) && !(await f.isVisible('#lg')), 'veille (MDT ouvert) : le PC s\'efface et rend la souris');
  await p.evaluate(() => window.postMessage({ __lspd: { action: 'suspend', on: false } }, '*')); await p.waitForTimeout(200);
  check(await active() && await f.isVisible('#lg'), 'MDT fermé : le PC revient tel quel');
  await f.fill('#lg', 'LSPD-0472'); await f.fill('#pw', '1234'); await f.click('#go'); await p.waitForTimeout(500);
  const login = calls.find((c) => c.name === 'lspd_req');
  check(login && login.body.action === 'login' && login.body.data.login === 'LSPD-0472', 'requête envoyée au jeu sous le nom « lspd_req » (pas de conflit avec « req » de la police)');
  check((await f.textContent('#er')).includes('incorrect'), 'réponse du serveur affichée');
  await f.press('#pw', 'Escape'); await p.waitForTimeout(500);
  check(calls.some((c) => c.name === 'lspd_close') && !calls.some((c) => c.name === 'close'), 'Échap : « lspd_close » envoyé (pas « close » de la police)');
  check(!(await active()), 'écran fermé : le cadre rend la souris');
  // un message de la police n'est pas avalé par le relais
  await p.evaluate(() => window.postMessage({ __lspd: { action: 'notif', notif: { body: 'Nouveau dossier partagé' } } }, '*'));
  await p.waitForTimeout(300);
  check((await f.textContent('#toasts')).includes('Nouveau dossier partagé'), 'notification LSPD affichée même sans écran ouvert');
  check(errs.length === 0, `aucune erreur JavaScript (${errs.join(' | ')})`);
  await b.close();
  console.log(fails ? `\n${fails} ÉCHEC(S)` : '\nTOUT EST OK');
  process.exit(fails ? 1 : 0);
})();
