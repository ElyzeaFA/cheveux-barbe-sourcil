// =====================================================================
//  ELYZEA TRAFIC · interface (vanilla JS)
//  Vues : phone, station (pot / mélangeur / labo), dealer, hire, property,
//  business, choice, minigame, input. Le serveur revérifie tout.
// =====================================================================
const root = document.getElementById('root');
const RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'elyzea_trafic';
let view = null;          // vue ouverte
let data = null;          // données de la vue
let ui = {};              // état local de la vue (onglet, sélection…)

function post(path, body) {
    return fetch(`https://${RES}/${path}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) })
        .then((r) => r.json()).catch(() => ({}));
}
const act = (v, action, args) => post('action', { view: v, action, args: args || {} });
const esc = (s) => String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const money = (n) => `${Math.floor(Number(n) || 0).toLocaleString('fr-FR')} $`;
const $ = (sel) => root.querySelector(sel);
const $$ = (sel) => Array.from(root.querySelectorAll(sel));
function toast(text, kind) {
    const el = document.createElement('div');
    el.className = `toast ${kind || ''}`;
    el.textContent = text;
    document.getElementById('toasts').appendChild(el);
    setTimeout(() => el.remove(), 3500);
}
function close() { post('close'); hide(); }
function hide() { view = null; data = null; ui = {}; root.classList.add('hidden'); root.innerHTML = ''; stopGame(); }
// Liste Lua → tableau JS (une table Lua vide peut arriver en {} au lieu de [])
const arr = (x) => Array.isArray(x) ? x : (x && typeof x === 'object' ? Object.values(x) : []);
const nowSec = () => Math.floor(Date.now() / 1000);
function left(t) {
    const s = Math.max(0, (t || 0) - nowSec());
    const m = Math.floor(s / 60);
    return m >= 1 ? `${m} min ${String(s % 60).padStart(2, '0')}` : `${s} s`;
}

// ---------------------------------------------------------------- calculs du mélange (aperçu, comme le serveur)
const MX = {
    clean(list, d) {
        const out = [];
        for (const e of arr(list)) if (d.effects[e] && !out.includes(e) && out.length < d.max) out.push(e);
        return out;
    },
    tier(q, d) { let t = d.tiers[0]; for (const x of d.tiers) if (q >= x.min) t = x; return t; },
    value(pid, q, effects, d) {
        const p = d.products[pid]; if (!p) return 0;
        const n = MX.clean(effects, d).length;
        return Math.max(1, Math.floor(p.basePrice * MX.tier(q, d).mult * (1 + n * d.bonus) + 0.5));
    },
    combine(effects, ingId, d) {
        const cur = MX.clean(effects, d); const applied = [];
        const ing = d.ingredients[ingId];
        if (!ing) return { effects: cur, applied };
        for (const m of arr(ing.mutations)) {
            const i = cur.indexOf(m[0]);
            if (i >= 0 && !cur.includes(m[1])) { cur[i] = m[1]; applied.push(m); }
        }
        if (ing.effect && !cur.includes(ing.effect) && cur.length < d.max) cur.push(ing.effect);
        return { effects: MX.clean(cur, d), applied };
    },
    quality(base, ingId, d) {
        const ing = d.ingredients[ingId];
        return Math.min(100, Math.max(1, Math.round((Number(base) || 50) + (ing ? ing.quality : 0))));
    },
};
function fx(e, d) { const x = d && d.effects ? d.effects[e] : null; return x ? `<span class="chip" style="color:${x.color}">${x.icon} ${esc(x.label)}</span>` : ''; }
function fxList(list, d) { list = arr(list); return list.length ? list.map((e) => fx(e, d)).join('') : '<span class="muted">aucun effet</span>'; }

// ---------------------------------------------------------------- messages de Lua
window.addEventListener('message', (ev) => {
    const m = ev.data || {};
    if (m.action === 'open') { view = m.view; data = m.data || {}; ui = {}; root.classList.remove('hidden'); render(); }
    else if (m.action === 'update' && m.view === view) { data = m.data || data; render(); }
    else if (m.action === 'close') hide();
    else if (m.action === 'phoneMessage' && view === 'phone') { (data.messages = arr(data.messages)).push(m.data); if (ui.tab === 'msg' || !ui.tab) render(); }
    else if (m.action === 'phoneOrder' && view === 'phone') {
        if (!Array.isArray(data.orders)) data.orders = arr(data.orders);
        const list = data.orders;
        const i = list.findIndex((o) => o.id === m.data.id);
        if (m.data.order) { if (i >= 0) list[i] = m.data.order; else list.push(m.data.order); } else if (i >= 0) list.splice(i, 1);
        render();
    }
});
document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && view && view !== 'minigame') {
        if (view === 'input') post('input', { value: null }).then(hide); else close();
    }
    if (view === 'minigame' && (e.code === 'Space' || e.key === 'e' || e.key === 'E' || e.key === 'Enter')) stopCursor();
});

function render() {
    const r = RENDER[view];
    if (!r) return;
    root.innerHTML = r();
    (BIND[view] || (() => {}))();
}

// =====================================================================
//  TÉLÉPHONE
// =====================================================================
function phoneHeader() {
    const heat = Number(data.heat) || 0;
    const hot = heat >= 70 ? 'bad' : heat >= 40 ? 'warn' : 'good';
    return `<div class="notch"><span>${new Date().toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' })}</span><span>📶 🔋</span></div>
    <div class="ph-head"><div class="title"><h2>☎ Burner</h2><span class="tag ${hot}">🔥 ${heat}</span></div>
    <div class="heatrow"><span>Chaleur</span><div class="bar heat"><i style="width:${heat}%"></i></div><span>${esc(data.zone)} · ${Number(data.zoneHeat) || 0}</span></div></div>`;
}
function phoneTabs() {
    const pend = arr(data.orders).filter((o) => o.status === 'pending').length;
    const t = ui.tab || 'msg';
    return `<div class="ph-tabs">
      <button data-tab="msg" class="${t === 'msg' ? 'on' : ''}"><span>💬</span>Messages${pend ? `<i class="badge">${pend}</i>` : ''}</button>
      <button data-tab="prod" class="${t === 'prod' ? 'on' : ''}"><span>🧪</span>Produits</button>
      <button data-tab="team" class="${t === 'team' ? 'on' : ''}"><span>👥</span>Équipe</button></div>`;
}
function orderCard(o) {
    if (o.status === 'accepted') {
        return `<div class="order accepted"><div class="who"><span>📦 ${esc(o.client)}</span><span class="tag good">En cours · ${left(o.deadline)}</span></div>
        <div class="what">${o.qty} × <b>${esc(o.strainName)}</b> (${esc(o.productLabel)}) · <span class="money">${money(o.offer)}</span></div>
        <div class="muted">${o.spot && o.spot.kind === 'drop' ? 'Dead drop : dépose le colis au point GPS.' : 'Rendez-vous : remets la commande au client.'}</div>
        <div class="actions"><button data-gps="${o.id}">📍 GPS</button><button class="danger" data-refuse="${o.id}">Annuler</button></div></div>`;
    }
    return `<div class="order"><div class="who"><span>💬 ${esc(o.client)}</span><span class="tag warn">${left(o.expires)}</span></div>
      <div class="what">${o.qty} × <b>${esc(o.strainName)}</b> (${esc(o.productLabel)}) · offre <span class="money">${money(o.offer)}</span></div>
      <div class="actions"><button class="primary" data-accept="${o.id}">Accepter</button><button class="danger" data-refuse="${o.id}">Refuser</button></div>
      ${o.countered ? '<div class="muted" style="margin-top:6px">Contre-proposition déjà faite.</div>' :
        `<div class="row" style="margin-top:6px"><input type="number" min="1" max="${o.offer * 3}" value="${Math.round(o.offer * 1.15)}" data-counterv="${o.id}"><button class="fit" data-counter="${o.id}">Contre-offre</button></div>`}</div>`;
}
function tabMessages() {
    const orders = arr(data.orders);
    const samples = arr(data.samples);
    const msgs = arr(data.messages).slice(-25);
    return `<div class="prospect"><b>🤝 Prospection</b><div class="muted">Donne un échantillon gratuit à un passant (moins de 3 m) pour gagner un client.</div>
      ${samples.length ? `<div class="row" style="margin-top:6px"><select id="sample">${samples.map((s) => `<option value="${s.slot}">${esc(s.label)} ×${s.count}</option>`).join('')}</select><button class="fit primary" id="give">Donner</button></div>`
        : '<div class="muted" style="margin-top:6px">Aucun produit fini sur toi.</div>'}</div>
      <h3>Commandes</h3>${orders.length ? orders.map(orderCard).join('') : '<div class="empty">Aucune commande pour l\'instant.</div>'}
      <h3>Messages</h3>${msgs.length ? msgs.map((m) => `<div class="msg ${esc(m.from)}">${m.client ? `<small>${esc(m.client)}${m.phone ? ' · ' + esc(m.phone) : ''}</small>` : ''}${esc(m.text)}</div>`).join('') : '<div class="empty">Pas de message.</div>'}`;
}
function tabProducts() {
    const list = arr(data.products);
    if (!list.length) return '<div class="empty">Aucune variété découverte.<br>Passe un produit brut au mélangeur pour en créer une.</div>';
    return `<h3>Variétés découvertes</h3>` + list.map((p) => `<div class="strain"><div class="top"><span class="name">${esc(p.name)}</span><span class="tag">${esc(p.productLabel)} · ${esc(p.tier)} ${p.best}%</span></div>
      <div style="margin:6px 0">${arr(p.effects).map((e) => `<span class="chip">${esc(EFFECT_LABELS[e] || e)}</span>`).join('') || '<span class="muted">aucun effet</span>'}</div>
      <div class="muted">Valeur : ${money(p.value)} l'unité · prix conseillé max ${money(p.value * 3)}</div>
      <div class="row" style="margin-top:6px"><input type="number" min="1" max="${p.value * 3}" value="${p.price}" data-pricev="${esc(p.key)}"><button class="fit" data-price="${esc(p.key)}">Fixer le prix</button><button class="fit small" data-rename="${esc(p.key)}">✏️</button></div>
      ${ui.renaming === p.key ? `<div class="row" style="margin-top:6px"><input maxlength="24" id="rnv" value="${esc(p.name)}"><button class="fit small primary" id="rnok">OK</button></div>` : ''}</div>`).join('');
}
const EFFECT_LABELS = { speed: '⚡ Vitesse', low_gravity: '🪐 Apesanteur', glow: '✨ Lumineux', healing: '❤️ Soin', paranoia: '👁️ Paranoïa', drunk: '🥴 Ivresse', big_head: '🤯 Grosse tête' };
function tabTeam() {
    const t = data.team || {};
    const st = { ok: ['good', 'Au travail'], idle: ['', 'Rien à faire'], unpaid: ['bad', 'Pas payé'], noshelf: ['warn', 'Pas d\'étagère'] };
    let h = '<h3>Propriétés</h3>';
    h += arr(t.properties).length ? arr(t.properties).map((p) => `<div class="card"><div class="row"><b>${esc(p.label)}</b><span class="fit tag ${p.heat >= 40 ? 'warn' : ''}">🔥 ${p.heat}</span></div>
      <div class="muted">${p.stations} poste(s) · caisse ${money(p.cashBox)}</div>
      ${arr(p.employees).map((e) => `<div class="row" style="margin-top:4px"><span>${e.icon} ${esc(e.name)} <span class="muted">${esc(e.label)}</span></span><span class="fit tag ${(st[e.status] || ['', ''])[0]}">${(st[e.status] || ['', e.status || '—'])[1]}</span></div>`).join('')}</div>`).join('')
        : '<div class="empty">Aucune propriété.</div>';
    h += '<h3>Dealers</h3>';
    h += arr(t.dealers).length ? arr(t.dealers).map((d) => `<div class="card"><div class="row"><b>${esc(d.label)}${d.group ? ` <span class="tag">👥 ${esc(d.group)}</span>` : ''}</b><span class="fit tag ${d.active ? 'good' : ''}">${d.active ? 'Actif' : 'En pause'}</span></div>
      <div class="muted">${esc(d.zone)} · stock ${d.stock} unité(s) · commission ${d.commission} % · fidélité ${d.loyalty} %</div>
      <div>À récupérer : <b class="money" style="color:var(--accent)">${money(d.cash)}</b></div></div>`).join('') : '<div class="empty">Aucun dealer. Recrute-en à un coin de deal.</div>';
    h += '<h3>Blanchiment</h3>';
    h += arr(t.businesses).length ? arr(t.businesses).map((b) => `<div class="card"><b>${esc(b.label)}</b><div class="muted">Aujourd'hui : ${money(b.used)} / ${money(b.limit)} · commission ${b.fee} %</div>
      <div>${b.pending > 0 ? (b.finish > nowSec() ? `En cours : ${money(b.pending)} · ${left(b.finish)}` : `<span style="color:var(--accent)">Prêt : ${money(b.pending)}</span>`) : '<span class="muted">Aucun dépôt en cours.</span>'}</div></div>`).join('') : '<div class="empty">Aucun commerce.</div>';
    h += '<h3>Clients</h3>';
    h += arr(data.clients).length ? arr(data.clients).map((c) => `<div class="card"><div class="row"><b>${esc(c.name)}</b><span class="fit muted">${esc(c.phone)}</span></div>
      <div class="muted">Aime : ${esc(c.product)} ${arr(c.effects).map((e) => EFFECT_LABELS[e] || e).join(', ')} · budget ${money(c.budget)}</div>
      <div class="stat"><span>Addiction</span><div class="bar fert"><i style="width:${c.addiction}%"></i></div><b>${c.addiction}%</b></div>
      <div class="stat"><span>Fidélité</span><div class="bar"><i style="width:${c.loyalty}%"></i></div><b>${c.loyalty}%</b></div></div>`).join('') : '<div class="empty">Aucun client.</div>';
    return h;
}

const RENDER = {};
const BIND = {};
RENDER.phone = () => {
    const t = ui.tab || 'msg';
    const body = t === 'msg' ? tabMessages() : t === 'prod' ? tabProducts() : tabTeam();
    return `<div class="phone"><div class="screen">${phoneHeader()}<div class="ph-body" id="phbody">${body}</div>${phoneTabs()}</div></div>`;
};
BIND.phone = () => {
    const b = $('#phbody');
    if ((ui.tab || 'msg') === 'msg' && b && ui.keepScroll == null) b.scrollTop = 0;
    $$('[data-tab]').forEach((el) => el.onclick = () => { ui.tab = el.dataset.tab; render(); });
    $$('[data-accept]').forEach((el) => el.onclick = async () => {
        el.disabled = true;
        const r = await act('phone', 'accept', { id: Number(el.dataset.accept) });
        if (!r.ok) toast(r.msg || 'Impossible.', 'error');
    });
    $$('[data-refuse]').forEach((el) => el.onclick = async () => { el.disabled = true; await act('phone', 'refuse', { id: Number(el.dataset.refuse) }); });
    $$('[data-counter]').forEach((el) => el.onclick = async () => {
        const id = Number(el.dataset.counter);
        const v = Number($(`[data-counterv="${id}"]`).value);
        el.disabled = true;
        const r = await act('phone', 'counter', { id, price: v });
        if (!r.ok) { toast(r.msg || 'Impossible.', 'error'); el.disabled = false; }
        else toast(r.accepted ? 'Contre-offre acceptée !' : 'Le client refuse.', r.accepted ? '' : 'error');
    });
    $$('[data-gps]').forEach((el) => el.onclick = () => { act('phone', 'gps', { id: Number(el.dataset.gps) }); toast('Point GPS placé.'); });
    $$('[data-price]').forEach((el) => el.onclick = async () => {
        const key = el.dataset.price;
        const v = Number($(`[data-pricev="${CSS.escape(key)}"]`).value);
        const r = await act('phone', 'setPrice', { key, price: v });
        if (r.ok) { const p = data.products.find((x) => x.key === key); if (p) p.price = r.price; toast('Prix enregistré.'); render(); }
        else toast(r.msg || 'Prix invalide.', 'error');
    });
    $$('[data-rename]').forEach((el) => el.onclick = () => { ui.renaming = ui.renaming === el.dataset.rename ? null : el.dataset.rename; render(); });
    const rnok = $('#rnok');
    if (rnok) rnok.onclick = async () => {
        const key = ui.renaming;
        const p = data.products.find((x) => x.key === key);
        const r = await act('phone', 'rename', { key, name: $('#rnv').value });
        if (r.ok) { if (p) p.name = r.name; ui.renaming = null; render(); } else toast(r.msg || 'Nom invalide.', 'error');
    };
    const give = $('#give');
    if (give) give.onclick = () => act('phone', 'sample', { slot: Number($('#sample').value) });
};
// rafraîchissement des compteurs (temps restant) et des données toutes les 20 s
setInterval(() => { if (view === 'phone' && !(document.activeElement && document.activeElement.tagName === 'INPUT')) render(); }, 5000);
setInterval(async () => {
    if (view !== 'phone') return;
    const r = await act('phone', 'refresh');
    if (r.ok && r.data && view === 'phone' && !(document.activeElement && document.activeElement.tagName === 'INPUT')) { data = r.data; render(); }
}, 20000);

// =====================================================================
//  POSTES
// =====================================================================
function panel(title, body, wide) {
    return `<div class="panel ${wide ? 'wide' : ''}"><header><h2>${title}</h2><button class="x" id="x">✕</button></header>${body}</div>`;
}
function bindClose() { const x = $('#x'); if (x) x.onclick = close; }

function potBody(d) {
    const p = d.pot || {};
    let h = '';
    if (!p.plant) {
        h += `<div class="card"><b>Pot vide</b><div class="muted">Plante une graine. Arrose et mets de l'engrais : la qualité dépend de l'entretien.</div>
          <div class="row" style="margin-top:8px">${arr(d.seeds).length ? arr(d.seeds).map((s) => `<button data-seed="${esc(s.item)}">🌱 ${esc(s.label)} (${s.count})</button>`).join('') : '<span class="muted">Aucune graine sur toi.</span>'}</div></div>`;
    } else {
        h += `<div class="card"><div class="row"><b>🌿 ${p.plant === 'coca' ? 'Coca' : 'Weed'} · stade ${p.stage}/4</b><span class="fit tag ${p.ready ? 'good' : ''}">${p.ready ? 'Prête !' : 'En pousse'}</span></div>
          <div class="stat"><span>Pousse</span><div class="bar"><i style="width:${p.growth}%"></i></div><b>${p.growth}%</b></div>
          <div class="stat"><span>Qualité</span><div class="bar"><i style="width:${p.quality}%;background:#ffd23f"></i></div><b>${p.quality}%</b></div></div>`;
    }
    h += `<div class="card"><div class="stat"><span>💧 Eau</span><div class="bar water"><i style="width:${p.water}%"></i></div><b>${p.water}%</b></div>
      <div class="stat"><span>🧴 Engrais</span><div class="bar fert"><i style="width:${p.fert}%"></i></div><b>${p.fert}%</b></div>
      <div class="muted">${p.lamp ? '💡 Lampe UV à proximité : pousse plus rapide.' : 'Pas de lampe UV à côté (bonus de pousse et de qualité).'}</div></div>
      <div class="grid2"><button id="water" ${d.has && d.has.water ? '' : 'disabled'}>💧 Arroser (${esc(d.labels.water)} ×${d.has.water})</button>
      <button id="fert" ${d.has && d.has.fert ? '' : 'disabled'}>🧴 Engrais (×${d.has.fert})</button></div>
      <div class="row" style="margin-top:8px">${p.ready ? '<button class="primary" id="harvest">✂️ Récolter</button>' : ''}${p.plant ? '<button class="danger" id="uproot">Arracher</button>' : '<button class="danger" id="pickup">Ramasser le pot</button>'}</div>`;
    return h;
}

function mixerBody(d) {
    const m = d.mixer || {}; const defs = d.defs;
    const items = arr(m.items);
    if (ui.sel == null && items.length) ui.sel = 0;
    if (ui.ing == null) ui.ing = 'none';
    const it = items[ui.sel];
    let h = '<h3>1 · Produit</h3>';
    h += items.length ? `<div class="items">${items.map((x, i) => `<div class="item ${i === ui.sel ? 'sel' : ''}" data-item="${i}"><b>${esc(x.strainName || x.label)}</b>
        ${esc(defs.products[x.product].label)} · ${x.quality}% · ×${x.count}<div>${fxList(x.effects, defs)}</div></div>`).join('')}</div>`
        : '<div class="empty">Aucun produit brut ou fini sur toi (weed, méth, cocaïne).</div>';
    h += '<h3>2 · Ingrédient</h3><div class="ings">';
    h += `<div class="ing ${ui.ing === 'none' ? 'sel' : ''}" data-ing="none">∅ Aucun<small>conditionner tel quel</small></div>`;
    for (const id of defs.ingredientOrder) {
        const ing = arr(m.ingredients).find((x) => x.id === id);
        if (!ing) continue;
        const e = defs.effects[ing.effect];
        h += `<div class="ing ${ui.ing === id ? 'sel' : ''} ${ing.count ? '' : 'none'}" data-ing="${id}">${esc(ing.label)}<small>${e ? e.icon + ' ' + esc(e.label) : ''} · ×${ing.count}</small></div>`;
    }
    h += '</div>';
    if (it) {
        const ingCount = ui.ing === 'none' ? 999 : ((arr(m.ingredients).find((x) => x.id === ui.ing)) || { count: 0 }).count;
        const maxQ = Math.max(1, Math.min(it.count, ingCount, m.maxBatch || 10));
        ui.qty = Math.min(ui.qty || 1, maxQ);
        const res = ui.ing === 'none' ? { effects: MX.clean(it.effects, defs), applied: [] } : MX.combine(it.effects, ui.ing, defs);
        const q = ui.ing === 'none' ? it.quality : MX.quality(it.quality, ui.ing, defs);
        const tier = MX.tier(q, defs);
        const val = MX.value(it.product, q, res.effects, defs);
        if (ui.name == null) ui.name = it.strainName ? it.strainName + (ui.ing === 'none' ? '' : ' +') : '';
        const secs = (m.base || 4) + (m.perUnit || 1.2) * ui.qty;
        h += `<h3>3 · Quantité et nom</h3><div class="row"><input type="range" min="1" max="${maxQ}" value="${ui.qty}" id="qty"><span class="fit"><b>${ui.qty}</b> / ${maxQ}</span></div>
          <input id="name" maxlength="24" placeholder="Nom de ta variété (ex. Purple Haze V2)" value="${esc(ui.name)}" style="margin-top:8px">
          <div class="preview"><div class="row"><div><div class="muted">Résultat</div><div>${fxList(res.effects, defs)}</div></div>
          <div class="fit" style="text-align:right"><div class="value">${money(val)}</div><div class="muted">${esc(tier.label)} · ${q}% · l'unité</div></div></div>
          ${res.applied.length ? `<div class="mut">Mutation : ${res.applied.map((a) => `${esc(defs.effects[a[0]].label)} → ${esc(defs.effects[a[1]].label)}`).join(', ')}</div>` : ''}
          <div class="muted">Durée : ${secs.toFixed(0)} s · ${ui.ing === 'none' ? '' : `${ui.qty} × ${esc((arr(m.ingredients).find((x) => x.id === ui.ing) || {}).label || '')}`}</div></div>
          <button class="primary" id="mix" style="width:100%;margin-top:10px" ${ingCount < 1 ? 'disabled' : ''}>🧪 Mélanger</button>`;
    }
    // recette automatique (manutentionnaire)
    const a = m.auto;
    h += `<h3>Recette automatique (employé manutentionnaire)</h3><div class="card">
      ${a ? `<div>Actuelle : <b>${esc(defs.products[a.product] ? defs.products[a.product].label : a.product)}</b> + ${esc(a.ingredient === 'none' ? 'aucun ingrédient' : (defs.ingredients[a.ingredient] || {}).label)} → « ${esc(a.name)} »</div>` : '<div class="muted">Aucune : le manutentionnaire ne touche pas à ce mélangeur.</div>'}
      <div class="row" style="margin-top:8px"><select id="aprod">${Object.keys(defs.products).map((k) => `<option value="${k}">${esc(defs.products[k].label)}</option>`).join('')}</select>
      <select id="aing"><option value="none">Aucun ingrédient</option>${defs.ingredientOrder.map((k) => `<option value="${k}">${esc(defs.ingredients[k].label)}</option>`).join('')}</select></div>
      <div class="row" style="margin-top:6px"><input id="aname" maxlength="24" placeholder="Nom de la variété"><button class="fit" id="asave">Enregistrer</button>${a ? '<button class="fit danger" id="aclear">Retirer</button>' : ''}</div></div>
      <button class="danger" id="pickup" style="margin-top:6px">Ramasser le mélangeur</button>`;
    return h;
}

function labBody(d) {
    const l = d.lab || {};
    let h = l.busy ? '<div class="card"><span class="tag warn">Poste occupé</span></div>' : '';
    h += arr(l.recipes).map((r) => `<div class="card"><div class="row"><b>${r.icon} ${esc(r.label)}</b><span class="fit muted">${r.seconds} s · ${r.minigames} mini-jeu(x)</span></div>
      <div style="margin:6px 0">${arr(r.inputs).map((i) => `<span class="tag ${i.have >= i.need ? 'good' : 'bad'}">${i.need} × ${esc(i.label)} (${i.have})</span>`).join(' ')} → <b>${r.output.count} × ${esc(r.output.label)}</b></div>
      <button class="primary" data-lab="${r.id}" ${r.can && !l.busy ? '' : 'disabled'}>Lancer</button></div>`).join('') || '<div class="empty">Aucune recette pour ce poste.</div>';
    h += '<div class="muted">Les mini-jeux de précision font monter la qualité (0 à 100 %). Arrête le curseur dans la zone verte (Espace / clic).</div>';
    h += '<button class="danger" id="pickup" style="margin-top:10px">Ramasser le poste</button>';
    return h;
}

RENDER.station = () => {
    const d = data;
    if (!d.mine) return panel(`${d.icon} ${esc(d.label)}`, '<div class="empty">Ce poste n\'est pas à toi.</div>');
    let body = '';
    if (d.type === 'pot') body = potBody(d);
    else if (d.type === 'mixer') body = mixerBody(d);
    else if (d.type === 'oven' || d.type === 'press') body = labBody(d);
    else body = '<button class="danger" id="pickup">Ramasser</button>';
    return panel(`${d.icon} ${esc(d.label)}`, body, d.type === 'mixer');
};
BIND.station = () => {
    bindClose();
    const on = (sel, fn) => { const el = $(sel); if (el) el.onclick = fn; };
    const quick = async (action, args) => {
        const r = await act('station', action, args);
        if (r.info) { data = r.info; render(); }
    };
    $$('[data-seed]').forEach((el) => el.onclick = () => quick('plant', { seed: el.dataset.seed }));
    on('#water', () => quick('water'));
    on('#fert', () => quick('fert'));
    on('#harvest', () => act('station', 'harvest'));
    on('#uproot', () => act('station', 'uproot'));
    on('#pickup', () => act('station', 'pickup'));
    $$('[data-lab]').forEach((el) => el.onclick = () => act('station', 'lab', { recipe: el.dataset.lab }));
    // mélangeur
    $$('[data-item]').forEach((el) => el.onclick = () => { ui.sel = Number(el.dataset.item); ui.name = null; render(); });
    $$('[data-ing]').forEach((el) => el.onclick = () => { ui.ing = el.dataset.ing; render(); });
    const qty = $('#qty'); if (qty) qty.oninput = () => { ui.qty = Number(qty.value); render(); };
    const name = $('#name'); if (name) name.oninput = () => { ui.name = name.value; };
    on('#mix', () => {
        const it = data.mixer.items[ui.sel];
        const n = (ui.name || '').trim();
        if (n.length < 3) return toast('Donne un nom à ta variété (3 caractères minimum).', 'error');
        act('station', 'mix', { slot: it.slot, ingredient: ui.ing, qty: ui.qty || 1, name: n });
    });
    on('#asave', () => quick('auto', { product: $('#aprod').value, ingredient: $('#aing').value, name: $('#aname').value }));
    on('#aclear', () => quick('auto', { ingredient: null }));
};

// =====================================================================
//  DEALER
// =====================================================================
RENDER.hire = () => panel('🧍 Coin de deal', `<div class="card"><b>${esc(data.label)}</b> <span class="muted">· ${esc(data.zone)}</span>
    ${data.group ? `<div style="margin-top:6px"><span class="tag good">👥 Dealer du groupe : ${esc(data.group)}</span> <span class="muted">géré par les membres qui ont la permission « dealers »</span></div>` : ''}
    <div class="muted" style="margin-top:6px">Un dealer vend seul le stock que tu lui confies, même quand tu n'es pas là. Il garde ${data.commission} % des ventes.</div>
    <div style="margin-top:6px">Recrutement : <b>${money(data.cost)}</b> · ${data.group ? "dealers du groupe" : "tes dealers"} : ${data.mine} / ${data.max}</div></div>
    ${data.taken ? '<div class="empty">Ce coin est déjà tenu.</div>' : `<button class="primary" id="hire" ${data.mine >= data.max ? 'disabled' : ''}>Recruter</button>`}`);
BIND.hire = () => { bindClose(); const b = $('#hire'); if (b) b.onclick = () => act('hire', 'hire'); };

RENDER.dealer = () => {
    const d = data;
    if (d.other) return panel('🧍 ' + esc(d.label), '<div class="empty">Ce dealer ne travaille pas pour toi.</div>');
    const items = arr(d.items);
    return panel(`${d.group ? '👥' : '💼'} ${esc(d.label)}${d.group ? ` <span class="tag">${esc(d.group)}</span>` : ''}`, `<div class="grid3"><div class="card"><div class="muted">À récupérer</div><b style="color:var(--accent)">${money(d.cash)}</b></div>
      <div class="card"><div class="muted">Stock</div><b>${d.units} / ${d.maxUnits}</b></div><div class="card"><div class="muted">Commission · fidélité</div><b>${d.commission} % · ${d.loyalty} %</b></div></div>
      <div class="muted">${esc(d.zone)} · ventes toutes les ${d.interval} min environ · prix = tes prix fixés dans le téléphone.</div>
      <h3>Stock confié</h3><div class="list">${arr(d.stock).length ? arr(d.stock).map((s) => `<div class="card"><div class="row"><span><b>${esc(s.name)}</b> <span class="muted">${esc(s.product)} · ${s.quality}% · ${money(s.price)}</span></span><span class="fit">×${s.count}</span></div>
        <div class="row" style="margin-top:6px"><input type="number" min="1" max="${s.count}" value="${s.count}" data-wv="${s.index}"><button class="fit small" data-w="${s.index}">Reprendre</button></div></div>`).join('') : '<div class="empty">Rien en stock.</div>'}</div>
      <h3>Confier du stock</h3>${items.length ? `<div class="row"><select id="dslot">${items.map((i) => `<option value="${i.slot}" data-max="${i.count}">${esc(i.label)} ×${i.count}</option>`).join('')}</select>
        <input type="number" id="dqty" min="1" value="1" class="fit" style="width:90px"><button class="fit primary" id="dep">Déposer</button></div>` : '<div class="muted">Aucun produit fini sur toi.</div>'}
      <div class="row" style="margin-top:12px"><button class="primary" id="collect" ${d.cash > 0 ? '' : 'disabled'}>💵 Récupérer ${money(d.cash)}</button>
      <button id="toggle">${d.active ? '⏸️ Mettre en pause' : '▶️ Reprendre les ventes'}</button><button class="danger" id="fire">Renvoyer</button></div>`, true);
};
BIND.dealer = () => {
    bindClose();
    const upd = (r) => { if (r.info) { data = r.info; render(); } else if (r.msg) toast(r.msg, 'error'); };
    $$('[data-w]').forEach((el) => el.onclick = async () => {
        const i = Number(el.dataset.w);
        upd(await act('dealer', 'withdraw', { index: i, qty: Number($(`[data-wv="${i}"]`).value) }));
    });
    const dep = $('#dep'); if (dep) dep.onclick = async () => upd(await act('dealer', 'deposit', { slot: Number($('#dslot').value), qty: Number($('#dqty').value) }));
    $('#collect').onclick = async () => upd(await act('dealer', 'collect'));
    $('#toggle').onclick = async () => upd(await act('dealer', 'toggle'));
    $('#fire').onclick = async () => upd(await act('dealer', 'fire'));
};

// =====================================================================
//  PROPRIÉTÉ
// =====================================================================
RENDER.property = () => {
    const d = data;
    if (!d.owned) return panel('🏚️ ' + esc(d.label), `<div class="card"><div>Prix : <b>${money(d.price)}</b></div>
      <div class="muted">Labo / serre : jusqu'à ${d.maxStations} postes (pots, lampes, mélangeur, four, presse, étagères) dans un rayon de ${Math.floor(d.radius)} m et ${d.maxEmployees} employé(s).</div></div>
      <button class="primary" id="buy">Acheter</button>`);
    if (!d.mine) return panel('🏚️ ' + esc(d.label), '<div class="empty">Propriété privée.</div>');
    const st = { ok: ['good', 'Au travail'], idle: ['', 'Rien à faire'], unpaid: ['bad', 'Pas payé'], noshelf: ['warn', 'Pas d\'étagère'] };
    return panel('🏚️ ' + esc(d.label), `<div class="grid3"><div class="card"><div class="muted">Caisse des salaires</div><b>${money(d.cashBox)}</b></div>
      <div class="card"><div class="muted">Postes</div><b>${d.stations} / ${d.maxStations}</b></div><div class="card"><div class="muted">Chaleur</div><b>🔥 ${d.heat}</b></div></div>
      <div class="row"><input type="number" id="amount" min="1" placeholder="Montant"><button class="fit" id="dep">Déposer</button><button class="fit" id="wd">Retirer</button></div>
      <h3>Employés (${arr(d.employees).length} / ${d.maxEmployees})</h3>
      ${arr(d.employees).map((e) => { const t = arr(d.types).find((x) => x.id === e.type) || {}; const s = st[e.status] || ['', 'Nouveau'];
        return `<div class="card"><div class="row"><span>${t.icon || '👤'} <b>${esc(e.name)}</b> <span class="muted">${esc(t.label || e.type)} · ${money(t.salary)} / cycle</span></span><span class="fit tag ${s[0]}">${s[1]}</span><button class="fit small danger" data-fire="${e.id}">Renvoyer</button></div></div>`; }).join('') || '<div class="muted">Aucun employé.</div>'}
      <h3>Embaucher</h3>${arr(d.types).map((t) => `<div class="card"><div class="row"><b>${t.icon} ${esc(t.label)}</b><span class="fit muted">${money(t.hireCost)} · ${money(t.salary)} / cycle</span><button class="fit small" data-hire="${t.id}">Embaucher</button></div><div class="muted">${esc(t.desc)}</div></div>`).join('')}
      ${d.resale ? `<button class="danger" id="sell" style="margin-top:6px">Revendre (${money(d.resale)})</button>` : '<div class="muted">Revente possible une fois tous les postes ramassés.</div>'}`, true);
};
BIND.property = () => {
    bindClose();
    const upd = (r) => { if (r.info) { data = r.info; render(); } };
    const on = (sel, fn) => { const el = $(sel); if (el) el.onclick = fn; };
    on('#buy', async () => upd(await act('property', 'buy')));
    on('#sell', async () => upd(await act('property', 'sell')));
    on('#dep', async () => upd(await act('property', 'cash', { mode: 'deposit', amount: Number($('#amount').value) })));
    on('#wd', async () => upd(await act('property', 'cash', { mode: 'withdraw', amount: Number($('#amount').value) })));
    $$('[data-hire]').forEach((el) => el.onclick = async () => upd(await act('property', 'hire', { type: el.dataset.hire })));
    $$('[data-fire]').forEach((el) => el.onclick = async () => upd(await act('property', 'fire', { emp: Number(el.dataset.fire) })));
};

// =====================================================================
//  BLANCHIMENT
// =====================================================================
RENDER.business = () => {
    const d = data;
    const kind = { laverie: '🧺', garage: '🔧', fastfood: '🍔' }[d.type] || '🏪';
    if (!d.owned) return panel(`${kind} ${esc(d.label)}`, `<div class="card"><div>Prix : <b>${money(d.price)}</b></div>
      <div class="muted">Blanchit jusqu'à ${money(d.dailyLimit)} d'argent sale par jour · ${d.minutes} min par dépôt · commission ${d.fee} %.</div></div><button class="primary" id="buy">Acheter</button>`);
    if (!d.mine) return panel(`${kind} ${esc(d.label)}`, '<div class="empty">Ce commerce a déjà un propriétaire.</div>');
    const ready = d.pending > 0 && d.finish && d.finish <= nowSec();
    return panel(`${kind} ${esc(d.label)}`, `<div class="grid3"><div class="card"><div class="muted">Argent sale sur toi</div><b>${money(d.dirty)}</b></div>
      <div class="card"><div class="muted">Aujourd'hui</div><b>${money(d.used)} / ${money(d.dailyLimit)}</b></div><div class="card"><div class="muted">Commission</div><b>${d.fee} %</b></div></div>
      ${d.pending > 0 ? `<div class="card">${ready ? `Prêt : <b style="color:var(--accent)">${money(Math.floor(d.pending * (1 - d.fee / 100)))}</b> propres` : `En cours : ${money(d.pending)} · <b>${left(d.finish)}</b>`}</div>
        <button class="primary" id="collect" ${ready ? '' : 'disabled'}>Récupérer l'argent propre</button>`
        : `<div class="row"><input type="number" id="amount" min="${d.minDeposit}" placeholder="Montant (min ${d.minDeposit} $)"><button class="fit primary" id="dep">Blanchir</button></div>
        <div class="muted" style="margin-top:6px">Un dépôt à la fois. Prêt après ${d.minutes} min (minuterie réelle, même après un redémarrage).</div>`}`);
};
BIND.business = () => {
    bindClose();
    const upd = (r) => { if (r.info) { data = r.info; render(); } };
    const on = (sel, fn) => { const el = $(sel); if (el) el.onclick = fn; };
    on('#buy', async () => upd(await act('business', 'buy')));
    on('#dep', async () => upd(await act('business', 'deposit', { amount: Number($('#amount').value) })));
    on('#collect', async () => upd(await act('business', 'collect')));
};
setInterval(() => { if (view === 'business' && data && data.pending > 0) render(); }, 1000);

// =====================================================================
//  MENU DE CHOIX, SAISIE
// =====================================================================
RENDER.choice = () => `<div class="choice"><h2>${esc(data.title)}</h2>${arr(data.choices).map((c) => `<button data-c="${c.id}">${esc(c.label)}</button>`).join('')}<button class="danger" id="x">Fermer</button></div>`;
BIND.choice = () => {
    $$('[data-c]').forEach((el) => el.onclick = () => { post('choice', { id: Number(el.dataset.c) }); hide(); });
    $('#x').onclick = close;
};
RENDER.input = () => `<div class="choice"><h2>${esc(data.title)}</h2><input id="inp" type="${data.kind === 'number' ? 'number' : 'text'}" maxlength="24" placeholder="${esc(data.placeholder || '')}" value="${esc(data.value || '')}">
  <div class="row" style="margin-top:10px"><button class="primary" id="ok">Valider</button><button id="no">Annuler</button></div></div>`;
BIND.input = () => {
    const inp = $('#inp'); inp.focus();
    const send = (v) => { post('input', { value: v }); hide(); };
    $('#ok').onclick = () => send(inp.value);
    $('#no').onclick = () => send(null);
    inp.onkeydown = (e) => { if (e.key === 'Enter') send(inp.value); };
};

// =====================================================================
//  MINI-JEU DE PRÉCISION : arrêter le curseur dans la zone verte
// =====================================================================
let game = null;
function stopGame() { if (game && game.raf) cancelAnimationFrame(game.raf); game = null; }
RENDER.minigame = () => `<div class="game"><b>🎯 ${esc(data.label)}</b><div class="muted">Espace, E ou clic pour arrêter le curseur dans la zone verte</div>
  <div class="track" id="track"><div class="zone" id="zone"></div><div class="cursor" id="cur"></div></div><div class="res" id="res"></div></div>`;
BIND.minigame = () => {
    stopGame();
    const diff = Math.max(0.8, Number(data.difficulty) || 1);
    const w = Math.max(0.06, 0.13 / diff);                  // demi-largeur de la zone (0 à 1)
    const center = 0.2 + Math.random() * 0.6;
    const zone = $('#zone');
    zone.style.left = `${(center - w) * 100}%`;
    zone.style.width = `${w * 200}%`;
    game = { pos: 0, dir: 1, speed: 0.55 * diff, center, w, last: performance.now(), done: false, start: performance.now() };
    const cur = $('#cur');
    const tick = (t) => {
        if (!game || game.done) return;
        const dt = (t - game.last) / 1000; game.last = t;
        game.pos += game.dir * game.speed * dt;
        if (game.pos >= 1) { game.pos = 1; game.dir = -1; }
        if (game.pos <= 0) { game.pos = 0; game.dir = 1; }
        cur.style.left = `calc(${game.pos * 100}% - 2px)`;
        if (t - game.start > 8000) { finishGame(0); return; }
        game.raf = requestAnimationFrame(tick);
    };
    game.raf = requestAnimationFrame(tick);
    $('#track').onclick = stopCursor;
};
function stopCursor() {
    if (!game || game.done) return;
    const d = Math.abs(game.pos - game.center);
    const score = d <= game.w ? 1 - 0.3 * (d / game.w) : Math.max(0, 0.7 - (d - game.w) * 2.5);
    finishGame(score);
}
function finishGame(score) {
    if (!game) return;
    game.done = true;
    const res = $('#res');
    if (res) {
        res.textContent = score >= 0.9 ? 'Parfait !' : score >= 0.7 ? 'Bien' : score > 0.3 ? 'Moyen' : 'Raté';
        res.style.color = score >= 0.7 ? 'var(--accent)' : score > 0.3 ? 'var(--warn)' : 'var(--bad)';
    }
    setTimeout(() => { post('minigame', { score: Math.round(score * 100) / 100 }); hide(); }, 650);
}
