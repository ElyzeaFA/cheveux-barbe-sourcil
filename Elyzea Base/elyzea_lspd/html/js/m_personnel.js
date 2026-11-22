/* =====================================================================
   Personnel : effectifs, fiche agent, promotions, affectations,
   suspensions, badges, formations, discipline, autorisations ; pellicule
   ===================================================================== */
const CAREER = { promotion: 'Promotion', retrogradation: 'Rétrogradation', grade: 'Changement de grade', affectation: 'Affectation', integration: 'Intégration', depart: 'Départ',
  suspension: 'Suspension', reactivation: 'Réactivation', distinction: 'Distinction', formation: 'Formation' };
const ROLES = { membre: 'Membre', adjoint: 'Responsable adjoint', responsable: 'Responsable' };

MODS.agents = async (filter) => {
  const sec = filter && filter !== 'all' ? filter : '';
  const r = await api('agents', { section: sec });
  if (!ok(r)) return;
  main().innerHTML = `<div class="head"><h2>Effectifs</h2><span class="sp"></span><select id="sf" style="width:auto">${opt('', 'Toutes les sections visibles', sec)}${(S.cfg.sections || []).map((s) => opt(s.key, `${s.key} · ${s.label}`, sec)).join('')}</select></div>
    ${r.list.length ? `<table><tr><th>Agent</th><th>Matricule</th><th>Grade</th><th>Section</th><th>Fonction</th><th>XP</th></tr>${r.list.map((a) => `<tr class="click" data-a="${esc(a.cid)}">
      <td>${a.online ? '🟢' : '⚫'} ${esc(a.name)}</td><td class="mono small">${esc(a.matricule || '')}</td><td>${esc(a.grade)}</td><td>${esc(a.section || '—')}</td>
      <td>${a.role !== 'membre' ? `<span class="tag ok">${esc(ROLES[a.role])}</span> ` : ''}${esc(a.func || '')}</td><td>${esc(a.xp)}</td></tr>`).join('')}</table>` : '<div class="empty">Aucune fiche consultable avec vos droits.</div>'}`;
  $('#sf').onchange = () => OS.go('agents', $('#sf').value || 'all');
  $$('[data-a]').forEach((el) => (el.onclick = () => OS.go('agent', el.dataset.a)));
};

MODS.agent = async (cid) => {
  const r = await api('agent', { cid });
  if (!ok(r)) return;
  const a = r.agent;
  const c = a.can;
  const el = a.eligibility;
  const lv = S.cfg.xpLevels || [0];
  const acts = [];
  if (c.promote || c.demote) acts.push('<button class="btn gold" id="gr">Promouvoir / rétrograder</button>');
  if (c.assign) acts.push('<button class="btn" id="as">Affectation</button>');
  if (c.badge) acts.push('<button class="btn" id="bd">🛡️ Générer la carte professionnelle et l\'insigne</button>');
  if (c.reset) acts.push('<button class="btn" id="rs">Réinitialiser le code</button>');
  if (c.suspend) acts.push(`<button class="btn ${a.account && a.account.status === 'suspended' ? '' : 'danger'}" id="sp">${a.account && a.account.status === 'suspended' ? 'Réactiver l\'accès' : 'Suspendre l\'accès'}</button>`);
  if (c.promote) acts.push('<button class="btn" id="ds">Distinction</button>');
  if (c.training) acts.push('<button class="btn" id="tr">Formation</button>');
  if (c.discipline) acts.push('<button class="btn danger" id="dc">Mesure disciplinaire</button>');
  if (c.grants) acts.push('<button class="btn" id="gt">Autorisation individuelle</button>');
  main().innerHTML = `<div class="head"><button class="btn ghost" id="bk">← Effectifs</button><h2>${esc(a.name)}</h2><span class="tag mute">${a.online ? 'En ligne' : 'Hors ligne'}</span>
    ${a.account ? `<span class="tag ${a.account.status === 'active' ? 'ok' : 'bad'}">Compte ${esc(a.account.status)}</span>` : ''}</div>
    <div class="row" style="margin-bottom:12px">${acts.join('')}</div>
    <div class="grid g3">
      <div class="panel gold"><div class="row" style="align-items:flex-start"><div class="avatar" ${a.photo ? `data-photo="${a.photo}"` : ''}>${a.photo ? '' : '👤'}</div>
        <div class="kv" style="grid-template-columns:110px 1fr;flex:1"><span class="k">Nom</span><span>${esc(a.lastname || '')}</span><span class="k">Prénom</span><span>${esc(a.firstname || '')}</span>
          <span class="k">Naissance</span><span>${esc(a.birthdate || '—')}</span><span class="k">Matricule</span><span class="mono">${esc(a.matricule || '')}</span>
          <span class="k">Grade</span><span><b>${esc(a.grade)}</b></span><span class="k">Section</span><span>${esc(a.section ? secName(a.section) : '—')}</span>
          <span class="k">Fonction</span><span>${esc(ROLES[a.role] || '')}${a.func ? ` · ${esc(a.func)}` : ''}</span><span class="k">Intégration</span><span>${esc(a.recruited || '—')}</span>
          ${a.account && a.account.login ? `<span class="k">Identifiant</span><span class="mono">${esc(a.account.login)}</span>` : ''}</div></div></div>
      <div class="panel"><h3 style="margin-top:0">Progression</h3><div class="stat"><b>${esc(a.xp)} XP</b><span class="muted small">Niveau de compétence ${a.xpLevel} / ${lv.length}</span></div>
        ${Object.keys(a.spec || {}).length ? `<div class="small" style="margin-top:6px">${Object.entries(a.spec).map(([k, v]) => `<span class="chip">${esc(k)} · ${esc(v)} XP</span>`).join(' ')}</div>` : ''}
        ${el ? `<h3>Éligibilité (indicative)</h3>${el.manual ? `<div class="muted">Grade suivant : ${esc(el.next)} — décision de la hiérarchie.</div>` : `<div>Grade suivant : <b>${esc(el.next)}</b></div>
          <div class="small">XP ${esc(el.haveXp)} / ${esc(el.xp)} · ancienneté ${esc(el.haveDays)} / ${esc(el.days)} jours</div><span class="tag ${el.ok ? 'ok' : 'mute'}">${el.ok ? 'Éligible' : 'Pas encore éligible'}</span>`}
          <div class="muted small">L'XP ne donne jamais de grade : la promotion reste une décision humaine.</div>` : ''}
        <h3>Distinctions</h3>${(a.distinctions || []).length ? a.distinctions.map((d) => `<div>🎖️ ${esc(d.label)} <span class="muted small">${esc(d.by)} · ${dt(d.t, false)}</span></div>`).join('') : '<div class="empty">Aucune.</div>'}</div>
      <div class="panel"><h3 style="margin-top:0">Objets professionnels</h3>${a.badges.length ? `<table>${a.badges.map((b) => `<tr><td>${b.kind === 'badge' ? '🛡️ Insigne' : '🪪 Carte'}</td><td class="mono small">${esc(b.serial)}</td>
        <td><span class="tag ${b.status === 'valide' ? 'ok' : 'bad'}">${esc(b.status)}</span></td><td class="small">${dt(b.t, false)}</td></tr>`).join('')}</table>` : '<div class="empty">Aucun objet généré.</div>'}
        <h3>Formations</h3>${a.trainings.length ? `<table>${a.trainings.map((t) => `<tr><td>${esc(t.training)}</td><td>${esc(t.result)}</td><td class="small">${dt(t.t, false)}</td></tr>`).join('')}</table>` : '<div class="empty">—</div>'}</div></div>
    <div class="grid g2" style="margin-top:12px"><div class="panel"><h3 style="margin-top:0">Historique de carrière</h3>${a.career.length ? `<div class="timeline">${a.career.map((x) => `<div class="it"><div class="m">${dt(x.t)} · ${esc(x.actor_name || '')}</div>
        <b>${esc(CAREER[x.kind] || x.kind)}</b> ${x.old_value ? `${esc(x.old_value)} → ` : ''}${esc(x.new_value || '')}${x.reason ? `<div class="small">Motif : ${esc(x.reason)}</div>` : ''}${x.comment ? `<div class="muted small">${esc(x.comment)}</div>` : ''}</div>`).join('')}</div>` : '<div class="empty">—</div>'}</div>
      <div class="panel">${a.discipline ? `<h3 style="margin-top:0">Dossier disciplinaire</h3>${a.discipline.length ? a.discipline.map((x) => `<div class="entry"><div class="m"><span class="tag bad">${esc(x.kind)}</span><span>${dt(x.t)}</span><span>${esc(x.author_name)}</span></div><div class="pre">${esc(x.reason)}</div></div>`).join('') : '<div class="empty">Aucune mesure.</div>'}` : ''}
        ${a.grants ? `<h3>Autorisations individuelles</h3>${a.grants.length ? `<table>${a.grants.map((g) => `<tr style="${g.revoked_at ? 'opacity:.5' : ''}"><td>${esc(g.scope)}:${esc(g.target)}</td><td>${g.level === 0 ? 'Retrait' : esc(g.scope === 'dossier' ? DLEVELS[g.level] : LEVELS[g.level] || g.level)}</td>
          <td class="small">${g.expires_at ? `jusqu'au ${dt(g.expires_at)}` : 'Permanente'}</td><td class="small">${esc(g.granted_by)} · ${esc(g.reason || '')}</td><td>${!g.revoked_at ? `<button class="btn sm ghost" data-gr="${g.id}">Retirer</button>` : 'retirée'}</td></tr>`).join('')}</table>` : '<div class="empty">Aucune.</div>'}` : ''}</div></div>`;
  fillPhotos(main(), { agent: cid });
  $('#bk').onclick = () => OS.go('agents');
  const reload = () => MODS.agent(cid);
  const on = (id, f) => { if ($('#' + id)) $('#' + id).onclick = f; };
  on('gr', async () => {
    const v = await UI.form(`Grade de ${a.name}`, [{ key: 'gradeId', label: `Nouveau grade (actuel : ${a.grade})`, type: 'select', options: (a.grades || []).filter((g) => g.id !== a.gradeId).map((g) => ({ v: g.id, l: `${g.level} · ${g.name}` })) },
      { key: 'reason', label: 'Motif', required: true }, { key: 'comment', label: 'Commentaire administratif' }], 'Continuer');
    if (!v) return;
    const g = (a.grades || []).find((x) => x.id === Number(v.gradeId));
    if (!g || !(await UI.confirm('Confirmation', `${g.level > a.level ? 'Promotion' : 'Rétrogradation'} de ${a.name} : ${a.grade} → ${g.name}.\nMotif : ${v.reason}\n\nL'opération est enregistrée dans l'historique de carrière.`, g.level < a.level))) return;
    if (ok(await api('setGrade', { cid, gradeId: g.id, reason: v.reason, comment: v.comment, confirm: true }))) reload();
  });
  on('as', async () => {
    const v = await UI.form('Affectation', [{ key: 'section', label: 'Section', type: 'select', value: a.section || '', options: [{ v: '', l: '— Sans affectation —' }].concat((S.cfg.sections || []).filter((s) => s.enabled).map((s) => ({ v: s.key, l: `${s.key} · ${s.label}` }))) },
      { key: 'role', label: 'Rôle dans la section', type: 'select', value: a.role, options: Object.entries(ROLES).map(([k, l]) => ({ v: k, l })) }, { key: 'func', label: 'Fonction', value: a.func }, { key: 'reason', label: 'Motif' }]);
    if (v && ok(await api('assign', { cid, ...v }))) reload();
  });
  on('bd', async () => { if (await UI.confirm('Objets professionnels', `Générer la carte professionnelle et l'insigne de ${a.name} ? Les anciens deviennent invalides.`)) { if (ok(await api('issueBadges', { cid }))) reload(); } });
  on('rs', async () => { if (await UI.confirm('Code personnel', `Envoyer un nouveau code temporaire sur le téléphone de service de ${a.name} ?`)) { if (ok(await api('resetCode', { cid }))) reload(); } });
  on('sp', async () => {
    const susp = !(a.account && a.account.status === 'suspended');
    const v = await UI.form(susp ? 'Suspendre l\'accès informatique' : 'Réactiver l\'accès', [{ key: 'reason', label: 'Motif', required: susp }]);
    if (v && ok(await api('suspend', { cid, on: susp, reason: v.reason }))) reload();
  });
  on('ds', async () => { const v = await UI.form('Distinction', [{ key: 'label', label: 'Intitulé', required: true }, { key: 'reason', label: 'Motif' }]); if (v && ok(await api('distinction', { cid, ...v }))) reload(); });
  on('tr', async () => {
    const v = await UI.form('Formation', [{ key: 'training', label: 'Formation', type: 'select', options: (S.cfg.trainings || []).map((t) => ({ v: t.key, l: t.label })) },
      { key: 'result', label: 'Résultat', type: 'select', options: [{ v: 'valide', l: 'Validée' }, { v: 'echec', l: 'Non validée' }, { v: 'en_cours', l: 'En cours' }] }, { key: 'score', label: 'Score (0-100)', type: 'number' }, { key: 'notes', label: 'Notes' }]);
    if (v && ok(await api('trainingAdd', { cid, ...v }))) reload();
  });
  on('dc', async () => {
    const v = await UI.form('Mesure disciplinaire', [{ key: 'kind', label: 'Mesure', type: 'select', options: ['Avertissement', 'Blâme', 'Mise à pied', 'Rétrogradation', 'Révocation', 'Rappel à l\'ordre'] },
      { key: 'reason', label: 'Motif détaillé', type: 'textarea', required: true }, { key: 'dossier', label: 'Dossier IAD lié (n° interne)', type: 'number' }]);
    if (v && ok(await api('disciplineAdd', { cid, ...v }))) reload();
  });
  on('gt', async () => {
    const v = await UI.form('Autorisation individuelle', [
      { key: 'scope', label: 'Portée', type: 'select', options: [{ v: 'rubric', l: 'Rubrique (section, outil…)' }, { v: 'dossier', l: 'Dossier précis' }, { v: 'org', l: 'Organisation GMU précise' }] },
      { key: 'target', label: 'Cible', required: true, help: 'Rubrique : sec:CID, sec:GMU, tool:evidence, iad_sensitive, personnel, discipline… · Dossier / organisation : numéro interne' },
      { key: 'level', label: 'Niveau', type: 'select', options: [{ v: 0, l: '0 · Retrait d\'accès' }, { v: 1, l: '1 · Consultation' }, { v: 2, l: '2 · Modification / ajout' }, { v: 3, l: '3 · Gestion / modification' }, { v: 4, l: '4 · Gestion (dossier)' }] },
      { key: 'hours', label: 'Durée en heures (0 = permanente)', type: 'number', value: 0 }, { key: 'reason', label: 'Motif', required: true }], 'Attribuer');
    if (v && ok(await api('grantAdd', { cid, ...v, level: Number(v.level), hours: Number(v.hours) }))) reload();
  });
  $$('[data-gr]').forEach((b) => (b.onclick = async () => { if (ok(await api('grantRevoke', { id: Number(b.dataset.gr) }))) reload(); }));
};

// ---------- Pellicule ----------
MODS.photos = async () => {
  const r = await api('photos');
  if (!ok(r)) return;
  const card = (p, mine) => `<div class="photo"><div class="img" data-photo="${p.id}"></div><div class="c"><b>n°${p.id}</b> ${esc(p.caption || '')}<span class="muted small">${dt(p.t)} · ${esc(p.place || '')}${p.from ? ` · de ${esc(p.from)}` : ''}</span>
    ${mine ? `<div class="row"><button class="btn sm" data-cap="${p.id}">Légende</button><button class="btn sm" data-sh="${p.id}">Transmettre</button><button class="btn sm" data-me="${p.id}">Photo d'identité</button><button class="btn sm danger" data-del="${p.id}">✕</button></div>` : ''}</div></div>`;
  main().innerHTML = `<div class="head"><h2>Pellicule</h2><span class="sp"></span><span class="muted small">Prendre une photo en jeu : commande /lspd_photo [légende]</span></div>
    ${r.list.length ? `<div class="photos">${r.list.map((p) => card(p, true)).join('')}</div>` : '<div class="empty">Aucune photo.</div>'}
    ${r.shared.length ? `<h3>Photos transmises par des collègues</h3><div class="photos">${r.shared.map((p) => card(p, false)).join('')}</div>` : ''}`;
  fillPhotos(main());
  $$('[data-cap]').forEach((b) => (b.onclick = async () => { const v = await UI.form('Légende', [{ key: 'caption', label: 'Légende' }]); if (v && ok(await api('photoCaption', { id: Number(b.dataset.cap), caption: v.caption }))) MODS.photos(); }));
  $$('[data-sh]').forEach((b) => (b.onclick = async () => { const cid = await pickAgent('Transmettre la photo à', S.me.cid); if (cid) ok(await api('photoShare', { id: Number(b.dataset.sh), cid })); }));
  $$('[data-me]').forEach((b) => (b.onclick = async () => ok(await api('setMyPhoto', { photo: Number(b.dataset.me) }))));
  $$('[data-del]').forEach((b) => (b.onclick = async () => { if (await UI.confirm('Supprimer', 'Supprimer définitivement cette photo ?', true)) { if (ok(await api('photoDelete', { id: Number(b.dataset.del) }))) MODS.photos(); } }));
};
