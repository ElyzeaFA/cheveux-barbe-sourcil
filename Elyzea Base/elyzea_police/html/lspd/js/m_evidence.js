/* =====================================================================
   Preuves (chaîne de conservation), analyses scientifiques, rapports
   ===================================================================== */
const stepLabel = (k) => (S.cfg.evidenceSteps || []).find((s) => s.key === k)?.label || k;

MODS.evidence = async () => {
  main().innerHTML = `<div class="head"><h2>Preuves et scellés</h2><span class="sp"></span>
    ${(S.me.sections.FSU || 0) >= 1 || (S.me.sections.NU || 0) >= 1 ? '<button class="btn" id="an">🔬 Laboratoire</button>' : ''}
    ${(S.me.tools.evidence || 0) >= 2 ? '<button class="btn gold" id="nw">＋ Enregistrer une preuve</button>' : ''}</div>
    <div class="row" style="margin-bottom:10px"><select id="st" style="width:auto">${opt('', 'Toutes les étapes')}${S.cfg.evidenceSteps.map((s) => opt(s.key, s.label)).join('')}</select>
      <input id="q" placeholder="Scellé, type, description" style="width:260px"><button class="btn" id="go">Filtrer</button></div><div id="lst"></div>`;
  const load = async () => {
    const r = await api('evidenceList', { step: $('#st').value, q: $('#q').value });
    if (!ok(r)) return;
    $('#lst').innerHTML = r.list.length ? `<table><tr><th>Scellé</th><th>Type</th><th>Description</th><th>Étape</th><th>Responsable</th><th>Dossier</th><th>Date</th></tr>${r.list.map((e) => `<tr class="click" data-e="${e.id}">
      <td class="mono">${esc(e.seal)}</td><td>${esc(e.type)}</td><td class="small">${esc((e.description || '').slice(0, 80))}</td><td>${esc(stepLabel(e.step))}</td><td class="small">${esc(e.custodian || '')}</td>
      <td class="small">${e.dossier ? '#' + esc(e.dossier) : '—'}</td><td class="small">${dt(e.t)}</td></tr>`).join('')}</table>` : '<div class="empty">Aucune preuve.</div>';
    $$('[data-e]').forEach((el) => (el.onclick = () => OS.go('evidenceOne', Number(el.dataset.e))));
  };
  $('#st').onchange = load; $('#go').onclick = load;
  if ($('#nw')) $('#nw').onclick = () => newEvidence(null, load);
  if ($('#an')) $('#an').onclick = () => OS.go('analyses');
  load();
};

async function newEvidence(dossier, done) {
  let photo = null;
  const st = await post('street');
  const d = UI.open(`<h2>Enregistrer une preuve</h2><div class="form">
    <div class="grid g2"><div class="field"><label>Type</label><select id="vt">${(S.cfg.evidenceTypes || []).map((t) => opt(t, t)).join('')}</select></div>
    <div class="field"><label>Lieu de découverte</label><input id="vp" value="${esc(st && st.street || '')}"></div></div>
    <div class="field"><label>Description</label><textarea id="vd"></textarea></div>
    <div class="grid g2"><div class="field"><label>Dossier lié (n° interne)</label><input id="vo" type="number" value="${esc(dossier || '')}"></div>
    <div class="field"><label>Nature présumée (stupéfiant)</label><select id="vs">${opt('', '—')}${(S.cfg.substances || []).map((s) => opt(s.key, s.label)).join('')}</select></div></div>
    <div class="row"><button class="btn" id="vph">📷 Photo de ma pellicule</button><input id="vu" placeholder="ou lien https d'une photo" style="flex:1"><span class="muted small" id="vpc"></span></div></div>
    <div class="foot"><button class="btn ghost" id="x">Annuler</button><button class="btn gold" id="y">Enregistrer</button></div>`);
  const vals = () => ({ type: $('#vt').value, place: $('#vp').value, description: $('#vd').value, dossier: Number($('#vo').value) || null, substance: $('#vs').value, photoUrl: $('#vu').value });
  $('#vph').onclick = async () => {
    const keep = vals();
    photo = await pickPhotos(false);
    await newEvidence(keep.dossier, done);
    $('#vt').value = keep.type; $('#vp').value = keep.place; $('#vd').value = keep.description; $('#vs').value = keep.substance; $('#vu').value = keep.photoUrl;
    $('#vpc').textContent = photo ? `photo n°${photo}` : '';
    const y = $('#y'); const b = y.cloneNode(true); y.replaceWith(b);
    b.onclick = async () => { const r = await api('evidenceCreate', { ...vals(), photo }); if (ok(r)) { UI.close(); done && done(); } };
  };
  $('#x', d).onclick = () => UI.close();
  $('#y', d).onclick = async () => { const r = await api('evidenceCreate', { ...vals(), photo }); if (ok(r)) { UI.close(); done && done(); } };
}

MODS.evidenceOne = async (id) => {
  const r = await api('evidence', { id });
  if (!ok(r)) return;
  const e = r.evidence;
  const steps = S.cfg.evidenceSteps;
  const curIdx = steps.findIndex((s) => s.key === e.step);
  const canAct = e.level >= 2 && e.step !== 'archive';
  main().innerHTML = `<div class="head"><button class="btn ghost" id="bk">← Preuves</button><div><h2 class="mono">${esc(e.seal)}</h2><div class="muted small">${esc(e.type)} · enregistrée par ${esc(e.createdBy)} le ${dt(e.t)}</div></div>
    <span class="sp"></span>${e.dossier ? `<button class="btn" id="dd">Dossier lié</button>` : ''}</div>
    <div class="steps">${steps.filter((s) => s.key !== 'consultation').map((s, i) => `<span class="${s.key === e.step ? 'cur' : (steps.indexOf(s) < curIdx ? 'done' : '')}">${esc(s.label)}</span>`).join('')}</div>
    <div class="grid g2"><div class="panel gold"><div class="kv"><span class="k">Responsable actuel</span><span>${esc(e.custodian || '—')}</span><span class="k">Lieu</span><span>${esc(e.place || '—')}</span>
      <span class="k">Description</span><span class="pre">${esc(e.description || '—')}</span></div>
      ${e.photo ? `<div class="thumbs"><div class="thumb" data-photo="${e.photo}" style="width:240px;height:150px"></div></div>` : e.photoUrl ? `<div class="thumbs"><div class="thumb" style="width:240px;height:150px;background-image:url('${esc(e.photoUrl)}')" data-url="${esc(e.photoUrl)}"></div></div>` : ''}
      ${canAct ? `<h3>Étape suivante</h3><div class="row">${steps.filter((s, i) => (i > curIdx || s.key === 'photo') && s.key !== 'consultation' && s.key !== 'resultat').map((s) => `<button class="btn sm" data-s="${s.key}">${esc(s.label)}</button>`).join('')}</div>` : (e.step === 'archive' ? '<div class="banner warn" style="margin-top:10px">Preuve archivée : lecture seule.</div>' : '')}</div>
      <div class="panel"><h3 style="margin-top:0">Chaîne de conservation</h3><div class="timeline">${e.log.map((l) => `<div class="it"><div class="m">${dt(l.t)} · ${esc(l.actor_name)} ${esc(l.actor_matricule || '')}</div>
        <b>${esc(stepLabel(l.step))}</b>${l.description ? `<div class="small">${esc(l.description)}</div>` : ''}${l.custodian_name ? `<div class="muted small">Conservation : ${esc(l.custodian_name)}</div>` : ''}</div>`).join('')}</div></div></div>
    <h3>Analyses</h3>${e.analyses.length ? e.analyses.map((a) => `<div class="entry"><div class="m"><span class="tag ${a.status === 'termine' ? 'ok' : 'warn'}">${a.status === 'termine' ? 'Terminée' : 'En attente'}</span>
      <span>${esc(anaLabel(a.kind))}</span><span>demandée par ${esc(a.requested_by || '?')} le ${dt(a.t)}</span>${a.analyst_name ? `<span>analyste : ${esc(a.analyst_name)} · ${dt(a.dt)}</span>` : ''}</div>
      ${a.result ? `<div class="pre">${esc(a.result)}</div><div class="small">Fiabilité : <b>${esc(a.reliability)} %</b> · Limites : ${esc(a.limits || '')}</div>` : ''}</div>`).join('') : '<div class="empty">Aucune analyse demandée.</div>'}`;
  $('#bk').onclick = () => OS.go('evidence');
  if ($('#dd')) $('#dd').onclick = () => OS.go('dossier', e.dossier);
  fillPhotos(main(), { evidence: id });
  $$('[data-url]').forEach((el) => (el.onclick = () => UI.zoom(el.dataset.url)));
  $$('[data-s]').forEach((b) => (b.onclick = () => evidenceStep(e, b.dataset.s)));
};

const anaLabel = (k) => (S.cfg.analyses || []).find((a) => a.key === k)?.label || k;

async function evidenceStep(e, step) {
  const reload = () => MODS.evidenceOne(e.id);
  let data = { id: e.id, step };
  if (step === 'scelle') {
    const v = await UI.form('Mise sous scellé', [{ key: 'seal', label: 'Numéro de scellé (vide = garder le numéro provisoire)', value: '' }, { key: 'description', label: 'Observations' }]);
    if (!v) return; Object.assign(data, v);
  } else if (step === 'transfert') {
    const cid = await pickAgent('Transfert : agent qui reçoit la preuve');
    if (!cid) return;
    const v = await UI.form('Transfert', [{ key: 'description', label: 'Motif / destination (ex. laboratoire)' }]);
    if (!v) return; Object.assign(data, v, { custodian: cid });
  } else if (step === 'analyse') {
    const v = await UI.form('Demande d\'analyse', [{ key: 'kind', label: 'Analyse', type: 'select', options: S.cfg.analyses.map((a) => ({ v: a.key, l: a.label })) }, { key: 'description', label: 'Précisions' }], 'Demander');
    if (!v) return; Object.assign(data, v);
  } else if (step === 'photo') {
    const p = await pickPhotos(false); if (!p) return; data.photo = p;
  } else {
    const v = await UI.form(stepLabel(step), [{ key: 'description', label: 'Observations' }]);
    if (!v) return; Object.assign(data, v);
    if (step === 'archive' && !(await UI.confirm('Archivage', 'Après archivage, plus aucune action ne sera possible sur cette preuve.'))) return;
  }
  if (ok(await api('evidenceStep', data))) reload();
}

MODS.analyses = async () => {
  main().innerHTML = `<div class="head"><h2>Laboratoire · analyses</h2><span class="sp"></span><select id="st" style="width:auto">${opt('attente', 'En attente')}${opt('termine', 'Terminées')}</select></div><div id="lst"></div>`;
  const load = async () => {
    const r = await api('analyses', { status: $('#st').value });
    if (!ok(r)) return;
    $('#lst').innerHTML = r.list.length ? `<table><tr><th>Scellé</th><th>Type de preuve</th><th>Analyse</th><th>Demandée par</th><th>Date</th><th></th></tr>${r.list.map((a) => `<tr>
      <td class="mono"><a data-e="${a.evidence_id}" style="cursor:pointer;color:var(--gold-hi)">${esc(a.seal)}</a></td><td>${esc(a.type)}</td><td>${esc(anaLabel(a.kind))}</td><td>${esc(a.requested_by || '')}</td><td class="small">${dt(a.t)}</td>
      <td>${a.status === 'attente' ? `<button class="btn sm gold" data-a="${a.id}">Analyser</button>` : `<span class="tag ok">${esc(a.reliability)} %</span> <span class="small">${esc(a.analyst_name || '')}</span>`}</td></tr>`).join('')}</table>` : '<div class="empty">Aucune analyse.</div>';
    $$('[data-e]').forEach((el) => (el.onclick = () => OS.go('evidenceOne', Number(el.dataset.e))));
    $$('[data-a]').forEach((el) => (el.onclick = () => GAMES.analysis(Number(el.dataset.a), load)));
  };
  $('#st').onchange = load;
  load();
};

// ---------- Rapports ----------
MODS.reports = async () => {
  const kinds = S.cfg.reportKinds || {};
  main().innerHTML = `<div class="head"><h2>Rapports</h2><span class="sp"></span>${(S.me.tools.reports || 0) >= 2 ? '<button class="btn gold" id="nw">＋ Rédiger un rapport</button>' : ''}</div>
    <div class="row" style="margin-bottom:10px"><select id="k" style="width:auto">${opt('', 'Tous les types')}${Object.entries(kinds).map(([k, l]) => opt(k, l)).join('')}</select>
      <label class="check"><input type="checkbox" id="mi"> Mes rapports</label><input id="q" placeholder="Titre, référence" style="width:220px"><button class="btn" id="go">Filtrer</button></div><div id="lst"></div>`;
  const load = async () => {
    const r = await api('reports', { kind: $('#k').value, mine: $('#mi').checked, q: $('#q').value });
    if (!ok(r)) return;
    $('#lst').innerHTML = r.list.length ? `<table><tr><th>Référence</th><th>Type</th><th>Titre</th><th>Section</th><th>Auteur</th><th>Date</th></tr>${r.list.map((x) => `<tr class="click" data-r="${x.id}">
      <td class="mono small">${esc(x.ref)}</td><td>${esc(kinds[x.kind] || x.kind)}</td><td>${esc(x.title)}${x.dossier_id ? ` <span class="tag mute">dossier #${esc(x.dossier_id)}</span>` : ''}</td><td>${esc(x.section || '')}</td>
      <td class="small">${esc(x.author_name)} ${esc(x.author_matricule || '')}</td><td class="small">${dt(x.t)}</td></tr>`).join('')}</table>` : '<div class="empty">Aucun rapport.</div>';
    $$('[data-r]').forEach((el) => (el.onclick = () => OS.go('report', Number(el.dataset.r))));
  };
  $('#k').onchange = load; $('#mi').onchange = load; $('#go').onclick = load;
  if ($('#nw')) $('#nw').onclick = () => editReport(null, null);
  load();
};

MODS.report = async (id) => {
  const r = await api('report', { id });
  if (!ok(r)) return;
  const x = r.report;
  main().innerHTML = `<div class="head"><button class="btn ghost" id="bk">← Rapports</button><div><h2>${esc(x.title)}</h2><div class="muted small"><span class="mono">${esc(x.ref)}</span> · ${esc((S.cfg.reportKinds || {})[x.kind] || x.kind)} · ${esc(x.author_name)} ${esc(x.author_matricule || '')} · ${dt(x.t)}${x.u !== x.t ? ` · modifié ${dt(x.u)}` : ''}</div></div>
    <span class="sp"></span>${x.dossier_id ? '<button class="btn" id="dd">Dossier lié</button>' : ''}${x.level >= 3 ? '<button class="btn gold" id="ed">Modifier</button>' : ''}</div>
    <div class="panel"><div class="pre">${esc(x.body)}</div></div>`;
  $('#bk').onclick = () => OS.go('reports');
  if ($('#dd')) $('#dd').onclick = () => OS.go('dossier', x.dossier_id);
  if ($('#ed')) $('#ed').onclick = () => editReport(x, x.dossier_id);
};

async function editReport(x, dossier) {
  const kinds = S.cfg.reportKinds || {};
  const v = await UI.form(x ? 'Modifier le rapport' : 'Nouveau rapport', [
    { key: 'kind', label: 'Type', type: 'select', options: Object.entries(kinds).map(([k, l]) => ({ v: k, l })), value: x && x.kind },
    { key: 'title', label: 'Titre', value: x && x.title, required: true }, { key: 'dossier', label: 'Dossier lié (n° interne, facultatif)', type: 'number', value: x ? x.dossier_id : dossier },
    { key: 'body', label: 'Rapport', type: 'textarea', value: x ? x.body : 'Date et heure :\nLieu :\nAgents présents :\n\nFaits constatés :\n\nMesures prises :\n', rows: 14, required: true }], 'Enregistrer', true);
  if (!v) return;
  const r = await api('reportSave', { id: x && x.id, ...v, dossier: Number(v.dossier) || null });
  if (ok(r)) OS.go('report', r.id);
}
