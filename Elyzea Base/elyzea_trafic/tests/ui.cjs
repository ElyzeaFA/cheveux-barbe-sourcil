// Test hors jeu de l'interface (navigateur) : node tests/ui.cjs [dossier_captures]
// Ouvre html/index.html, simule les messages de Lua et les réponses des rappels NUI.
const { chromium } = require('playwright');
const path = require('path');
const fs = require('fs');

const ROOT = path.resolve(__dirname, '..');
const SHOTS = process.argv[2] || path.join(__dirname, 'shots');
fs.mkdirSync(SHOTS, { recursive: true });
let fails = 0;
let count = 0;
function check(cond, label) { count++; if (cond) console.log('  ok  ', label); else { fails++; console.log('  ÉCHEC', label); } }

// Définitions du mélangeur (comme client/stations.lua : defs())
const defs = {
    effects: {
        speed: { label: 'Vitesse', icon: '⚡', color: '#ffd23f' }, low_gravity: { label: 'Apesanteur', icon: '🪐', color: '#9b8cff' },
        glow: { label: 'Lumineux', icon: '✨', color: '#7dffb3' }, healing: { label: 'Soin', icon: '❤️', color: '#ff6b8b' },
        paranoia: { label: 'Paranoïa', icon: '👁️', color: '#ff9f43' }, drunk: { label: 'Ivresse', icon: '🥴', color: '#c48bff' },
        big_head: { label: 'Grosse tête', icon: '🤯', color: '#4dd2ff' },
    },
    tiers: [{ min: 1, label: 'Basse', mult: 0.6 }, { min: 40, label: 'Standard', mult: 1.0 }, { min: 70, label: 'Haute', mult: 1.4 }, { min: 90, label: 'Pure', mult: 1.9 }],
    products: { weed: { label: 'Weed', basePrice: 35 }, meth: { label: 'Méth', basePrice: 70 }, coke: { label: 'Cocaïne', basePrice: 95 } },
    ingredients: {
        cola: { label: 'Soda', effect: 'glow', quality: 0, mutations: [['speed', 'low_gravity']] },
        energy_drink: { label: 'Boisson énergisante', effect: 'speed', quality: -2, mutations: [['drunk', 'healing'], ['big_head', 'glow']] },
        gasoline: { label: 'Essence', effect: 'paranoia', quality: -8, mutations: [['healing', 'big_head'], ['glow', 'drunk']] },
    },
    ingredientOrder: ['cola', 'energy_drink', 'gasoline'], bonus: 0.25, max: 6,
};
const now = Math.floor(Date.now() / 1000);
const phoneData = {
    heat: 42, zone: 'Sud de Los Santos', zoneHeat: 12,
    orders: [
        { id: 1, client: 'Dédé la Fouine', phone: '555-0142', productLabel: 'Weed', strainName: 'Purple Haze V2', qty: 3, offer: 240, status: 'pending', expires: now + 300 },
        { id: 2, client: 'Mia', phone: '555-0199', productLabel: 'Méth', strainName: 'Blue Moon', qty: 2, offer: 380, status: 'accepted', expires: now + 300, deadline: now + 800, spot: { kind: 'drop' } },
    ],
    messages: [{ from: 'system', text: 'Téléphone activé.' }, { from: 'client', client: 'Dédé la Fouine', phone: '555-0142', text: "T'as 3 g de Purple Haze V2 ? Je pose 240 $." }],
    products: [{ key: 'weed:speed', name: 'Purple Haze V2', productLabel: 'Weed', effects: ['speed'], best: 96, tier: 'Pure', value: 83, price: 90 }],
    clients: [{ name: 'Dédé la Fouine', phone: '555-0142', addiction: 35, loyalty: 60, budget: 400, product: 'Weed', effects: ['speed', 'glow'] }],
    samples: [{ slot: 4, label: 'Purple Haze V2', count: 6 }],
    team: { dealers: [{ label: 'Kev · Grove Street', zone: 'Sud', stock: 14, cash: 520, commission: 25, loyalty: 50, active: true }],
            properties: [{ label: 'Chambre de motel', cashBox: 4880, heat: 8, stations: 5, employees: [{ name: 'Gus', label: 'Botaniste', icon: '🌱', status: 'ok' }] }],
            businesses: [{ label: 'Laverie de Mirror Park', pending: 10000, finish: now + 1200, used: 10000, limit: 30000, fee: 12 }] },
};

(async () => {
    const browser = await chromium.launch();
    const page = await browser.newPage({ viewport: { width: 1600, height: 900 } });
    const errors = [];
    page.on('pageerror', (e) => errors.push(String(e)));
    const posts = [];
    await page.exposeFunction('__record', (p, b) => { posts.push({ p, b: JSON.parse(b) }); });
    await page.addInitScript(() => {
        window.GetParentResourceName = () => 'elyzea_trafic';
        window.__responses = {};
        const realFetch = window.fetch;
        window.fetch = (url, opt) => {
            if (typeof url === 'string' && url.startsWith('https://elyzea_trafic/')) {
                const p = url.slice('https://elyzea_trafic/'.length);
                window.__record(p, opt.body);
                const body = JSON.parse(opt.body || '{}');
                const key = p === 'action' ? `${body.view}:${body.action}` : p;
                const r = window.__responses[key] || { ok: true };
                return Promise.resolve({ json: () => Promise.resolve(r) });
            }
            return realFetch(url, opt);
        };
    });
    await page.goto('file://' + path.join(ROOT, 'html/index.html'));
    await page.evaluate(() => { document.body.style.background = '#2b3340'; });
    const send = (m) => page.evaluate((x) => window.postMessage(x, '*'), m);
    const shot = (n) => page.screenshot({ path: path.join(SHOTS, n + '.png') });
    const wait = (ms) => page.waitForTimeout(ms);

    console.log('— téléphone');
    await send({ action: 'open', view: 'phone', data: phoneData });
    await wait(300);
    check(await page.isVisible('.phone'), 'téléphone affiché');
    check((await page.textContent('#phbody')).includes('Je pose 240 $'), 'message client affiché');
    check(await page.isVisible('[data-accept="1"]') && await page.isVisible('[data-counter="1"]'), 'commande : accepter / contre-offre');
    await shot('phone_messages');
    await page.evaluate(() => { window.__responses['phone:counter'] = { ok: true, accepted: true }; });
    await page.fill('[data-counterv="1"]', '280');
    await page.click('[data-counter="1"]');
    await wait(150);
    const ct = posts.find((x) => x.p === 'action' && x.b.action === 'counter');
    check(ct && ct.b.args.id === 1 && ct.b.args.price === 280, 'contre-offre envoyée (280 $)');
    await send({ action: 'phoneOrder', data: { id: 3, order: { id: 3, client: 'Léo', productLabel: 'Cocaïne', strainName: 'Snow', qty: 1, offer: 150, status: 'pending', expires: now + 200 } } });
    await wait(150);
    check((await page.textContent('#phbody')).includes('Snow'), 'nouvelle commande ajoutée en direct');
    await send({ action: 'phoneMessage', data: { from: 'client', client: 'Léo', text: 'Dispo ?' } });
    await wait(150);
    check((await page.textContent('#phbody')).includes('Dispo ?'), 'nouveau message ajouté en direct');
    await page.click('[data-tab="prod"]');
    await wait(150);
    check((await page.textContent('#phbody')).includes('Purple Haze V2'), 'onglet Produits');
    await shot('phone_produits');
    await page.evaluate(() => { window.__responses['phone:setPrice'] = { ok: true, price: 120 }; });
    await page.fill('[data-pricev="weed:speed"]', '120');
    await page.click('[data-price="weed:speed"]');
    await wait(150);
    check(posts.some((x) => x.b.action === 'setPrice' && x.b.args.price === 120), 'prix envoyé');
    await page.click('[data-tab="team"]');
    await wait(150);
    const team = await page.textContent('#phbody');
    check(team.includes('Kev') && team.includes('Laverie') && team.includes('Gus'), 'onglet Équipe : dealers, propriétés, blanchiment, clients');
    await shot('phone_equipe');
    // table Lua vide arrivée en {} au lieu de []
    await send({ action: 'open', view: 'phone', data: { ...phoneData, orders: {}, messages: {}, products: {}, samples: {}, clients: {}, team: { dealers: {}, properties: {}, businesses: {} } } });
    await wait(150);
    check(errors.length === 0, 'listes vides envoyées en {} : pas d\'erreur');
    await page.keyboard.press('Escape');
    await wait(100);
    check(posts.some((x) => x.p === 'close') && await page.isHidden('#root'), 'Échap ferme');

    console.log('— mélangeur');
    const mixer = {
        id: 7, type: 'mixer', label: 'Station de mélange', icon: '🧪', mine: true, defs,
        mixer: { items: [{ slot: 3, product: 'weed', count: 6, quality: 98, effects: [], label: 'Weed brute' },
                         { slot: 5, product: 'weed', count: 2, quality: 96, effects: ['speed'], strainName: 'Purple Haze V2', label: 'Purple Haze V2' }],
                 ingredients: [{ id: 'cola', label: 'Soda', count: 4 }, { id: 'energy_drink', label: 'Boisson énergisante', count: 5 }, { id: 'gasoline', label: 'Essence', count: 0 }],
                 maxBatch: 10, base: 4, perUnit: 1.2 },
    };
    await send({ action: 'open', view: 'station', data: mixer });
    await wait(200);
    await page.click('[data-ing="energy_drink"]');
    await wait(100);
    let val = await page.textContent('.preview .value');
    check(val.replace(/\s/g, '').startsWith('83'), `aperçu : weed 98 % + boisson énergisante = ${val.trim()} (serveur : 83 $)`);
    check((await page.textContent('.preview')).includes('Vitesse'), 'aperçu : effet Vitesse');
    await page.click('[data-item="1"]');
    await page.click('[data-ing="cola"]');
    await wait(100);
    const prev = await page.textContent('.preview');
    check(prev.includes('Apesanteur') && prev.includes('Lumineux') && prev.includes('Mutation'), 'aperçu : mutation Vitesse → Apesanteur + Lumineux');
    await shot('mixer');
    await page.fill('#name', 'Moon Haze');
    await page.click('#mix');
    await wait(100);
    const mx = posts.find((x) => x.b.action === 'mix');
    check(mx && mx.b.args.slot === 5 && mx.b.args.ingredient === 'cola' && mx.b.args.name === 'Moon Haze', 'mélange envoyé (emplacement, ingrédient, nom)');
    check(await page.isDisabled('[data-ing="gasoline"]') === false, 'ingrédient absent affiché grisé');

    console.log('— pot');
    await send({ action: 'open', view: 'station', data: { id: 2, type: 'pot', label: 'Pot de culture', icon: '🪴', mine: true,
        pot: { plant: 'weed', stage: 3, growth: 64, water: 55, fert: 30, quality: 78, lamp: true, ready: false },
        seeds: [], has: { water: 3, fert: 1 }, labels: { water: 'Eau', fert: 'Engrais' } } });
    await wait(150);
    check((await page.textContent('.panel')).includes('stade 3/4'), 'pot : stade, eau, engrais, qualité');
    await shot('pot');
    await page.evaluate(() => { window.__responses['station:water'] = { ok: true, info: null }; });
    await page.click('#water');
    await wait(100);
    check(posts.some((x) => x.b.view === 'station' && x.b.action === 'water'), 'arroser');

    console.log('— labo');
    await send({ action: 'open', view: 'station', data: { id: 9, type: 'oven', label: 'Four de labo', icon: '🔥', mine: true,
        lab: { busy: false, recipes: [{ id: 'meth_cook', icon: '🔷', label: 'Cuisson de méth', seconds: 24, minigames: 2, can: true,
            inputs: [{ label: 'Produits chimiques', need: 2, have: 10 }, { label: 'Acide', need: 1, have: 10 }], output: { count: 4, label: 'Méth brute' } }] } } });
    await wait(150);
    await shot('labo');
    await page.click('[data-lab="meth_cook"]');
    await wait(100);
    check(posts.some((x) => x.b.action === 'lab' && x.b.args.recipe === 'meth_cook'), 'recette lancée');

    console.log('— mini-jeu');
    await send({ action: 'open', view: 'minigame', data: { label: 'Température', difficulty: 1 } });
    await wait(400);
    await shot('minigame');
    // place le curseur au centre de la zone puis arrête
    await page.evaluate(() => { /* eslint-disable-next-line */ });
    await page.keyboard.press('Space');
    await wait(900);
    const mg = posts.filter((x) => x.p === 'minigame').pop();
    check(mg && mg.b.score >= 0 && mg.b.score <= 1, `score du mini-jeu envoyé (${mg && mg.b.score})`);

    console.log('— dealer, propriété, blanchiment, choix');
    await send({ action: 'open', view: 'dealer', data: { id: 1, label: 'Kev', zone: 'Sud', cash: 520, units: 14, maxUnits: 300, commission: 25, loyalty: 50, active: true, interval: 5,
        stock: [{ index: 1, name: 'Purple Haze V2', product: 'Weed', quality: 96, price: 90, count: 14 }], items: [{ slot: 4, label: 'Purple Haze V2', count: 6 }] } });
    await wait(150);
    await shot('dealer');
    await page.evaluate(() => { window.__responses['dealer:collect'] = { ok: true, info: null }; });
    await page.click('#collect');
    await wait(100);
    check(posts.some((x) => x.b.view === 'dealer' && x.b.action === 'collect'), 'dealer : récupérer l\'argent');
    await send({ action: 'open', view: 'dealer', data: { id: 2, label: 'Chamberlain Hills', zone: 'Sud', cash: 0, units: 0, maxUnits: 300, commission: 25, loyalty: 50, active: true, interval: 5,
        stock: [], items: [], group: 'Les Verts' } });
    await wait(150);
    check((await page.textContent('.panel')).includes('Les Verts'), 'dealer du groupe : nom du groupe affiché');
    await shot('dealer_groupe');
    await send({ action: 'open', view: 'hire', data: { label: 'Rancho', zone: 'Sud', taken: false, cost: 5000, mine: 1, max: 4, commission: 25, group: 'Les Verts' } });
    await wait(150);
    const hireTxt = await page.textContent('.panel');
    check(hireTxt.includes('Dealer du groupe : Les Verts') && hireTxt.includes('dealers du groupe : 1 / 4'), 'recrutement : pour le groupe, compteur du groupe');
    await shot('hire_groupe');
    await send({ action: 'open', view: 'property', data: { id: 'motel_pinkcage', label: 'Chambre de motel', mine: true, owned: true, cashBox: 4880, heat: 8, stations: 5, maxStations: 8, maxEmployees: 1,
        employees: [{ id: 1, type: 'botaniste', name: 'Gus', status: 'unpaid' }], types: [{ id: 'botaniste', label: 'Botaniste', icon: '🌱', hireCost: 2000, salary: 120, desc: 'Arrose, met de l\'engrais, récolte et replante.' }] } });
    await wait(150);
    check((await page.textContent('.panel')).includes('Pas payé'), 'propriété : employé non payé signalé');
    await shot('propriete');
    await send({ action: 'open', view: 'business', data: { id: 'laverie_mirror', type: 'laverie', label: 'Laverie de Mirror Park', owned: true, mine: true, price: 120000, dailyLimit: 30000,
        minutes: 40, fee: 12, minDeposit: 500, dirty: 52000, used: 0, pending: 0 } });
    await wait(150);
    await page.fill('#amount', '10000');
    await page.click('#dep');
    await wait(100);
    check(posts.some((x) => x.b.view === 'business' && x.b.action === 'deposit' && x.b.args.amount === 10000), 'blanchiment : dépôt envoyé');
    await shot('blanchiment');
    await send({ action: 'open', view: 'choice', data: { title: 'Pot de culture', choices: [{ id: 1, label: 'Ouvrir' }, { id: 2, label: 'Ramasser' }] } });
    await wait(100);
    await page.click('[data-c="2"]');
    await wait(100);
    check(posts.some((x) => x.p === 'choice' && x.b.id === 2), 'menu de choix [E]');

    check(errors.length === 0, `aucune erreur JavaScript${errors.length ? ' : ' + errors.join(' | ') : ''}`);
    await browser.close();
    console.log(`\n${count - fails}/${count} vérifications OK`);
    process.exit(fails ? 1 : 0);
})();
