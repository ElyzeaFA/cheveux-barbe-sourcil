// Aperçu de l'interface LSPD-OS dans Chromium avec un faux serveur (window.__LSPD_MOCK).
// node tests/ui_lspd.cjs [dossier de captures]
const { chromium } = require('playwright');
const path = require('path');
const out = process.argv[2] || path.join(__dirname, 'shots');
require('fs').mkdirSync(out, { recursive: true });

const MOCK = () => {
  const now = Math.floor(Date.now() / 1000);
  const sections = [
    { key: 'PD', label: 'Patrouille et intervention', color: '#3b82f6', icon: '🚓', enabled: true, tools: {}, description: 'Patrouilles, interventions.' },
    { key: 'CID', label: 'Division des enquêtes criminelles', color: '#a78bfa', icon: '🕵️', enabled: true, tools: {}, description: 'Enquêtes criminelles.' },
    { key: 'GMU', label: 'Unité de lutte contre les gangs', color: '#ef4444', icon: '🗺️', enabled: true, tools: {}, description: 'Organisations criminelles.' },
    { key: 'FSU', label: 'Police scientifique', color: '#06b6d4', icon: '🔬', enabled: true, tools: {}, description: 'Preuves et analyses.' },
  ];
  const cfg = { sections, classifications: [{ key: 'confidentiel', label: 'Confidentiel' }, { key: 'secret', label: 'Secret' }, { key: 'top_secret', label: 'Top Secret' }],
    categories: { PD: ['Intervention'], CID: ['Homicide', 'Vol'], GMU: ['Organisation'], FSU: ['Expertise'] }, roles: { suspect: 'Suspect', victime: 'Victime', temoin: 'Témoin' },
    entryKinds: { note: 'Note', note_conf: 'Note confidentielle', evenement: 'Événement', temoignage: 'Témoignage' }, reportKinds: { intervention: 'Rapport d\'intervention' },
    evidenceSteps: [{ key: 'decouverte', label: 'Découverte' }, { key: 'enregistrement', label: 'Enregistrement' }, { key: 'scelle', label: 'Mise sous scellé' }, { key: 'analyse', label: 'Analyse' }, { key: 'archive', label: 'Archivage' }],
    evidenceTypes: ['Douille'], analyses: [{ key: 'balistique', label: 'Balistique', game: 'match' }], reagents: ['Marquis', 'Mecke'], substances: [{ key: 'cocaine', label: 'Cocaïne', colors: ['#ccc', '#ccc'] }],
    trainings: [], operationKinds: ['Opération tactique'], offenses: [], map: { image: 'about:blank', minX: -5661.2, maxX: 6694.0, minY: -4058.5, maxY: 8429.3 }, minigames: {}, xpLevels: [0, 100, 250, 500], idleLock: 5, idleLogout: 20 };
  const me = { cid: 'L1', name: 'Léa Martin', matricule: 'LSPD-009', grade: 'Lieutenant', level: 9, tier: 'lieutenant', section: 'CID', role: 'membre', caps: { complete: true, create: true, ts_create: true, staff_view: true, badge: true },
    tools: { citizens: 3, vehicles: 3, evidence: 3, reports: 3, dispatch: 2, training: 1 }, sections: { CID: 3, GMU: 1 }, secGrades: { GMU: { id: 9, name: 'Analyste', rank: 1, access: 1, head: false } }, secManage: true, secTop: true };
  const dossier = { id: 7, ref: 'CID-2026-00007', section: 'CID', category: 'Homicide', classification: 'top_secret', title: 'Opération Corbeau', summary: 'Soupçon de taupe au sein du LSPD.\nInformations à ne pas diffuser.',
    status: 'ouvert', creatorName: 'Léa Martin', t: now - 86400, u: now, level: 4, canClassifyTs: true, people: [{ id: 1, citizenid: 'Z1', name: 'Zoé Durand', role: 'suspect', notes: 'Vue sur les lieux' }], vehicles: [],
    entries: [{ id: 1, kind: 'evenement', title: 'Appel anonyme', body: 'Signalement d\'une transaction à Grove Street.', event_at: '2026-11-20 22:10', author_name: 'Léa Martin', t: now - 7000, attachments: [] },
      { id: 2, kind: 'note_conf', title: 'Source', body: 'Informateur fiable (B).', author_name: 'Léa Martin', t: now - 3000, attachments: [], mine: true }],
    evidence: [], reports: [], chrono: [], shareList: [{ citizenid: 'L2', name: 'Luc Bernard', matricule: 'LSPD-010', level: 1, by_name: 'Léa Martin' }], history: [{ actor_name: 'Karl Weber', action: 'Consultation', details: 'CID-2026-00007', t: now }] };
  const orgs = [{ id: 1, ref: 'LSPD-2026-CASE-01', name: 'Milicia', threat: 'CRITIQUE', origin: 'Mexicains', territory: 'Cayo', color: '#64748b', status: 'Archive historique — groupe non confirmé comme actif' },
    { id: 8, ref: 'LSPD-2026-CASE-08', name: 'No Mercy', threat: 'CRITIQUE', origin: 'Afro-Américains', territory: 'Del Perro', color: '#9333ea', status: 'Archive historique' }];
  const R = {
    login: () => ({ ok: true, me, cfg, computer: 'Accueil' }),
    home: () => ({ me, notifs: [{ id: 1, kind: 'partage', body: 'Dossier partagé : Karl Weber vous donne accès au dossier IAD-2026-00002.', link: 'dossier:7', t: now }], mine: 3, shared: [{ id: 7, ref: 'IAD-2026-00002', title: 'Contrôle interne', classification: 'secret', level: 1 }], alerts: 2, xp: 180, xpLevel: 2, pendingAnalyses: 0, lastLogin: '2026-11-22 18:00' }),
    dossiers: () => ({ list: [{ ...dossier, shared: false }, { id: 8, ref: 'CID-2026-00008', section: 'CID', category: 'Vol', classification: 'confidentiel', title: 'Cambriolage Vinewood', status: 'ouvert', creatorName: 'Omar Diallo', u: now, level: 3 }] }),
    dossier: () => ({ dossier }),
    orgs: () => ({ list: orgs, level: 1 }),
    territories: () => ({ list: [{ id: 1, org_id: 8, name: 'Del Perro', kind: 'zone', org: 'No Mercy', color: '#9333ea', contested: true, points: [{ x: -1880, y: -800 }, { x: -1320, y: -800 }, { x: -1320, y: -240 }, { x: -1880, y: -240 }] }], level: 1 }),
    roster: () => ({ list: [{ cid: 'L2', name: 'Luc Bernard', matricule: 'LSPD-010', grade: 'Lieutenant', section: 'GMU', online: true }] }),
    photo: () => ({ error: 'x' }),
    k9Unit: () => ({ dogs: [{ id: 1, name: 'Rex', breed: 'Berger allemand', specialty: 'Détection', level: 6, handler: 'Léa Martin', matricule: 'LSPD-009', grade: 'Lieutenant', mine: true, injured: 0, active: true }],
      trained: [{ name: 'Léa Martin', matricule: 'LSPD-009', grade: 'Lieutenant', hasDog: true }, { name: 'Luc Bernard', matricule: 'LSPD-010', grade: 'Lieutenant', hasDog: false }],
      centers: [{ name: 'Centre K9 Mission Row', x: 440, y: -980 }], training: 'k9' }),
  };
  const sgr = [{ id: 1, section: 'CID', name: 'Inspecteur', rank: 1, access: 3, head: false }, { id: 2, section: 'CID', name: 'Chef du CID', rank: 2, access: 3, head: true },
    { id: 9, section: 'GMU', name: 'Analyste', rank: 1, access: 1, head: false }, { id: 5, section: 'PD', name: 'Patrouilleur', rank: 1, access: 2, head: false }];
  R.secAdmin = () => ({ top: true, sections, grades: sgr,
    agents: [{ cid: 'O1', name: 'Omar Diallo', matricule: 'LSPD-003', grade: 'Officier I', level: 3, secGrades: { CID: 1 }, section: 'PD', online: true, locked: false },
      { cid: 'L1', name: 'Léa Martin', matricule: 'LSPD-009', grade: 'Lieutenant', level: 9, secGrades: {}, section: 'CID', online: true, locked: true, self: true }],
    rights: [{ id: 14, name: 'Chef de la police', level: 14, on: true, top: true }, { id: 10, name: 'Capitaine', level: 10, on: false }, { id: 9, name: 'Lieutenant', level: 9, on: false }] });
  R.secAssignMany = (d) => { window.__assign = d; return { ok: true, message: '2 section(s) mise(s) à jour.' }; };
  R.secRight = (d) => { window.__right = d; return { ok: true, message: 'ok' }; };
  window.__posts = [];
  window.__LSPD_MOCK = async (name, d) => {
    if (name === 'req') { const f = R[d.action]; return f ? f(d.data) : { ok: true, list: [] }; }
    if (name === 'admin') return d.action === 'overview' ? { grades: [], sections, computers: [], settings: {}, counts: {}, caps: [], tiers: [], tools: [], map: cfg.map, jobs: ['police'] } : { list: [] };
    window.__posts.push(name);
    return {};
  };
};

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1600, height: 900 }, deviceScaleFactor: 1 });
  const errors = [];
  page.on('pageerror', (e) => errors.push(e.message));
  page.on('console', (m) => { if (m.type() === 'error' && !/Failed to load resource|ERR_/.test(m.text())) errors.push(m.text()); });
  await page.addInitScript(MOCK);
  await page.goto('file://' + path.join(__dirname, '..', '..', 'html', 'lspd', 'index.html'));
  const post = (msg) => page.evaluate((m) => window.dispatchEvent(new MessageEvent('message', { data: m })), msg);
  let n = 0; const fails = []; const check = (c, l) => { n++; if (!c) fails.push(l); console.log(`  ${c ? 'ok  ' : 'ÉCHEC'} ${l}`); };

  await post({ action: 'os', show: true, screen: 'login', computer: 'Accueil', name: 'Léa Martin' });
  await page.waitForSelector('#bios div');
  check(await page.isVisible('#bios'), 'démarrage du PC (écran BIOS)');
  await page.screenshot({ path: path.join(out, '0_demarrage.png') });
  await page.waitForSelector('.splash', { timeout: 4000 });
  await page.screenshot({ path: path.join(out, '0b_logo.png') });
  await page.waitForSelector('#lg', { timeout: 4000 });
  check(await page.isVisible('#lg') && (await page.textContent('#lsTime')).match(/\d\d:\d\d/) !== null, 'écran de connexion (horloge, identifiant)');
  await page.screenshot({ path: path.join(out, '1_login.png') });
  await page.fill('#lg', 'LSPD-0009'); await page.fill('#pw', '123456'); await page.click('#go');
  await page.waitForSelector('.desktop');
  check(await page.isVisible('[data-app="dossiers"]') && await page.isVisible('[data-app="mdt"]') && await page.isVisible('[data-app="k9"]'), 'bureau : icônes (dossiers, MDT police, unité cynophile)');
  check(await page.isVisible('.taskbar') && (await page.textContent('#clock')).match(/\d\d:\d\d/) !== null, 'barre des tâches avec horloge');
  await page.waitForTimeout(200);
  await page.screenshot({ path: path.join(out, '2_bureau.png') });
  await page.click('#startBtn'); await page.waitForTimeout(150);
  check(await page.isVisible('#startMenu'), 'menu Démarrer');
  check(await page.$('#smList [data-arg="CID"]') !== null && await page.$('#smList [data-arg="GMU"]') !== null && await page.$('#smList [data-arg="FSU"]') === null, 'sections accessibles seulement (CID, GMU par grade de section ; pas FSU)');
  check((await page.textContent('.sm-user')).includes('GMU · Analyste'), 'grade de section affiché sur la session');
  await page.screenshot({ path: path.join(out, '2b_demarrer.png') });
  await page.fill('#smQ', 'cyno'); await page.waitForTimeout(100);
  check((await page.$$('#smList .sm-app')).length === 1, 'recherche dans le menu Démarrer');
  await page.keyboard.press('Escape'); await page.waitForTimeout(100);
  check(!(await page.isVisible('#startMenu')), 'Échap ferme le menu Démarrer');
  await page.dblclick('[data-app="k9"]'); await page.waitForSelector('text=Centre K9 Mission Row'); await page.waitForTimeout(400);
  check((await page.textContent('#winTitle')) === 'Unité cynophile' && (await page.textContent('#main')).includes('Rex'), 'fenêtre « Unité cynophile » (chiens, maîtres-chiens, centres)');
  await page.screenshot({ path: path.join(out, '2c_k9.png') });
  await page.click('[data-w="max"]'); check(await page.$('.win.max') !== null, 'agrandir la fenêtre');
  await page.click('[data-w="min"]'); check(!(await page.isVisible('#win')), 'réduire dans la barre des tâches');
  await page.click('#taskBtn'); check(await page.isVisible('#win'), 'rouvrir depuis la barre des tâches');
  await page.click('[data-w="max"]');
  await page.click('[data-w="min"]');
  await page.dblclick('[data-app="mdt"]'); await page.waitForTimeout(150);
  check((await page.evaluate(() => window.__posts)).includes('app'), 'icône MDT : ouvre la tablette de la police');
  await page.dblclick('[data-app="secadmin"]'); await page.waitForSelector('.sa-agent');
  check((await page.textContent('#winTitle')) === 'Gestion des sections' && (await page.$$('[data-sat]')).length === 3, 'Commissaire : « Gestion des sections » (attribuer, droits, grades)');
  await page.click('.sa-agent[data-cid="O1"]'); await page.waitForSelector('[data-sec="GMU"]');
  await page.selectOption('[data-sec="GMU"]', '9'); await page.selectOption('[data-sec="PD"]', '5');
  await page.screenshot({ path: path.join(out, '2d_gestion_sections.png') });
  await page.click('#saSave'); await page.waitForTimeout(300);
  const asg = await page.evaluate(() => window.__assign);
  check(asg && asg.cid === 'O1' && asg.grades.GMU === 9 && asg.grades.PD === 5 && asg.grades.CID === 1, 'plusieurs sections enregistrées d\'un coup pour un agent');
  await page.click('.sa-agent[data-cid="L1"]'); await page.waitForTimeout(150);
  check((await page.textContent('#saEdit')).includes('vos propres sections'), 'ses propres sections : non modifiables');
  await page.click('[data-sat="rights"]'); await page.waitForSelector('[data-right="10"]', { state: 'attached' });
  await page.click('[data-right="10"] + span'); await page.waitForTimeout(200);
  const rg = await page.evaluate(() => window.__right);
  check(rg && rg.gradeId === 10 && rg.on === true, 'Commissaire : autorise un grade à attribuer des sections');
  await page.screenshot({ path: path.join(out, '2e_droits.png') });
  await page.click('[data-w="min"]');
  await page.dblclick('[data-app="sections"]'); await page.waitForSelector('.ftile');
  check((await page.$$('.ftile')).length === 2, 'dossier « Mes sections »');
  await page.dblclick('[data-app="dossiers"]'); await page.waitForSelector('[data-d="7"]'); await page.waitForTimeout(400);
  await page.screenshot({ path: path.join(out, '3_dossiers.png') });
  await page.click('[data-d="7"]'); await page.waitForSelector('.banner.ts');
  check(await page.isVisible('.banner.ts'), 'bandeau Top Secret');
  await page.click('.tabs [data-t="journal"]'); await page.waitForSelector('.entry.note_conf');
  await page.screenshot({ path: path.join(out, '4_dossier_journal.png') });
  await page.click('.tabs [data-t="access"]'); await page.waitForSelector('#sh');
  await page.screenshot({ path: path.join(out, '5_dossier_acces.png') });
  await page.evaluate(() => OS.go('orgs')); await page.waitForSelector('[data-o="8"]');
  await page.evaluate(() => OS.go('gmap')); await page.waitForSelector('.zone');
  check(await page.isVisible('.zone.contested'), 'carte : zone contestée affichée');
  await page.screenshot({ path: path.join(out, '6_carte_gmu.png') });
  // Injection : un nom piégé ne doit jamais devenir du HTML
  await page.evaluate(() => toast('<img src=x onerror="window.__x=1">'));
  check(!(await page.evaluate(() => window.__x)), 'texte jamais interprété comme du HTML');
  await post({ action: 'os', show: false });
  await post({ action: 'overlay', name: 'card', data: { valid: false, status: 'Révoqué : Changement de grade', meta: { kind: 'card', serial: 'LSPD-C-004211', name: 'Léa Martin', firstname: 'Léa', lastname: 'Martin', matricule: 'LSPD-009', grade: 'Lieutenant', section: 'CID', sectionLabel: 'Division des enquêtes criminelles', issued: '22/11/2026' } } });
  await page.waitForSelector('.idcard');
  check(await page.isVisible('.void'), 'carte révoquée marquée INVALIDE');
  await page.screenshot({ path: path.join(out, '7_carte_pro.png') });
  await post({ action: 'overlay', name: 'card', data: { valid: true, status: 'Valide', meta: { kind: 'badge', serial: 'LSPD-B-118204', matricule: 'LSPD-009', grade: 'Lieutenant' } } });
  await page.waitForSelector('.badge3d');
  await page.screenshot({ path: path.join(out, '8_insigne.png') });
  await post({ action: 'admin' }); await page.waitForSelector('.adm-win');
  check(await page.$('.desk') === null && await page.isVisible('.adm-win .adm-side') && await page.isVisible('.taskbar'), '/lspd_admin : même style que l\'ordinateur (plus d\'ancienne interface)');
  await page.screenshot({ path: path.join(out, '9_admin.png') });
  check(errors.length === 0, 'aucune erreur JavaScript' + (errors.length ? ' : ' + errors.join(' | ') : ''));
  await browser.close();
  console.log(`\n${n - fails.length}/${n} vérifications`);
  process.exit(fails.length ? 1 : 0);
})();
