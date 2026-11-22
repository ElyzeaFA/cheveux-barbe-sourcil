/* =====================================================================
   Dossiers : liste, création, consultation, partages, journal, chronologie
   ===================================================================== */
const STATUS = { ouvert: 'Ouvert', clos: 'Clos', archive: 'Archivé' };

MODS.dossiers = async (arg) => {
  const a = arg || {};
  const canCreate = Object.entries(S.me.sections).filter(([, v]) => v >= 3).map(([k]) => k);
  main().innerHTML = `<div class="head"><h2>Dossiers</h2><span class="sp"></span>${canCreate.length ? '<button class="btn gold" id="nw">＋ Nouveau dossier</button>' : ''}</div>
    <div class="row" style="margin-bottom:10px">
      <select id="sc" style="width:auto">${opt('all', 'Tous mes accès', a.scope)}${opt('mine', 'Créés par moi', a.scope)}${opt('shared', 'Partagés avec moi', a.scope)}</select>
      <select id="se" style="width:auto">${opt('', 'Toutes les sections', a.section)}${(S.cfg.sections || []).filter((s) => (S.me.sections[s.key] || 0) >= 1).map((s) => opt(s.key, `${s.key} · ${s.label}`, a.section)).join('')}</select>
      <select id="cl" style="width:auto">${opt('', 'Toute confidentialité')}${S.cfg.classifications.map((c) => opt(c.key, c.label)).join('')}</select>
      <select id="st" style="width:auto">${opt('', 'Ouverts et clos')}${opt('ouvert', 'Ouverts')}${opt('clos', 'Clos')}${opt('archive', 'Archivés')}${opt('all', 'Tous')}</select>
      <input id="q" placeholder="Titre, référence, catégorie" style="width:240px"><button class="btn" id="go">Filtrer</button></div><div id="lst"></div>`;
  const load = async () => {
    const r = await api('dossiers', { scope: $('#sc').value, section: $('#se').value, classification: $('#cl').value, status: $('#st').value, q: $('#q').value });
    if (!ok(r)) return;
    $('#lst').innerHTML = r.list.length ? `<table><tr><th>Référence</th><th>Titre</th><th>Section</th><th>Catégorie</th><th>Niveau</th><th>Statut</th><th>Créé par</th><th>Mis à jour</th></tr>
      ${r.list.map((d) => `<tr class="click" data-d="${d.id}"><td class="mono small">${esc(d.ref)}</td><td>${d.sensitive ? '🔒 ' : ''}${esc(d.title)}${d.shared ? ' <span class="tag mute">partagé</span>' : ''}</td>
        <td><i class="dot" style="display:inline-block;width:8px;height:8px;border-radius:50%;background:${esc(secColor(d.section))}"></i> ${esc(d.section)}</td><td>${esc(d.category || '')}</td>
        <td>${clsTag(d.classification)}</td><td>${esc(STATUS[d.status] || d.status)}</td><td class="small">${esc(d.creatorName)}</td><td class="small">${dt(d.u)}</td></tr>`).join('')}</table>`
      : '<div class="empty">Aucun dossier accessible avec ces filtres.</div>';
    $$('[data-d]').forEach((el) => (el.onclick = () => OS.go('dossier', Number(el.dataset.d))));
  };
  ['sc', 'se', 'cl', 'st'].forEach((id) => ($('#' + id).onchange = load));
  $('#go').onclick = load; $('#q').onkeydown = (e) => { if (e.key === 'Enter') load(); };
  if ($('#nw')) $('#nw').onclick = () => newDossier(canCreate, a.section);
  load();
};

async function newDossier(sections, preset, orgId) {
  const ts = S.me.caps.ts_create || S.me.caps.global;
  const first = preset && sections.includes(preset) ? preset : sections[0];
  const d = UI.open(`<h2>Nouveau dossier</h2><div class="form">
    <div class="grid g2"><div class="field"><label>Section</label><select id="ns">${sections.map((s) => opt(s, `${s} · ${secName(s)}`, first)).join('')}</select></div>
    <div class="field"><label>Catégorie</label><select id="nc"></select></div></div>
    <div class="field"><label>Niveau de confidentialité</label><select id="nl">${S.cfg.classifications.filter((c) => c.key !== 'top_secret' || ts).map((c) => opt(c.key, c.label)).join('')}</select>
      ${ts ? '' : '<span class="muted small">Top Secret : à partir du grade de Lieutenant.</span>'}</div>
    <div class="field"><label>Titre *</label><input id="nt" maxlength="140"></div>
    <div class="field"><label>Résumé</label><textarea id="nr"></textarea></div>
    <label class="check hidden" id="nsw"><input type="checkbox" id="nse"> Dossier interne sensible (habilitation IAD spécifique)</label></div>
    <div class="foot"><button class="btn ghost" id="x">Annuler</button><button class="btn gold" id="y">Créer</button></div>`);
  const cats = () => { const s = $('#ns').value; $('#nc').innerHTML = (S.cfg.categories[s] || ['Général']).map((c) => opt(c, c)).join(''); $('#nsw').classList.toggle('hidden', s !== 'IAD'); };
  $('#ns').onchange = cats; cats();
  $('#x', d).onclick = () => UI.close();
  $('#y', d).onclick = async () => {
    const r = await api('dossierCreate', { section: $('#ns').value, category: $('#nc').value, classification: $('#nl').value, title: $('#nt').value, summary: $('#nr').value, sensitive: $('#nse').checked, orgId });
    if (ok(r)) { UI.close(); OS.go('dossier', r.id); }
  };
}

MODS.dossier = async (id, tab) => {
  const r = await api('dossier', { id });
  if (!ok(r)) { if (!r.dossier) OS.go('dossiers'); return; }
  const d = r.dossier;
  const L = d.level;
  const T = tab || S.dtab || 'resume';
  S.dtab = T;
  const ban = d.classification === 'top_secret' ? '<div class="banner ts">⛔ Top Secret · accès strictement individuel · consultation journalisée</div>'
    : d.classification === 'secret' ? '<div class="banner secret">Secret · accès restreint · consultation journalisée</div>' : '';
  const tabs = [['resume', 'Résumé'], ['people', `Personnes (${d.people.length})`], ['vehicles', `Véhicules (${d.vehicles.length})`], ['journal', `Journal (${d.entries.length})`],
    ['chrono', 'Chronologie'], ['evidence', `Preuves (${d.evidence.length})`], ['reports', `Rapports (${d.reports.length})`]];
  if (L >= 4) tabs.push(['access', 'Accès et partages']);
  if (d.history) tabs.push(['history', 'Historique']);
  main().innerHTML = `<div class="head"><button class="btn ghost" id="bk">← Dossiers</button><div><h2>${d.sensitive ? '🔒 ' : ''}${esc(d.title)}</h2>
      <div class="muted small"><span class="mono">${esc(d.ref)}</span> · ${esc(d.section)} · ${esc(d.category || '')} · créé par ${esc(d.creatorName)} le ${dt(d.t)} · ${esc(STATUS[d.status])}</div></div>
      <span class="sp"></span>${clsTag(d.classification)}<span class="tag mute">Mon accès : ${esc(DLEVELS[L])}</span></div>
    <div class="secbar" style="background:${esc(secColor(d.section))}"></div>${ban}
    <div class="tabs">${tabs.map(([k, l]) => `<button data-t="${k}" class="${k === T ? 'on' : ''}">${esc(l)}</button>`).join('')}</div><div id="tb"></div>`;
  $('#bk').onclick = () => { S.dtab = null; OS.go('dossiers'); };
  $$('.tabs [data-t]').forEach((b) => (b.onclick = () => MODS.dossier(id, b.dataset.t)));
  const reload = () => MODS.dossier(id, T);
  const tb = $('#tb');
  const archived = d.status === 'archive';

  if (T === 'resume') {
    tb.innerHTML = `<div class="panel"><div class="pre">${esc(d.summary || 'Aucun résumé.')}</div>
      ${L >= 3 && !archived ? '<div class="row" style="margin-top:10px"><button class="btn" id="ed">Modifier</button></div>' : ''}</div>`;
    if ($('#ed')) $('#ed').onclick = async () => {
      const v = await UI.form('Modifier le dossier', [{ key: 'title', label: 'Titre', value: d.title, required: true },
        { key: 'category', label: 'Catégorie', type: 'select', options: S.cfg.categories[d.section] || [], value: d.category }, { key: 'summary', label: 'Résumé', type: 'textarea', value: d.summary, rows: 8 }]);
      if (v && ok(await api('dossierUpdate', { id, ...v }))) reload();
    };
  }

  if (T === 'people') {
    tb.innerHTML = `${L >= 2 && !archived ? '<div class="row" style="margin-bottom:8px"><button class="btn gold" id="ad">＋ Associer une personne</button></div>' : ''}
      ${d.people.length ? `<table><tr><th>Nom</th><th>Rôle</th><th>Notes</th><th></th></tr>${d.people.map((p) => `<tr><td>${p.citizenid ? `<a data-c="${esc(p.citizenid)}" style="cursor:pointer;color:var(--gold-hi)">${esc(p.name)}</a>` : esc(p.name)}</td>
        <td>${esc(S.cfg.roles[p.role] || p.role)}</td><td class="small">${esc(p.notes || '')}</td><td>${L >= 3 && !archived ? `<button class="btn sm danger" data-x="${p.id}">Retirer</button>` : ''}</td></tr>`).join('')}</table>` : '<div class="empty">Aucune personne associée.</div>'}`;
    $$('[data-c]', tb).forEach((el) => (el.onclick = () => OS.go('citizen', el.dataset.c)));
    $$('[data-x]', tb).forEach((el) => (el.onclick = async () => { if (await UI.confirm('Retirer', 'Retirer cette personne du dossier ?')) { if (ok(await api('personRemove', { id, pid: Number(el.dataset.x) }))) reload(); } }));
    if ($('#ad')) $('#ad').onclick = () => addPerson(id, reload);
  }

  if (T === 'vehicles') {
    tb.innerHTML = `${L >= 2 && !archived ? '<div class="row" style="margin-bottom:8px"><button class="btn gold" id="ad">＋ Associer un véhicule</button></div>' : ''}
      ${d.vehicles.length ? `<table>${d.vehicles.map((v) => `<tr><td class="mono"><a data-p="${esc(v.plate)}" style="cursor:pointer;color:var(--gold-hi)">${esc(v.plate)}</a></td><td>${esc(v.notes || '')}</td><td>${L >= 3 && !archived ? `<button class="btn sm danger" data-x="${v.id}">Retirer</button>` : ''}</td></tr>`).join('')}</table>` : '<div class="empty">Aucun véhicule associé.</div>'}`;
    $$('[data-p]', tb).forEach((el) => (el.onclick = () => OS.go('vehicle', el.dataset.p)));
    $$('[data-x]', tb).forEach((el) => (el.onclick = async () => { if (ok(await api('vehicleRemove', { id, vid: Number(el.dataset.x) }))) reload(); }));
    if ($('#ad')) $('#ad').onclick = async () => {
      const v = await UI.form('Associer un véhicule', [{ key: 'plate', label: 'Plaque', required: true }, { key: 'notes', label: 'Notes' }]);
      if (v && ok(await api('vehicleAdd', { id, ...v }))) reload();
    };
  }

  if (T === 'journal') {
    const kinds = S.cfg.entryKinds || {};
    tb.innerHTML = `${L >= 2 && !archived ? '<div class="row" style="margin-bottom:8px"><button class="btn gold" id="ad">＋ Ajouter une entrée</button></div>' : ''}
      ${d.entries.length ? d.entries.map((e) => `<div class="entry ${esc(e.kind)}"><div class="m"><span class="tag mute">${esc(kinds[e.kind] || e.kind)}</span><span>${esc(e.author_name)}</span><span>${dt(e.t)}</span>
        ${e.event_at ? `<span>📅 ${esc(e.event_at)}</span>` : ''}${e.e ? `<span>corrigée le ${dt(e.e)}</span>` : ''}${(e.mine || L >= 4) && !archived ? `<a data-ed="${e.id}" style="cursor:pointer;color:var(--gold-hi)">corriger</a>` : ''}</div>
        ${e.title ? `<b>${esc(e.title)}</b>` : ''}<div class="pre">${esc(e.body)}</div>
        ${e.attachments && e.attachments.length ? `<div class="thumbs">${e.attachments.map((a) => (a.photo ? `<div class="thumb" data-photo="${a.photo}"></div>` : `<div class="thumb" style="background-image:url('${esc(a.url)}')" data-url="${esc(a.url)}"></div>`)).join('')}</div>` : ''}</div>`).join('')
      : '<div class="empty">Journal vide.</div>'}`;
    fillPhotos(tb, { dossier: id });
    $$('[data-url]', tb).forEach((el) => (el.onclick = () => UI.zoom(el.dataset.url)));
    $$('[data-ed]', tb).forEach((el) => (el.onclick = async () => {
      const e = d.entries.find((x) => x.id === Number(el.dataset.ed));
      const v = await UI.form('Corriger l\'entrée (l\'ancien texte reste dans l\'historique)', [{ key: 'body', label: 'Texte', type: 'textarea', value: e.body, rows: 8, required: true }]);
      if (v && ok(await api('entryEdit', { id, eid: e.id, body: v.body }))) reload();
    }));
    if ($('#ad')) $('#ad').onclick = () => addEntry(id, L, reload);
  }

  if (T === 'chrono') {
    const evs = d.entries.filter((e) => e.kind === 'evenement').sort((a, b) => String(a.event_at).localeCompare(String(b.event_at)));
    tb.innerHTML = `<div class="grid g2"><div class="panel"><h3 style="margin-top:0">Chronologie de référence</h3>
      ${evs.length ? `<div class="timeline">${evs.map((e) => `<div class="it"><div class="m">${esc(e.event_at)}</div><b>${esc(e.title || '')}</b><div class="small">${esc(e.body)}</div></div>`).join('')}</div>` : '<div class="empty">Ajoutez des entrées « Événement » datées dans le journal.</div>'}</div>
      <div class="panel gold"><h3 style="margin-top:0">Reconstitution</h3><p class="muted">Les événements sont présentés dans le désordre : remettez-les dans l'ordre chronologique. Exactitude, temps et erreurs donnent le score.</p>
        <button class="btn gold" id="cg" ${evs.length < 3 ? 'disabled' : ''}>Lancer la reconstitution</button>
        <h3>Résultats</h3>${(d.chrono || []).length ? `<table>${d.chrono.map((c) => `<tr><td>${esc(c.by)}</td><td><b>${esc(c.score)}</b>/100</td><td>${esc(c.errors)} erreur(s)</td><td>${esc(c.seconds)} s</td><td class="small">${dt(c.t)}</td></tr>`).join('')}</table>` : '<div class="empty">Aucune tentative.</div>'}</div></div>`;
    $('#cg').onclick = () => GAMES.chrono(id, reload);
  }

  if (T === 'evidence') {
    tb.innerHTML = `${L >= 2 && !archived ? '<div class="row" style="margin-bottom:8px"><button class="btn gold" id="ad">＋ Enregistrer une preuve</button></div>' : ''}
      ${d.evidence.length ? `<table><tr><th>Scellé</th><th>Type</th><th>Étape</th><th>Responsable</th></tr>${d.evidence.map((e) => `<tr class="click" data-e="${e.id}"><td class="mono">${esc(e.seal)}</td><td>${esc(e.type)}</td><td>${esc(stepLabel(e.step))}</td><td>${esc(e.custodian_name || '')}</td></tr>`).join('')}</table>` : '<div class="empty">Aucune preuve.</div>'}`;
    $$('[data-e]', tb).forEach((el) => (el.onclick = () => OS.go('evidenceOne', Number(el.dataset.e))));
    if ($('#ad')) $('#ad').onclick = () => newEvidence(id, () => MODS.dossier(id, 'evidence'));
  }

  if (T === 'reports') {
    tb.innerHTML = `${L >= 2 && (S.me.tools.reports || 0) >= 2 ? '<div class="row" style="margin-bottom:8px"><button class="btn gold" id="ad">＋ Rédiger un rapport lié</button></div>' : ''}
      ${d.reports.length ? `<table>${d.reports.map((x) => `<tr class="click" data-r="${x.id}"><td class="mono small">${esc(x.ref)}</td><td>${esc((S.cfg.reportKinds || {})[x.kind] || x.kind)}</td><td>${esc(x.title)}</td><td class="small">${esc(x.author_name)} · ${dt(x.t)}</td></tr>`).join('')}</table>` : '<div class="empty">Aucun rapport.</div>'}`;
    $$('[data-r]', tb).forEach((el) => (el.onclick = () => OS.go('report', Number(el.dataset.r))));
    if ($('#ad')) $('#ad').onclick = () => editReport(null, id);
  }

  if (T === 'access') {
    const ts = d.canClassifyTs;
    tb.innerHTML = `<div class="grid g2"><div class="panel gold"><h3 style="margin-top:0">Personnes autorisées</h3>
      <p class="muted small">Le partage est individuel, y compris entre sections. Il ne donne accès à aucun autre dossier.</p>
      ${(d.shareList || []).length ? `<table>${d.shareList.map((s) => `<tr><td>${esc(s.name)} <span class="muted small">${esc(s.matricule || '')}</span></td><td>${esc(DLEVELS[s.level])}</td><td class="small">par ${esc(s.by_name || '?')}</td>
        <td><button class="btn sm danger" data-u="${esc(s.citizenid)}">Retirer</button></td></tr>`).join('')}</table>` : '<div class="empty">Aucun partage.</div>'}
      <div class="row" style="margin-top:10px"><button class="btn gold" id="sh">＋ Partager avec un agent</button></div></div>
      <div class="panel"><h3 style="margin-top:0">Confidentialité et statut</h3>
        <div class="field"><label>Niveau de confidentialité</label><div class="row"><select id="cls" style="width:auto">${S.cfg.classifications.filter((c) => c.key !== 'top_secret' || ts || d.classification === 'top_secret').map((c) => opt(c.key, c.label, d.classification)).join('')}</select><button class="btn" id="cs">Appliquer</button></div></div>
        <div class="field" style="margin-top:10px"><label>Statut</label><div class="row">${Object.entries(STATUS).map(([k, l]) => `<button class="btn ${k === d.status ? 'gold' : ''}" data-s="${k}">${esc(l)}</button>`).join('')}</div></div></div></div>`;
    $$('[data-u]', tb).forEach((el) => (el.onclick = async () => { if (ok(await api('dossierUnshare', { id, cid: el.dataset.u }))) reload(); }));
    $('#sh').onclick = async () => {
      const list = await roster();
      const v = await UI.form('Partager le dossier', [{ key: 'cid', label: 'Agent', type: 'select', options: list.map((a) => ({ v: a.cid, l: `${a.name} · ${a.matricule || '?'} · ${a.grade}${a.section ? ` · ${a.section}` : ''}` })) },
        { key: 'level', label: 'Droits', type: 'select', options: [1, 2, 3, 4].filter((n) => n <= L).map((n) => ({ v: n, l: DLEVELS[n] })) }], 'Partager');
      if (v && ok(await api('dossierShare', { id, cid: v.cid, level: Number(v.level) }))) reload();
    };
    $('#cs').onclick = async () => { const c = $('#cls').value; if (c !== d.classification && await UI.confirm('Confidentialité', `Passer le dossier en « ${c} » ? Changement journalisé.`)) { if (ok(await api('dossierClassify', { id, classification: c }))) reload(); } };
    $$('[data-s]', tb).forEach((el) => (el.onclick = async () => { if (el.dataset.s !== d.status && await UI.confirm('Statut', `Passer le dossier en « ${STATUS[el.dataset.s]} » ?${el.dataset.s === 'archive' ? '\nUn dossier archivé est en lecture seule.' : ''}`)) { if (ok(await api('dossierStatus', { id, status: el.dataset.s }))) reload(); } }));
  }

  if (T === 'history') {
    tb.innerHTML = d.history.length ? `<table><tr><th>Date</th><th>Agent</th><th>Action</th><th>Détails</th></tr>${d.history.map((h) => `<tr><td class="small">${dt(h.t)}</td><td>${esc(h.actor_name)}</td><td>${esc(h.action)}</td><td class="small">${esc(h.details || '')}</td></tr>`).join('')}</table>` : '<div class="empty">—</div>';
  }
};

async function addPerson(id, done) {
  const d = UI.open(`<h2>Associer une personne</h2><div class="form">
    <div class="field"><label>Rechercher un citoyen (ou laisser vide pour une personne non identifiée)</label><div class="row"><input id="pq" style="flex:1"><button class="btn" id="ps">Chercher</button></div><div id="pr"></div></div>
    <div class="field"><label>Nom (personne non identifiée)</label><input id="pn"></div>
    <div class="field"><label>Rôle</label><select id="pl">${Object.entries(S.cfg.roles).map(([k, l]) => opt(k, l)).join('')}</select></div>
    <div class="field"><label>Notes</label><input id="po"></div></div>
    <div class="foot"><button class="btn ghost" id="x">Annuler</button><button class="btn gold" id="y">Associer</button></div>`);
  let cid = '';
  $('#ps').onclick = async () => {
    const r = await api('citizenSearch', { q: $('#pq').value });
    if (!ok(r)) return;
    $('#pr').innerHTML = r.list.map((c) => `<label class="check"><input type="radio" name="pc" value="${esc(c.cid)}"> ${esc(c.name)} <span class="muted small">${esc(c.birthdate || '')}</span></label>`).join('') || '<div class="muted">Aucun résultat.</div>';
    $$('[name=pc]').forEach((el) => (el.onchange = () => { cid = el.value; }));
  };
  $('#x', d).onclick = () => UI.close();
  $('#y', d).onclick = async () => { if (ok(await api('personAdd', { id, cid, name: $('#pn').value, role: $('#pl').value, notes: $('#po').value }))) { UI.close(); done(); } };
}

// Formulaire d'entrée ; init = contenu conservé quand on revient du choix des pièces jointes
async function addEntry(id, L, done, init) {
  init = init || { att: [] };
  const kinds = Object.entries(S.cfg.entryKinds || {}).filter(([k]) => k !== 'note_conf' || L >= 3);
  const now = new Date();
  const at = init.at || `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())} ${pad(now.getHours())}:${pad(now.getMinutes())}`;
  const d = UI.open(`<h2>Nouvelle entrée</h2><div class="form">
    <div class="grid g2"><div class="field"><label>Type</label><select id="ek">${kinds.map(([k, l]) => opt(k, l, init.kind)).join('')}</select></div>
    <div class="field" id="ew"><label>Date de l'événement (AAAA-MM-JJ HH:MM)</label><input id="ea" value="${esc(at)}"></div></div>
    <div class="field"><label>Titre</label><input id="et" maxlength="140" value="${esc(init.title || '')}"></div>
    <div class="field"><label>Contenu *</label><textarea id="eb" style="min-height:160px">${esc(init.body || '')}</textarea></div>
    <div class="row"><button class="btn" id="ep">📷 Joindre des photos de ma pellicule</button><button class="btn" id="eu">🔗 Joindre un lien d'image</button><span class="muted small" id="ec"></span></div></div>
    <div class="foot"><button class="btn ghost" id="x">Annuler</button><button class="btn gold" id="y">Ajouter</button></div>`, true);
  const sync = () => { $('#ew').style.visibility = $('#ek').value === 'evenement' ? 'visible' : 'hidden'; $('#ec').textContent = init.att.length ? `${init.att.length} pièce(s) jointe(s)` : ''; };
  $('#ek').onchange = sync; sync();
  const keep = () => ({ kind: $('#ek').value, title: $('#et').value, body: $('#eb').value, at: $('#ea').value, att: init.att });
  $('#ep').onclick = async () => { const k = keep(); const ids = await pickPhotos(true); if (ids) k.att = k.att.concat(ids.map((p) => ({ photo: p }))); addEntry(id, L, done, k); };
  $('#eu').onclick = async () => { const k = keep(); const v = await UI.form('Lien d\'image', [{ key: 'url', label: 'Adresse https://…', required: true }]); if (v) k.att = k.att.concat([{ url: v.url }]); addEntry(id, L, done, k); };
  $('#x', d).onclick = () => UI.close();
  $('#y', d).onclick = async () => {
    const r = await api('entryAdd', { id, kind: $('#ek').value, title: $('#et').value, body: $('#eb').value, eventAt: $('#ek').value === 'evenement' ? $('#ea').value : '', attachments: init.att });
    if (ok(r)) { UI.close(); done(); }
  };
}
