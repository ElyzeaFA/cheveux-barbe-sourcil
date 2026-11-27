/* =====================================================================
   GMU : organisations criminelles et carte interactive des territoires
   ===================================================================== */
const REL = { A: 'A · Confirmée', B: 'B · Probable', C: 'C · Possible', D: 'D · Douteuse', E: 'E · Non évaluée' };
const RELK = { alliance: 'Alliance', conflit: 'Conflit', rivalite: 'Rivalité', neutre: 'Neutre' };
const relOpts = () => Object.entries(REL).map(([k, l]) => ({ v: k, l }));

MODS.orgs = async () => {
  const r = await api('orgs');
  if (!ok(r)) return;
  main().innerHTML = `<div class="head"><h2>Organisations criminelles</h2><span class="sp"></span><button class="btn" id="mp">🗺️ Carte des territoires</button>${r.level >= 3 ? '<button class="btn gold" id="nw">＋ Nouvelle organisation</button>' : ''}</div>
    <div class="grid g3">${r.list.map((o) => `<div class="panel" data-o="${o.id}" style="cursor:pointer;border-left:4px solid ${esc(o.color)}">
      <div class="row"><b style="font-size:15px">${esc(o.name)}</b><span class="sp" style="flex:1"></span><span class="tag ${/CRITIQUE/i.test(o.threat || '') ? 'bad' : 'warn'}">${esc(o.threat || '?')}</span></div>
      <div class="muted small mono">${esc(o.ref || '')}</div><div class="small" style="margin-top:6px">${esc(o.origin || '')} · ${esc(o.territory || '')}</div>
      <div class="muted small" style="margin-top:4px">${esc(o.status || '')}</div></div>`).join('')}</div>`;
  $$('[data-o]').forEach((el) => (el.onclick = () => OS.go('org', Number(el.dataset.o))));
  $('#mp').onclick = () => OS.go('gmap');
  if ($('#nw')) $('#nw').onclick = () => editOrg({});
};

async function editOrg(o) {
  const v = await UI.form(o.id ? 'Modifier l\'organisation' : 'Nouvelle organisation', [
    { key: 'name', label: 'Nom', value: o.name, required: true }, { key: 'color', label: 'Couleur (#rrggbb)', value: o.color || '#ef4444' },
    { key: 'status', label: 'Statut', value: o.status }, { key: 'threat', label: 'Niveau de menace', value: o.threat },
    { key: 'origin', label: 'Origine / communauté', value: o.origin }, { key: 'territory', label: 'Territoire / point d\'ancrage', value: o.territory },
    { key: 'source', label: 'Source', value: o.source }, { key: 'reliability', label: 'Fiabilité', type: 'select', options: relOpts(), value: o.reliability || 'E' },
    { key: 'annotation', label: 'Annotation', type: 'textarea', value: o.annotation, rows: 5 }], 'Enregistrer', true);
  if (!v) return;
  const r = await api('orgSave', { id: o.id, ...v });
  if (ok(r)) OS.go('org', r.id);
}

MODS.org = async (id) => {
  const r = await api('org', { id });
  if (!ok(r)) return;
  const o = r.org;
  const edit = o.level >= 2;
  const kv = (obj) => Object.entries(obj || {}).map(([k, v]) => `<span class="k">${esc(k)}</span><span>${esc(v)}</span>`).join('');
  main().innerHTML = `<div class="head"><button class="btn ghost" id="bk">← Organisations</button><div><h2 style="color:${esc(o.color)}">${esc(o.name)}</h2>
      <div class="muted small"><span class="mono">${esc(o.ref || '')}</span> · ${esc(o.code || '')} · source : ${esc(o.source || '—')} · fiabilité ${esc(REL[o.reliability] || o.reliability || '?')}</div></div>
    <span class="sp"></span>${edit ? '<button class="btn" id="ed">Modifier</button>' : ''}${(S.me.sections.GMU || 0) >= 3 ? '<button class="btn gold" id="nd">＋ Dossier lié</button>' : ''}</div>
    <div class="banner secret">Document interne · accès réservé aux agents habilités${(S.me.sections.GMU || 0) < 1 ? ' · consultation sur partage, journalisée' : ''}</div>
    <div class="grid g2"><div class="panel gold"><h3 style="margin-top:0">Identification</h3><div class="kv"><span class="k">Statut</span><span>${esc(o.status || '—')}</span>
      <span class="k">Niveau de menace</span><span>${esc(o.threat || '—')}</span><span class="k">Origine / communauté</span><span>${esc(o.origin || '—')}</span>
      <span class="k">Territoire / ancrage</span><span>${esc(o.territory || '—')}</span></div>
      <h3>Ancrage et marqueurs</h3><div class="kv">${kv(o.markers)}</div><h3>Chronologie et statut historique</h3><div class="kv">${kv(o.chronology)}</div></div>
      <div class="panel"><h3 style="margin-top:0">Historique et éléments d'enquête</h3><div class="pre">${esc(o.history || '—')}</div>
        <h3>Annotation</h3><div class="pre" style="font-style:italic">${esc(o.annotation || '—')}</div></div></div>
    <div class="grid g2" style="margin-top:12px">
      <div class="panel"><div class="row"><h3 style="margin:0">Membres connus (${o.members.length})</h3><span style="flex:1"></span>${edit ? '<button class="btn sm" id="am">＋</button>' : ''}</div>
        ${o.members.length ? `<table><tr><th>Nom / alias</th><th>Rang</th><th>Statut</th><th>Fiabilité</th><th></th></tr>${o.members.map((m) => `<tr><td>${m.citizenid ? `<a data-c="${esc(m.citizenid)}" style="cursor:pointer;color:var(--gold-hi)">${esc(m.name)}</a>` : esc(m.name)}<div class="muted small">${esc(m.source || '')} ${esc(m.notes || '')}</div></td>
          <td>${esc(m.rank || '')}</td><td>${esc(m.status || '')}</td><td>${esc(m.reliability || '')}</td><td>${edit ? `<button class="btn sm danger" data-rm="${m.id}">✕</button>` : ''}</td></tr>`).join('')}</table>` : '<div class="empty">Aucun membre identifié.</div>'}
        <div class="row" style="margin-top:12px"><h3 style="margin:0">Alliances et conflits</h3><span style="flex:1"></span>${edit ? '<button class="btn sm" id="ar">＋</button>' : ''}</div>
        ${o.relations.length ? o.relations.map((x) => `<div class="row" style="margin:4px 0"><span class="tag ${x.kind === 'alliance' ? 'ok' : x.kind === 'neutre' ? 'mute' : 'bad'}">${esc(RELK[x.kind] || x.kind)}</span>
          <a data-o="${x.other}" style="cursor:pointer;color:${esc(x.otherColor)}">${esc(x.otherName)}</a><span class="muted small">${esc(x.notes || '')}</span>${edit ? `<button class="btn sm ghost" data-rr="${x.id}">✕</button>` : ''}</div>`).join('') : '<div class="empty">Aucune relation connue.</div>'}
        <h3>Territoires</h3>${o.territories.length ? o.territories.map((t) => `<span class="chip">${esc(t.name)}${t.contested ? ' · contesté' : ''}</span>`).join(' ') : '<div class="empty">Aucun territoire.</div>'}
        <h3>Dossiers liés</h3>${o.dossiers.length ? o.dossiers.map((d) => `<span class="chip" data-d="${d.id}" style="cursor:pointer">${esc(d.ref)} · ${esc(d.title)}</span>`).join(' ') : '<div class="empty">Aucun dossier accessible.</div>'}</div>
      <div class="panel"><div class="row"><h3 style="margin:0">Activités et renseignements</h3><span style="flex:1"></span>${edit ? '<button class="btn sm" id="ae">＋</button>' : ''}</div>
        ${o.events.length ? o.events.map((e) => `<div class="entry"><div class="m"><span class="tag mute">${esc(e.kind)}</span><span>${dt(e.t)}</span><span>${esc(e.author_name)}</span><span>source : ${esc(e.source || '—')} · ${esc(REL[e.reliability] || e.reliability)}</span></div><div class="pre">${esc(e.body)}</div></div>`).join('') : '<div class="empty">Aucune information.</div>'}</div></div>`;
  $('#bk').onclick = () => OS.go('orgs');
  $$('[data-c]').forEach((el) => (el.onclick = () => OS.go('citizen', el.dataset.c)));
  $$('[data-o]').forEach((el) => (el.onclick = () => OS.go('org', Number(el.dataset.o))));
  $$('[data-d]').forEach((el) => (el.onclick = () => OS.go('dossier', Number(el.dataset.d))));
  if ($('#ed')) $('#ed').onclick = () => editOrg(o);
  if ($('#nd')) $('#nd').onclick = () => newDossier(['GMU'], 'GMU', o.id);
  $$('[data-rm]').forEach((b) => (b.onclick = async () => { if (ok(await api('orgMember', { org: id, remove: Number(b.dataset.rm) }))) MODS.org(id); }));
  $$('[data-rr]').forEach((b) => (b.onclick = async () => { if (ok(await api('orgRelation', { org: id, remove: Number(b.dataset.rr) }))) MODS.org(id); }));
  if ($('#am')) $('#am').onclick = async () => {
    const v = await UI.form('Membre connu', [{ key: 'q', label: 'Rechercher un citoyen (facultatif)', type: 'html', html: '<div class="field"><label>Identifiant citoyen (facultatif, voir Base citoyenne)</label><input data-k="cid"></div>' },
      { key: 'name', label: 'Nom ou alias (si pas d\'identifiant)' }, { key: 'rank', label: 'Rang / rôle' }, { key: 'status', label: 'Statut (actif, incarcéré, décédé…)' },
      { key: 'reliability', label: 'Fiabilité', type: 'select', options: relOpts(), value: 'C' }, { key: 'source', label: 'Source' }, { key: 'notes', label: 'Notes' }]);
    if (v && ok(await api('orgMember', { org: id, ...v }))) MODS.org(id);
  };
  if ($('#ar')) $('#ar').onclick = async () => {
    const all = await api('orgs');
    const v = await UI.form('Relation', [{ key: 'other', label: 'Organisation', type: 'select', options: (all.list || []).filter((x) => x.id !== id).map((x) => ({ v: x.id, l: x.name })) },
      { key: 'kind', label: 'Type', type: 'select', options: Object.entries(RELK).map(([k, l]) => ({ v: k, l })) }, { key: 'notes', label: 'Notes' }]);
    if (v && ok(await api('orgRelation', { org: id, other: Number(v.other), kind: v.kind, notes: v.notes }))) MODS.org(id);
  };
  if ($('#ae')) $('#ae').onclick = async () => {
    const v = await UI.form('Activité / renseignement', [{ key: 'kind', label: 'Type', type: 'select', options: [{ v: 'activite', l: 'Activité' }, { v: 'renseignement', l: 'Renseignement' }, { v: 'incident', l: 'Incident' }, { v: 'historique', l: 'Historique' }] },
      { key: 'body', label: 'Contenu', type: 'textarea', required: true, rows: 6 }, { key: 'source', label: 'Source' }, { key: 'reliability', label: 'Fiabilité', type: 'select', options: relOpts(), value: 'C' }]);
    if (v && ok(await api('orgEvent', { org: id, ...v }))) MODS.org(id);
  };
};

// ---------- Carte ----------
// Conversion coordonnées du jeu ↔ image (bornes de Config.Map)
function mapGeo() {
  const m = S.cfg.map;
  const W = 1000; const H = W * ((m.maxY - m.minY) / (m.maxX - m.minX));
  return { W, H, toPx: (x, y) => [((x - m.minX) / (m.maxX - m.minX)) * W, ((m.maxY - y) / (m.maxY - m.minY)) * H], toGame: (px, py) => ({ x: m.minX + (px / W) * (m.maxX - m.minX), y: m.maxY - (py / H) * (m.maxY - m.minY) }) };
}

// Carte réutilisable (GMU, ordinateurs du staff) : zoom molette, glisser, clic
function drawMap(el, opts) {
  const g = mapGeo();
  const vb = { x: 0, y: 0, w: g.W, h: g.H };
  el.innerHTML = `<svg viewBox="0 0 ${g.W} ${g.H}" preserveAspectRatio="xMidYMid meet"><image href="${esc(S.cfg.map.image)}" x="0" y="0" width="${g.W}" height="${g.H}" preserveAspectRatio="none"/><g id="ly"></g><g id="dr"></g></svg>
    <div class="legend" id="lg"></div><div class="hint" id="ht">Molette : zoom · glisser : déplacer</div>`;
  const svg = el.querySelector('svg');
  const set = () => svg.setAttribute('viewBox', `${vb.x} ${vb.y} ${vb.w} ${vb.h}`);
  const pt = (e) => { const r = svg.getBoundingClientRect(); const s = Math.min(r.width / vb.w, r.height / vb.h); const ox = (r.width - vb.w * s) / 2; const oy = (r.height - vb.h * s) / 2; return [vb.x + (e.clientX - r.left - ox) / s, vb.y + (e.clientY - r.top - oy) / s]; };
  svg.onwheel = (e) => { e.preventDefault(); const [px, py] = pt(e); const k = e.deltaY > 0 ? 1.2 : 1 / 1.2; const nw = Math.max(60, Math.min(g.W, vb.w * k)); const nh = nw * (g.H / g.W); vb.x = px - (px - vb.x) * (nw / vb.w); vb.y = py - (py - vb.y) * (nh / vb.h); vb.w = nw; vb.h = nh; set(); };
  let drag = null; let moved = false;
  svg.onmousedown = (e) => { drag = { x: e.clientX, y: e.clientY, vx: vb.x, vy: vb.y }; moved = false; };
  window.onmouseup = () => { drag = null; };
  svg.onmousemove = (e) => { if (!drag) return; const r = svg.getBoundingClientRect(); const s = Math.min(r.width / vb.w, r.height / vb.h); if (Math.abs(e.clientX - drag.x) + Math.abs(e.clientY - drag.y) > 4) moved = true; vb.x = drag.vx - (e.clientX - drag.x) / s; vb.y = drag.vy - (e.clientY - drag.y) / s; set(); };
  svg.onclick = (e) => { if (moved) return; if (opts.onClick) { const [px, py] = pt(e); opts.onClick(g.toGame(px, py), e); } };
  const api2 = {
    g, svg,
    layer: (html) => { svg.querySelector('#ly').innerHTML = html; },
    draft: (html) => { svg.querySelector('#dr').innerHTML = html; },
    legend: (html) => { el.querySelector('#lg').innerHTML = html; el.querySelector('#lg').style.display = html ? '' : 'none'; },
    hint: (t) => { el.querySelector('#ht').textContent = t; },
    poly: (pts) => pts.map((p) => g.toPx(p.x, p.y).map((n) => n.toFixed(1)).join(',')).join(' '),
  };
  return api2;
}

MODS.gmap = async () => {
  const r = await api('territories');
  if (!ok(r)) return;
  const orgs = (await api('orgs')).list || [];
  const canEdit = r.level >= 2;
  main().innerHTML = `<div class="head"><button class="btn ghost" id="bk">← Organisations</button><h2>Carte des territoires</h2><span class="sp"></span>
    <button class="btn" id="hi">Historique</button>${canEdit ? '<button class="btn gold" id="dz">✏️ Tracer une zone</button><button class="btn" id="dp">📍 Point d\'intérêt</button>' : ''}</div>
    <div class="map" id="map"></div><div id="sel" style="margin-top:10px"></div>`;
  $('#bk').onclick = () => OS.go('orgs');
  let mode = null; let pts = [];
  const M = drawMap($('#map'), { onClick: (p) => {
    if (!mode) return;
    pts.push({ x: Math.round(p.x), y: Math.round(p.y) });
    if (mode === 'point') return finish();
    M.draft(`<polyline points="${M.poly(pts)}" fill="rgba(201,162,39,.25)" stroke="#e2c35a" stroke-width="2" vector-effect="non-scaling-stroke"/>${pts.map((q) => { const [x, y] = M.g.toPx(q.x, q.y); return `<circle cx="${x}" cy="${y}" r="3" fill="#e2c35a"/>`; }).join('')}`);
    M.hint(`${pts.length} point(s) · Entrée pour terminer, Échap pour annuler`);
  } });
  const render = () => {
    M.layer(r.list.map((t) => {
      const c = t.color || '#94a3b8';
      if (t.kind === 'point') { const [x, y] = M.g.toPx(t.points[0].x, t.points[0].y); return `<g data-t="${t.id}" style="cursor:pointer"><circle cx="${x}" cy="${y}" r="6" fill="${esc(c)}" stroke="#fff" stroke-width="1.5" vector-effect="non-scaling-stroke"/><title>${esc(t.name)}</title></g>`; }
      return `<polygon data-t="${t.id}" class="zone ${t.contested ? 'contested' : ''}" points="${M.poly(t.points)}" fill="${esc(c)}" stroke="${esc(c)}"><title>${esc(t.name)} · ${esc(t.org || 'Sans organisation')}${t.contested ? ' (contestée)' : ''}</title></polygon>`;
    }).join(''));
    const seen = {};
    M.legend(r.list.filter((t) => t.org && !seen[t.org] && (seen[t.org] = 1)).map((t) => `<div><i style="background:${esc(t.color)}"></i>${esc(t.org)}</div>`).join('') + '<div><i style="border:2px dashed #fff"></i>Zone contestée</div>');
    $$('#map [data-t]').forEach((el) => (el.onclick = (e) => { if (mode) return; e.stopPropagation(); select(r.list.find((t) => t.id === Number(el.dataset.t))); }));
  };
  const select = (t) => {
    $('#sel').innerHTML = `<div class="panel" style="border-left:4px solid ${esc(t.color || '#94a3b8')}"><div class="row"><b>${esc(t.name)}</b><span class="muted">${esc(t.org || 'Sans organisation')}</span>${t.contested ? '<span class="tag bad">Contestée</span>' : ''}<span style="flex:1"></span>
      ${t.org_id ? `<button class="btn sm" id="so">Fiche de l'organisation</button>` : ''}${canEdit ? '<button class="btn sm" id="se">Modifier</button><button class="btn sm danger" id="sx">Retirer</button>' : ''}</div><div class="small muted">${esc(t.notes || '')}</div></div>`;
    if ($('#so')) $('#so').onclick = () => OS.go('org', t.org_id);
    if ($('#se')) $('#se').onclick = () => form(t, t.points);
    if ($('#sx')) $('#sx').onclick = async () => { const v = await UI.form('Retirer de la carte', [{ key: 'reason', label: 'Motif (conservé dans l\'historique)', required: true }]); if (v && ok(await api('territoryRemove', { id: t.id, reason: v.reason }))) MODS.gmap(); };
  };
  const form = async (t, points) => {
    const v = await UI.form(t && t.id ? 'Modifier la zone' : 'Nouvelle zone', [{ key: 'name', label: 'Nom', value: t && t.name, required: true },
      { key: 'org', label: 'Organisation', type: 'select', value: t && t.org_id, options: [{ v: '', l: '— Aucune —' }].concat(orgs.map((o) => ({ v: o.id, l: o.name }))) },
      { key: 'contestedBy', label: 'Contestée par', type: 'select', value: t && t.contested_by, options: [{ v: '', l: '— Non contestée —' }].concat(orgs.map((o) => ({ v: o.id, l: o.name }))) },
      { key: 'notes', label: 'Notes', value: t && t.notes }]);
    if (!v) return;
    const res = await api('territorySave', { id: t && t.id, name: v.name, org: Number(v.org) || null, contestedBy: Number(v.contestedBy) || null, notes: v.notes, kind: (t && t.kind) || (points.length === 1 ? 'point' : 'zone'), points });
    if (ok(res)) MODS.gmap();
  };
  const finish = () => {
    window.__mapDrawing = false; const kind = mode; const p = pts;
    mode = null; pts = []; M.draft(''); M.svg.classList.remove('draw'); M.hint('Molette : zoom · glisser : déplacer');
    if ((kind === 'zone' && p.length < 3) || !p.length) return toast('Une zone demande au moins 3 points.', 'err');
    form({ kind }, p);
  };
  const start = (m) => { window.__mapDrawing = true; mode = m; pts = []; M.svg.classList.add('draw'); M.hint(m === 'zone' ? 'Cliquez pour placer les sommets · Entrée pour terminer' : 'Cliquez sur la carte'); };
  document.onkeydown = (e) => { if (!mode) return; if (e.key === 'Enter') finish(); if (e.key === 'Escape') { setTimeout(() => { window.__mapDrawing = false; }, 0); mode = null; pts = []; M.draft(''); M.svg.classList.remove('draw'); e.stopPropagation(); } };
  if ($('#dz')) $('#dz').onclick = () => start('zone');
  if ($('#dp')) $('#dp').onclick = () => start('point');
  $('#hi').onclick = async () => {
    const h = await api('territoryHistory', {});
    UI.open(`<h2>Historique des territoires</h2>${(h.list || []).length ? `<table>${h.list.map((x) => `<tr><td class="small">${dt(x.t)}</td><td>${esc(x.name)}</td><td>${esc(x.action)}</td><td class="small">${esc(x.details || '')}</td><td class="small">${esc(x.author_name)}</td></tr>`).join('')}</table>` : '<div class="empty">—</div>'}<div class="foot"><button class="btn" onclick="UI.close()">Fermer</button></div>`, true);
  };
  render();
};
