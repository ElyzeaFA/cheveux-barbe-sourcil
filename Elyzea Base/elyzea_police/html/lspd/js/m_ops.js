/* =====================================================================
   Dispatch, pages de section, registres, opérations, formations
   ===================================================================== */
MODS.dispatch = async () => {
  const r = await api('dispatch');
  if (!ok(r)) return;
  const canAssign = r.level >= 2;
  const ago = (t) => { const m = Math.max(0, Math.round((Date.now() / 1000 - t) / 60)); return m < 1 ? 'à l\'instant' : `il y a ${m} min`; };
  main().innerHTML = `<div class="head"><h2>Dispatch</h2><span class="sp"></span><button class="btn" id="rf">↻ Actualiser</button></div>
    <div class="grid g2"><div class="panel gold"><h3 style="margin-top:0">Appels et alertes</h3>
      ${r.general.length ? r.general.map((a) => `<div class="entry"><div class="m"><span class="tag warn">${esc(a.label)}</span><span>${esc(a.street || '')}</span><span>${ago(a.t)}</span>${a.count > 1 ? `<span>×${a.count}</span>` : ''}</div>
        <b>${esc(a.title || '')}</b><div class="small">${esc(a.description || '')}</div><div class="muted small">Pris par : ${a.takers.length ? a.takers.map(esc).join(', ') : 'personne'}</div>
        ${canAssign ? `<button class="btn sm" data-as="${esc(a.id)}" data-t="${esc(a.title || a.label)}" data-x="${a.x}" data-y="${a.y}">Attribuer</button>` : ''}</div>`).join('') : '<div class="empty">Aucune alerte générale.</div>'}
      <h3>Alertes agents</h3>${r.agent.length ? r.agent.map((a) => `<div class="entry"><div class="m"><span class="tag ${a.level === 'high' ? 'bad' : 'warn'}">${esc(a.level)}</span><span>${esc(a.author)} ${esc(a.matricule || '')}</span><span>${esc(a.street || '')}</span><span>${ago(a.t)}</span></div>
        ${canAssign ? `<button class="btn sm" data-as="agent-${esc(a.id)}" data-t="Renfort : ${esc(a.author)}" data-x="${a.x}" data-y="${a.y}">Envoyer un renfort</button>` : ''}</div>`).join('') : '<div class="empty">Aucune alerte agent.</div>'}</div>
      <div class="panel"><h3 style="margin-top:0">Unités en service (${r.units.length})</h3>${r.units.length ? `<table><tr><th>Agent</th><th>Grade</th><th>Statut</th><th></th></tr>${r.units.map((u) => `<tr><td>${esc(u.name)} <span class="muted small">${esc(u.matricule || '')}</span></td><td>${esc(u.grade || '')}</td><td>${esc(u.status || '')}</td>
        <td>${canAssign ? `<button class="btn sm" data-u="${esc(u.matricule || '')}">Affecter</button>` : ''}</td></tr>`).join('')}</table>` : '<div class="empty">Aucune unité en service.</div>'}
        <h3>Dernières attributions</h3>${r.assigned.length ? `<table>${r.assigned.map((a) => `<tr><td class="small">${dt(a.t)}</td><td>${esc(a.title)}</td><td>${esc(a.agent_name)}</td><td class="small">par ${esc(a.by_name)}</td></tr>`).join('')}</table>` : '<div class="empty">—</div>'}</div></div>`;
  $('#rf').onclick = () => MODS.dispatch();
  const assign = async (alert, title, x, y, preMat) => {
    const list = await roster(true);
    const v = await UI.form('Attribuer une intervention', [{ key: 'title', label: 'Intervention', value: title, required: true },
      { key: 'cid', label: 'Agent', type: 'select', value: preMat ? (list.find((a) => a.matricule === preMat) || {}).cid : '', options: list.filter((a) => a.online).map((a) => ({ v: a.cid, l: `${a.name} · ${a.matricule || '?'} · ${a.grade}` })) },
      { key: 'notes', label: 'Consignes' }], 'Attribuer');
    if (v && ok(await api('dispatchAssign', { ...v, alert, x, y }))) MODS.dispatch();
  };
  $$('[data-as]').forEach((b) => (b.onclick = () => assign(b.dataset.as, b.dataset.t, Number(b.dataset.x), Number(b.dataset.y))));
  $$('[data-u]').forEach((b) => (b.onclick = () => assign('', '', null, null, b.dataset.u)));
};

MODS.section = async (key) => {
  const [r, sg] = await Promise.all([api('section', { key }), api('secGrades', { section: key })]);
  if (!ok(r)) return;
  const grades = (sg && sg.grades) || [];
  const canAssign = !!(sg && sg.canAssign);
  const myRank = (sg && sg.myRank) || 0;
  const mineSg = (S.me.secGrades || {})[key];
  const s = r.section;
  const lv = r.level;
  const tools = [];
  const t = (id, icon, label) => tools.push(`<button class="btn" data-go="${id}">${icon} ${esc(label)}</button>`);
  t('dossiers', '🗂️', `Dossiers ${key} (${r.counts.open} ouverts)`);
  if (key === 'GMU') { t('orgs', '🕸️', 'Organisations criminelles'); t('gmap', '🗺️', 'Carte des territoires'); }
  if (key === 'FSU' || key === 'NU') t('analyses', '🔬', 'Laboratoire');
  if (key === 'FSU') t('evidence', '🧷', 'Base des preuves');
  if (key === 'SWAT') t('tactical', '🎯', 'Exercice tactique');
  if (key === 'IAD') t('agents', '👮', 'Profils des agents');
  for (const g of r.registries) tools.push(`<button class="btn" data-reg="${esc(g.key)}">📋 ${esc(g.label)}</button>`);
  t('operations', '📌', 'Opérations');
  main().innerHTML = `<div class="head"><div><h2>${esc(s.icon || '')} ${esc(s.key)} · ${esc(s.label)}</h2><div class="muted">${esc(s.description || '')}</div></div><span class="sp"></span>
    <span class="tag mute">Mon accès : ${esc(LEVELS[lv])}${mineSg ? ` · ${esc(mineSg.name)}` : ''}${r.head ? ' · responsable' : ''}</span></div><div class="secbar" style="background:${esc(s.color)}"></div>
    <div class="row" style="margin-bottom:14px">${tools.join('')}</div>
    <div class="panel"><div class="row" style="align-items:center"><h3 style="margin:0">Membres (${r.members.length})</h3><span class="sp"></span>
      ${canAssign ? '<button class="btn sm gold" id="sgAdd">＋ Attribuer un grade de section</button>' : ''}</div>
      <div class="sg-ladder">${grades.map((g) => `<span class="sg-step ${g.head ? 'head' : ''}">${esc(g.name)}<small>${esc(LEVELS[g.access] || '')}${g.head ? ' · responsable' : ''}</small></span>`).join('<i>›</i>')}</div>
      ${r.members.length ? `<table><tr><th>Agent</th><th>Grade de police</th><th>Grade de section</th><th>Fonction</th><th></th></tr>${r.members.map((m) => `<tr class="click" data-a="${esc(m.cid)}">
      <td>${m.online ? '🟢' : '⚫'} ${esc(m.name)} <span class="muted small">${esc(m.matricule || '')}</span></td><td>${esc(m.grade)}</td>
      <td>${m.secGrade ? `<span class="tag ${m.head ? 'ok' : 'mute'}">${esc(m.secGrade)}</span>` : '<span class="muted small">affectation principale</span>'}</td>
      <td>${m.role !== 'membre' ? `<span class="tag ${m.role === 'responsable' ? 'ok' : 'warn'}">${esc(m.role)}</span> ` : ''}${esc(m.func || '')}</td>
      <td>${canAssign && m.cid !== S.me.cid && (m.secRank || 0) < myRank ? `<button class="btn sm" data-sg="${esc(m.cid)}">Grade</button>` : ''}</td></tr>`).join('')}</table>` : '<div class="empty">Aucun membre : attribuez un grade de section à un agent.</div>'}</div>`;
  $$('[data-go]').forEach((b) => (b.onclick = () => {
    const g = b.dataset.go;
    if (g === 'dossiers') return OS.go('dossiers', { section: key });
    if (g === 'operations') return OS.go('operations', key);
    if (g === 'tactical') return GAMES.tactical();
    if (g === 'agents') return OS.go('agents', 'all');
    OS.go(g);
  }));
  $$('[data-reg]').forEach((b) => (b.onclick = () => OS.go('registry', b.dataset.reg)));
  $$('[data-a]').forEach((el) => (el.onclick = (e) => { if (e.target.closest('[data-sg]')) return; OS.go('agent', el.dataset.a); }));
  // Grades de section : le responsable attribue des grades inférieurs au sien (la direction : tous)
  const assignable = grades.filter((g) => g.rank < myRank);
  const setGrade = async (cid, name, curId) => {
    const v = await UI.form(`Grade de section ${key}${name ? ` : ${name}` : ''}`, [
      ...(cid ? [] : [{ key: 'cid', label: 'Agent', type: 'select', options: (await roster(true)).map((a) => ({ v: a.cid, l: `${a.name} · ${a.matricule || '?'} · ${a.grade}` })) }]),
      { key: 'gradeId', label: 'Grade de section', type: 'select', value: curId || '', options: [{ v: '', l: '— Retirer de la section —' }].concat(assignable.map((g) => ({ v: g.id, l: `${g.name}${g.head ? ' (responsable)' : ''} · ${LEVELS[g.access]}` }))) }],
    'Enregistrer');
    if (!v) return;
    if (ok(await api('secAssign', { cid: cid || v.cid, section: key, gradeId: v.gradeId ? Number(v.gradeId) : null }))) MODS.section(key);
  };
  const add = $('#sgAdd'); if (add) add.onclick = () => setGrade(null, null, null);
  $$('[data-sg]').forEach((b) => (b.onclick = () => { const m = r.members.find((x) => x.cid === b.dataset.sg); setGrade(m.cid, m.name, m.secGradeId); }));
};

// ---------- Registres (formulaires modifiables par l'administration) ----------
MODS.registry = async (key, archived) => {
  const r = await api('registry', { key, archived: !!archived });
  if (!ok(r)) return;
  const g = r.registry;
  const fields = g.fields || [];
  main().innerHTML = `<div class="head"><button class="btn ghost" id="bk">← ${esc(g.section)}</button><h2>${esc(g.label)}</h2><span class="sp"></span>
    <button class="btn ghost" id="ar">${archived ? 'Entrées actives' : 'Archives'}</button>${r.level >= 3 && !archived ? '<button class="btn gold" id="nw">＋ Ajouter</button>' : ''}</div>
    ${r.list.length ? `<table><tr>${fields.slice(0, 5).map((f) => `<th>${esc(f.label)}</th>`).join('')}<th>Auteur</th><th>Mis à jour</th><th></th></tr>${r.list.map((x) => `<tr class="click" data-i="${x.id}">
      ${fields.slice(0, 5).map((f) => `<td>${esc(x.data[f.key] ?? '')}</td>`).join('')}<td class="small">${esc(x.author_name)}</td><td class="small">${dt(x.u)}</td>
      <td>${r.level >= 3 ? `<button class="btn sm ghost" data-x="${x.id}">${archived ? 'Restaurer' : 'Archiver'}</button>` : ''}</td></tr>`).join('')}</table>` : '<div class="empty">Registre vide.</div>'}`;
  $('#bk').onclick = () => OS.go('section', g.section);
  $('#ar').onclick = () => MODS.registry(key, !archived);
  const edit = async (x) => {
    const v = await UI.form(x ? 'Modifier l\'entrée' : 'Nouvelle entrée', fields.map((f) => ({ key: f.key, label: f.label, type: f.type === 'date' ? 'date' : f.type, options: f.options, required: f.required, value: x ? x.data[f.key] : '' }))
      .concat([{ key: '__dossier', label: 'Dossier lié (n° interne)', type: 'number', value: x ? x.dossier_id : '' }]), 'Enregistrer', true);
    if (!v) return;
    const dossier = Number(v.__dossier) || null; delete v.__dossier;
    if (r.level < 2) return toast('Lecture seule.', 'err');
    if (ok(await api('registrySave', { key, id: x && x.id, data: v, dossier }))) MODS.registry(key, archived);
  };
  $$('[data-i]').forEach((el) => (el.onclick = (e) => { if (e.target.dataset.x) return; edit(r.list.find((x) => x.id === Number(el.dataset.i))); }));
  $$('[data-x]').forEach((b) => (b.onclick = async () => { if (ok(await api('registryArchive', { key, id: Number(b.dataset.x), restore: !!archived }))) MODS.registry(key, archived); }));
  if ($('#nw')) $('#nw').onclick = () => edit(null);
};

// ---------- Opérations ----------
const OSTATUS = { planifiee: 'Planifiée', en_cours: 'En cours', terminee: 'Terminée', annulee: 'Annulée' };
MODS.operations = async (sec) => {
  const r = await api('operations', { section: sec || '' });
  if (!ok(r)) return;
  const can = sec ? (S.me.sections[sec] || 0) >= 3 : false;
  main().innerHTML = `<div class="head">${sec ? `<button class="btn ghost" id="bk">← ${esc(sec)}</button>` : ''}<h2>Opérations${sec ? ` · ${esc(sec)}` : ''}</h2><span class="sp"></span>${can ? '<button class="btn gold" id="nw">＋ Planifier une opération</button>' : ''}</div>
    ${r.list.length ? `<table><tr><th>Opération</th><th>Type</th><th>Section</th><th>Prévue</th><th>Équipe</th><th>Statut</th></tr>${r.list.map((o) => `<tr class="click" data-o="${o.id}"><td>${esc(o.title)}</td><td>${esc(o.kind)}</td><td>${esc(o.section)}</td>
      <td class="small">${esc(o.planned || '')}</td><td>${o.team}</td><td><span class="tag ${o.status === 'terminee' ? 'ok' : o.status === 'annulee' ? 'mute' : 'warn'}">${esc(OSTATUS[o.status] || o.status)}</span></td></tr>`).join('')}</table>` : '<div class="empty">Aucune opération.</div>'}`;
  if ($('#bk')) $('#bk').onclick = () => OS.go('section', sec);
  $$('[data-o]').forEach((el) => (el.onclick = () => OS.go('operation', Number(el.dataset.o))));
  if ($('#nw')) $('#nw').onclick = () => editOperation({ section: sec, team: [], equipment: [] });
};

MODS.operation = async (id) => {
  const r = await api('operation', { id });
  if (!ok(r)) return;
  const o = r.operation;
  main().innerHTML = `<div class="head"><button class="btn ghost" id="bk">← Opérations</button><div><h2>${esc(o.title)}</h2><div class="muted small">${esc(o.kind)} · ${esc(o.section)} · planifiée par ${esc(o.author_name)} · prévue ${esc(o.planned_at || '—')}</div></div>
    <span class="sp"></span><span class="tag warn">${esc(OSTATUS[o.status])}</span>${o.level >= 2 ? '<button class="btn gold" id="ed">Modifier</button>' : ''}</div>
    <div class="grid g2"><div class="panel gold"><h3 style="margin-top:0">Briefing</h3><div class="pre">${esc(o.briefing || '—')}</div><h3>Débriefing</h3><div class="pre">${esc(o.debriefing || '—')}</div></div>
      <div class="panel"><h3 style="margin-top:0">Équipe (${o.team.length})</h3>${o.team.length ? `<table>${o.team.map((m) => `<tr><td>${esc(m.name)}</td><td class="muted small">${esc(m.matricule || '')}</td><td>${esc(m.role || '')}</td></tr>`).join('')}</table>` : '<div class="empty">—</div>'}
        <h3>Matériel</h3>${o.equipment.length ? `<ul>${o.equipment.map((x) => `<li>${esc(x)}</li>`).join('')}</ul>` : '<div class="empty">—</div>'}
        ${o.dossier_id ? `<button class="btn" id="dd">Dossier lié #${esc(o.dossier_id)}</button>` : ''}</div></div>`;
  $('#bk').onclick = () => OS.go('operations', o.section);
  if ($('#dd')) $('#dd').onclick = () => OS.go('dossier', o.dossier_id);
  if ($('#ed')) $('#ed').onclick = () => editOperation(o);
};

async function editOperation(o) {
  const list = await roster();
  const inTeam = {};
  (o.team || []).forEach((m) => { inTeam[m.cid] = m.role || ''; });
  const d = UI.open(`<h2>${o.id ? 'Modifier l\'opération' : 'Planifier une opération'}</h2><div class="form">
    <div class="grid g2"><div class="field"><label>Titre *</label><input id="ot" value="${esc(o.title || '')}"></div>
    <div class="field"><label>Type</label><select id="opk">${(S.cfg.operationKinds || []).map((k) => opt(k, k, o.kind)).join('')}</select></div></div>
    <div class="grid g2"><div class="field"><label>Date / heure prévue</label><input id="op" value="${esc(o.planned_at || '')}" placeholder="AAAA-MM-JJ HH:MM"></div>
    <div class="field"><label>Statut</label><select id="ost">${Object.entries(OSTATUS).map(([k, l]) => opt(k, l, o.status || 'planifiee')).join('')}</select></div></div>
    <div class="field"><label>Briefing</label><textarea id="ob" style="min-height:120px">${esc(o.briefing || '')}</textarea></div>
    <div class="field"><label>Équipe (cocher, rôle facultatif)</label><div style="max-height:180px;overflow:auto;border:1px solid var(--line);border-radius:6px;padding:6px">
      ${list.map((a) => `<div class="row"><label class="check" style="flex:1"><input type="checkbox" data-tm="${esc(a.cid)}" ${inTeam[a.cid] !== undefined ? 'checked' : ''}> ${esc(a.name)} <span class="muted small">${esc(a.matricule || '')} · ${esc(a.grade)} ${esc(a.section || '')}</span></label>
        <input data-tr="${esc(a.cid)}" value="${esc(inTeam[a.cid] || '')}" placeholder="Rôle" style="width:140px"></div>`).join('')}</div></div>
    <div class="field"><label>Matériel (une ligne par élément)</label><textarea id="oe">${esc((o.equipment || []).join('\n'))}</textarea></div>
    <div class="field"><label>Débriefing</label><textarea id="od">${esc(o.debriefing || '')}</textarea></div>
    <div class="field"><label>Dossier lié (n° interne)</label><input id="oo" type="number" value="${esc(o.dossier_id || '')}"></div></div>
    <div class="foot"><button class="btn ghost" id="x">Annuler</button><button class="btn gold" id="y">Enregistrer</button></div>`, true);
  $('#x', d).onclick = () => UI.close();
  $('#y', d).onclick = async () => {
    const team = $$('[data-tm]', d).filter((c) => c.checked).map((c) => ({ cid: c.dataset.tm, role: $(`[data-tr="${CSS.escape(c.dataset.tm)}"]`, d).value }));
    const r = await api('operationSave', { id: o.id, section: o.section, title: $('#ot').value, kind: $("#opk").value, planned: $('#op').value, status: $("#ost").value, briefing: $('#ob').value,
      team, equipment: $('#oe').value.split('\n').map((x) => x.trim()).filter(Boolean), debriefing: $('#od').value, dossier: Number($('#oo').value) || null });
    if (ok(r)) { UI.close(); OS.go('operation', r.id); }
  };
}

// ---------- Formations ----------
MODS.trainings = async () => {
  const r = await api('myTrainings');
  if (!ok(r)) return;
  const st = { valide: ['ok', 'Valide'], expiree: ['bad', 'Expirée'], a_faire: ['warn', 'À faire'] };
  main().innerHTML = `<div class="head"><h2>Mes formations et certifications</h2></div>
    <div class="panel gold"><table><tr><th>Formation</th><th>Obligatoire</th><th>État</th><th>Validité</th></tr>${r.status.map((s) => `<tr><td>${esc(s.label)}</td><td>${s.mandatory ? 'Oui' : '—'}</td>
      <td><span class="tag ${st[s.state][0]}">${st[s.state][1]}</span></td><td class="small">${s.expires ? `jusqu'au ${dt(s.expires, false)}` : (s.state === 'valide' ? 'Permanente' : '—')}</td></tr>`).join('')}</table></div>
    <h3>Historique</h3>${r.list.length ? `<table><tr><th>Date</th><th>Formation</th><th>Résultat</th><th>Score</th><th>Formateur</th></tr>${r.list.map((x) => `<tr><td class="small">${dt(x.t)}</td><td>${esc(x.training)}</td><td>${esc(x.result)}</td><td>${esc(x.score ?? '')}</td><td class="small">${esc(x.instructor)}</td></tr>`).join('')}</table>` : '<div class="empty">Aucune formation enregistrée.</div>'}`;
};
