/* =====================================================================
   Base citoyenne (fiche, casier, contraventions) et base véhicules
   ===================================================================== */
MODS.citizens = async (arg) => {
  main().innerHTML = `<div class="head"><h2>Base citoyenne</h2><span class="sp"></span>
    <input id="q" placeholder="Nom, prénom ou identifiant" style="width:320px" value="${esc(arg && arg.q || '')}"><button class="btn gold" id="go">Rechercher</button></div><div id="res"><div class="empty">Recherchez un citoyen.</div></div>`;
  const go = async () => {
    const r = await api('citizenSearch', { q: $('#q').value });
    if (!ok(r)) return;
    $('#res').innerHTML = r.list.length ? `<table><tr><th>Nom</th><th>Date de naissance</th><th>Identifiant</th></tr>${r.list.map((c) => `<tr class="click" data-c="${esc(c.cid)}"><td>${esc(c.name)}</td><td>${esc(c.birthdate || '—')}</td><td class="mono small">${esc(c.cid)}</td></tr>`).join('')}</table>` : '<div class="empty">Aucun résultat.</div>';
    $$('[data-c]').forEach((el) => (el.onclick = () => OS.go('citizen', el.dataset.c)));
  };
  $('#go').onclick = go;
  $('#q').onkeydown = (e) => { if (e.key === 'Enter') go(); };
  $('#q').focus();
  if (arg && arg.q) go();
};

MODS.citizen = async (cid) => {
  const r = await api('citizen', { cid });
  if (!ok(r)) return;
  const c = r.citizen;
  const f = c.file;
  const lv = c.level;
  main().innerHTML = `
    <div class="head"><button class="btn ghost" id="bk">← Recherche</button><h2>${esc(c.name)}</h2>${c.isAgent ? '<span class="tag ok">Agent LSPD</span>' : ''}<span class="sp"></span>
      ${lv >= 3 ? '<button class="btn" id="rec">Inscrire au casier</button>' : ''}${lv >= 2 ? `<button class="btn gold" id="fl">${f ? 'Modifier la fiche' : 'Créer la fiche citoyenne'}</button>` : ''}</div>
    ${c.wanted.length ? `<div class="banner warn">⚠ Avis de recherche actif : ${c.wanted.map((w) => `${esc(w.reason)} (danger ${esc(w.danger)})`).join(' · ')}</div>` : ''}
    <div class="grid g3">
      <div class="panel gold"><h3 style="margin-top:0">Identité</h3><div class="kv">
        <span class="k">Nom</span><span>${esc(c.lastname)}</span><span class="k">Prénom</span><span>${esc(c.firstname)}</span>
        <span class="k">Naissance</span><span>${esc(c.birthdate || '—')}</span><span class="k">Nationalité</span><span>${esc(c.nationality || '—')}</span>
        <span class="k">Téléphone</span><span>${esc(c.phone || '—')}</span><span class="k">Profession</span><span>${esc(c.job || '—')}</span>
        <span class="k">Permis</span><span>${c.licences.driver ? '<span class="tag ok">Conduire</span>' : '<span class="tag mute">Pas de permis</span>'} ${c.licences.weapon ? '<span class="tag warn">Port d\'arme</span>' : ''}</span>
        <span class="k">Identifiant</span><span class="mono small">${esc(c.cid)}</span></div></div>
      <div class="panel"><h3 style="margin-top:0">Fiche citoyenne</h3>${f ? `<div class="row">${f.photo ? `<div class="avatar" style="background-image:url('${esc(f.photo)}')"></div>` : ''}<div>
        <div class="muted small">Créée par ${esc(f.created_by || '?')} le ${dt(f.t, false)} · mise à jour ${dt(f.u)}</div>
        <div>Signes distinctifs : ${esc(f.marks || '—')}</div><div>Dangerosité : ${['Non évaluée', 'Faible', 'Moyenne', 'Élevée'][f.danger || 0]}</div></div></div>
        <div class="pre" style="margin-top:8px">${esc(f.notes || '')}</div>` : '<div class="empty">Aucune fiche citoyenne (elle n\'est jamais créée automatiquement).</div>'}</div>
      <div class="panel"><h3 style="margin-top:0">Casier judiciaire</h3>${c.records.length ? c.records.map((x) => `<div class="entry" style="${x.status === 'efface' ? 'opacity:.5;text-decoration:line-through' : ''}">
        <div class="m"><span>${dt(x.t, false)}</span><span>${esc(x.author_name)} ${esc(x.author_matricule || '')}</span>${x.dossier_id ? `<a class="small" data-d="${x.dossier_id}" style="cursor:pointer;color:var(--gold-hi)">dossier #${x.dossier_id}</a>` : ''}</div>
        <b>${esc(x.offense)}</b>${x.sentence ? `<div>${esc(x.sentence)}</div>` : ''}</div>`).join('') : '<div class="empty">Casier vierge.</div>'}</div>
    </div>
    <div class="grid g2" style="margin-top:12px">
      <div class="panel"><h3 style="margin-top:0">Contraventions et procès-verbaux</h3>
        ${c.fines.length ? `<table><tr><th>Date</th><th>Infraction</th><th>Montant</th><th>Agent</th><th></th></tr>${c.fines.map((x) => `<tr><td class="small">${dt(x.t, false)}</td><td>${esc(x.offense)}<div class="muted small">${esc(x.reason || '')}</div></td><td>${esc(x.amount)} $</td><td class="small">${esc(x.officer_name || '')} ${esc(x.officer_matricule || '')}</td><td>${x.paid ? '<span class="tag ok">Payée</span>' : '<span class="tag bad">Due</span>'}</td></tr>`).join('')}</table>` : '<div class="empty">Aucune contravention.</div>'}
        ${c.pv.length ? `<h3>Procès-verbaux (carnet)</h3><table>${c.pv.map((x) => `<tr><td class="mono small">${esc(x.ref)}</td><td>${esc(x.offense)}</td><td>${esc(x.place || '')}</td><td>${esc(x.amount)} $</td><td class="small">${esc(x.officer_name)}</td></tr>`).join('')}</table>` : ''}
        ${c.alcotests.length ? `<h3>Contrôles d'alcoolémie</h3><table>${c.alcotests.map((x) => `<tr><td class="small">${dt(x.t)}</td><td>${esc(x.breath)} mg/L</td><td><span class="tag ${x.verdict === 'negatif' ? 'ok' : 'bad'}">${esc(x.verdict)}</span></td><td class="small">${esc(x.officer_name)} · ${esc(x.place || '')}</td></tr>`).join('')}</table>` : ''}</div>
      <div class="panel"><h3 style="margin-top:0">Dossiers associés</h3>${c.dossiers.length ? `<table>${c.dossiers.map((d) => `<tr class="click" data-d="${d.id}"><td class="mono small">${esc(d.ref)}</td><td>${esc(d.title)}</td><td>${esc(d.role)}</td><td>${clsTag(d.classification)}</td></tr>`).join('')}</table>` : '<div class="empty">Aucun dossier accessible.</div>'}
        <h3>Véhicules</h3>${c.vehicles.length ? c.vehicles.map((v) => `<span class="chip" data-p="${esc(v.plate)}" style="cursor:pointer;margin:2px">${esc(v.plate)} · ${esc(v.vehicle)}</span>`).join('') : '<div class="empty">Aucun véhicule.</div>'}
        ${c.orgs ? `<h3>Organisations (GMU)</h3>${c.orgs.length ? c.orgs.map((o) => `<span class="chip" data-o="${o.id}" style="cursor:pointer;margin:2px">${esc(o.name)} · ${esc(o.rank || 'membre')} · fiabilité ${esc(o.reliability || '?')}</span>`).join('') : '<div class="empty">Aucune appartenance connue.</div>'}` : ''}</div>
    </div>`;
  $('#bk').onclick = () => OS.go('citizens');
  $$('[data-d]').forEach((el) => (el.onclick = () => OS.go('dossier', Number(el.dataset.d))));
  $$('[data-p]').forEach((el) => (el.onclick = () => OS.go('vehicle', el.dataset.p)));
  $$('[data-o]').forEach((el) => (el.onclick = () => OS.go('org', Number(el.dataset.o))));
  if ($('#fl')) $('#fl').onclick = async () => {
    const v = await UI.form('Fiche citoyenne', [
      { key: 'photo', label: 'Photo (lien https)', value: f && f.photo }, { key: 'marks', label: 'Signes distinctifs', value: f && f.marks },
      { key: 'danger', label: 'Dangerosité', type: 'select', value: f ? f.danger : 0, options: [{ v: 0, l: 'Non évaluée' }, { v: 1, l: 'Faible' }, { v: 2, l: 'Moyenne' }, { v: 3, l: 'Élevée' }] },
      { key: 'notes', label: 'Notes', type: 'textarea', value: f && f.notes, rows: 6 }]);
    if (v && ok(await api('citizenFile', { cid, ...v, danger: Number(v.danger) }))) MODS.citizen(cid);
  };
  if ($('#rec')) $('#rec').onclick = async () => {
    const v = await UI.form('Inscription au casier judiciaire', [{ key: 'offense', label: 'Infraction / condamnation', required: true }, { key: 'sentence', label: 'Peine prononcée' },
      { key: 'dossier', label: 'N° interne du dossier lié (facultatif)', type: 'number' }], 'Inscrire');
    if (v && await UI.confirm('Casier judiciaire', `Inscrire « ${v.offense} » au casier de ${c.name} ? Cette inscription est journalisée.`)) {
      if (ok(await api('recordAdd', { cid, ...v }))) MODS.citizen(cid);
    }
  };
};

// ---------- Véhicules ----------
MODS.vehicles = async () => {
  main().innerHTML = `<div class="head"><h2>Base véhicules</h2><span class="sp"></span><input id="q" placeholder="Plaque" style="width:200px;text-transform:uppercase"><button class="btn gold" id="go">Rechercher</button></div>
    <h3>Véhicules signalés</h3><div id="res"></div>`;
  const draw = (r) => {
    $('#res').innerHTML = r.list.length ? `<table>${r.list.map((v) => `<tr class="click" data-p="${esc(v.plate)}"><td class="mono">${esc(v.plate)}</td><td>${esc(v.vehicle || v.kind || '')}</td><td>${esc(v.reason || '')}</td><td class="small">${v.t ? dt(v.t) : ''}</td></tr>`).join('')}</table>` : '<div class="empty">Aucun véhicule.</div>';
    $$('[data-p]').forEach((el) => (el.onclick = () => OS.go('vehicle', el.dataset.p)));
  };
  const go = async () => {
    const q = $('#q').value.trim();
    if (q.length >= 2 && q.length <= 8) { const one = await api('vehicle', { plate: q }); if (one.vehicle && (one.vehicle.registered || one.vehicle.flags.length)) return OS.go('vehicle', q); }
    const r = await api('vehicleSearch', { q }); if (ok(r)) draw(r);
  };
  $('#go').onclick = go; $('#q').onkeydown = (e) => { if (e.key === 'Enter') go(); };
  const r = await api('vehicleSearch', { q: '' }); if (ok(r)) draw(r);
};

MODS.vehicle = async (plate) => {
  const r = await api('vehicle', { plate });
  if (!ok(r)) return;
  const v = r.vehicle;
  const active = v.flags.filter((f) => f.status === 'actif');
  main().innerHTML = `<div class="head"><button class="btn ghost" id="bk">← Véhicules</button><h2 class="mono">${esc(v.plate)}</h2><span class="sp"></span>
    ${v.level >= 2 ? '<button class="btn" id="ck">Enregistrer un contrôle</button><button class="btn gold" id="fg">Signaler</button>' : ''}</div>
    ${active.length ? `<div class="banner warn">⚠ ${active.map((f) => `${esc(f.kind.toUpperCase())} : ${esc(f.reason)}`).join(' · ')}</div>` : ''}
    <div class="grid g2"><div class="panel gold"><div class="kv"><span class="k">Immatriculé</span><span>${v.registered ? 'Oui' : 'Non (plaque inconnue)'}</span>
      <span class="k">Modèle</span><span>${esc(v.model || '—')}</span><span class="k">Propriétaire</span><span>${v.owner ? `<a data-c="${esc(v.owner.cid)}" style="cursor:pointer;color:var(--gold-hi)">${esc(v.owner.name)}</a>` : '—'}</span>
      <span class="k">État</span><span>${v.state == 2 ? 'En fourrière' : v.state == 1 ? 'Au garage' : v.state == 0 ? 'Sorti' : '—'}</span></div>
      <h3>Dossiers</h3>${v.dossiers.length ? v.dossiers.map((d) => `<span class="chip" data-d="${d.id}" style="cursor:pointer">${esc(d.ref)} · ${esc(d.title)}</span>`).join(' ') : '<div class="empty">Aucun dossier accessible.</div>'}</div>
      <div class="panel"><h3 style="margin-top:0">Signalements</h3>${v.flags.length ? `<table>${v.flags.map((f) => `<tr><td><span class="tag ${f.status === 'actif' ? 'bad' : 'mute'}">${esc(f.kind)}</span></td><td>${esc(f.reason)}<div class="muted small">${esc(f.author_name)} · ${dt(f.t)}${f.closed_by ? ` · levé par ${esc(f.closed_by)}` : ''}</div></td>
        <td>${f.status === 'actif' && v.level >= 2 ? `<button class="btn sm" data-x="${f.id}">Lever</button>` : ''}</td></tr>`).join('')}</table>` : '<div class="empty">Aucun.</div>'}
        <h3>Historique des contrôles</h3>${v.checks.length ? `<table>${v.checks.map((c) => `<tr><td class="small">${dt(c.t)}</td><td>${esc(c.result || '')}</td><td class="small">${esc(c.place || '')}</td><td class="small">${esc(c.officer_name)}</td></tr>`).join('')}</table>` : '<div class="empty">Aucun contrôle.</div>'}</div></div>`;
  $('#bk').onclick = () => OS.go('vehicles');
  $$('[data-c]').forEach((el) => (el.onclick = () => OS.go('citizen', el.dataset.c)));
  $$('[data-d]').forEach((el) => (el.onclick = () => OS.go('dossier', Number(el.dataset.d))));
  $$('[data-x]').forEach((el) => (el.onclick = async () => { if (ok(await api('vehicleFlag', { plate: v.plate, close: Number(el.dataset.x) }))) MODS.vehicle(plate); }));
  if ($('#fg')) $('#fg').onclick = async () => {
    const x = await UI.form('Signaler le véhicule', [{ key: 'kind', label: 'Type', type: 'select', options: [{ v: 'recherche', l: 'Recherché' }, { v: 'vole', l: 'Volé' }, { v: 'signalement', l: 'Signalement' }] }, { key: 'reason', label: 'Motif', required: true }]);
    if (x && ok(await api('vehicleFlag', { plate: v.plate, ...x }))) MODS.vehicle(plate);
  };
  if ($('#ck')) $('#ck').onclick = async () => {
    const st = await post('street');
    const x = await UI.form('Contrôle du véhicule', [{ key: 'result', label: 'Résultat', required: true }, { key: 'place', label: 'Lieu', value: st && st.street }]);
    if (x && ok(await api('vehicleCheck', { plate: v.plate, ...x }))) MODS.vehicle(plate);
  };
};
