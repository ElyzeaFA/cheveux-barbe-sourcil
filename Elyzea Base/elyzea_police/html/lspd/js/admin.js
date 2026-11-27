/* =====================================================================
   Menu administrateur (/lspd_admin) : tout se règle sans toucher au code
   ===================================================================== */
const ADMIN = {
  data: null, tab: 'grades',
  async show() {
    S.admin = true;
    $('#os').classList.remove('hidden');
    const r = await adm('overview');
    if (!ok(r)) return ADMIN.hide();
    ADMIN.data = r;
    S.cfg = S.cfg || {};
    S.cfg.map = r.map; S.cfg.sections = r.sections;
    ADMIN.frame();
  },
  hide() { S.admin = false; $('#os').classList.add('hidden'); UI.close(); post('close'); },
  async reload(tab) { const r = await adm('overview'); if (ok(r)) { ADMIN.data = r; S.cfg.sections = r.sections; } ADMIN.go(tab || ADMIN.tab); },
  frame() {
    const tabs = [['grades', '🎖️', 'Grades et droits'], ['sections', '🏛️', 'Sections'], ['secgrades', '🎗️', 'Grades de section'], ['members', '👮', 'Agents et comptes'], ['grants', '🔑', 'Autorisations'],
      ['computers', '🖥️', 'Ordinateurs'], ['contents', '🧩', 'Contenus'], ['logs', '📜', 'Historiques'], ['backups', '💾', 'Sauvegardes']];
    // Même apparence que l'ordinateur : fond LSPD, fenêtre « Administration », barre des tâches
    $('#screen').innerHTML = `<div class="desktop"><div class="wall"></div>
      <div class="win max adm-win"><div class="win-bar"><span class="win-ico">🛠️</span><b>Administration du système LSPD</b><span class="muted small" style="margin-left:8px">Staff · /lspd_admin</span><span class="sp"></span>
        <button data-w="close" class="x" id="cl" title="Fermer">✕</button></div>
        <div class="adm-body"><nav class="adm-side" id="nav"><div class="grp">Configuration</div>${tabs.map(([k, i, l]) => `<a data-v="${k}"><span>${i}</span>${esc(l)}</a>`).join('')}</nav><main id="main"></main></div></div>
      <div class="taskbar"><button class="start" title="LSPD-OS">${SEAL.replace('class="seal"', '')}</button><div class="tasks"><button class="task on"><span>🛠️</span>Administration</button></div><span class="sp"></span>
        <div class="tray"><span class="net">📶 MDT</span><div class="clock" id="clock"></div></div></div></div>`;
    $('#cl').onclick = () => ADMIN.hide();
    OS.tick();
    $$('#nav a').forEach((a) => (a.onclick = () => ADMIN.go(a.dataset.v)));
    ADMIN.go(ADMIN.tab);
  },
  go(tab) {
    ADMIN.tab = tab;
    $$('#nav a').forEach((a) => a.classList.toggle('on', a.dataset.v === tab));
    main().scrollTop = 0;
    ADMIN[`t_${tab}`]();
  },

  // ---------- Grades ----------
  t_grades() {
    const D = ADMIN.data;
    main().innerHTML = `<div class="head"><div><h2>Grades et droits</h2><div class="muted">Les noms et niveaux des grades viennent d'elyzea_police (tablette › Direction › Grades). Ici : rôle officiel et capacités du système informatique.</div></div>
      <span class="sp"></span>${D.jobs.map((j) => `<button class="btn danger" data-inst="${esc(j)}">Installer la hiérarchie officielle (${esc(j)})</button>`).join('')}</div>
      <div style="overflow-x:auto"><table><tr><th>Grade</th><th>Niveau</th><th>Rôle officiel</th>${D.caps.map((c) => `<th title="${esc(c.label)}" style="writing-mode:vertical-rl;transform:rotate(180deg);height:150px;font-size:10px">${esc(c.label.split(' (')[0])}</th>`).join('')}<th></th></tr>
      ${D.grades.map((g) => `<tr data-g="${g.id}"><td><b>${esc(g.name)}</b><div class="muted small">${esc(g.job)}${g.auto ? ' · déduit automatiquement' : ''}</div></td><td>${g.level}</td>
        <td><select data-tier style="width:170px">${D.tiers.map((t) => opt(t.key, t.name, g.tier)).join('')}</select></td>
        ${D.caps.map((c) => `<td><input type="checkbox" data-cap="${c.key}" ${g.caps[c.key] ? 'checked' : ''}></td>`).join('')}
        <td><button class="btn sm gold" data-sv>Enregistrer</button><button class="btn sm ghost" data-rs title="Capacités par défaut du rôle">↺</button></td></tr>`).join('')}</table></div>`;
    $$('tr[data-g]').forEach((tr) => {
      const id = Number(tr.dataset.g);
      const caps = () => { const o = {}; $$('[data-cap]', tr).forEach((c) => { o[c.dataset.cap] = c.checked; }); return o; };
      $('[data-sv]', tr).onclick = async () => { if (ok(await adm('gradeRule', { id, tier: $('[data-tier]', tr).value, caps: caps() }))) ADMIN.reload('grades'); };
      $('[data-rs]', tr).onclick = async () => { if (ok(await adm('gradeRule', { id, tier: $('[data-tier]', tr).value, resetCaps: true }))) ADMIN.reload('grades'); };
    });
    $$('[data-inst]').forEach((b) => (b.onclick = async () => {
      if (!(await UI.confirm('Hiérarchie officielle', `Remplacer les grades de « ${b.dataset.inst} » par les 14 grades officiels (Recrue → Chef de la police) ?\nLes agents sont reclassés selon leur rang actuel. Une sauvegarde est faite avant.`, true))) return;
      if (ok(await adm('installOfficial', { job: b.dataset.inst, confirm: true }))) ADMIN.reload('grades');
    }));
  },

  // ---------- Sections ----------
  t_sections() {
    const D = ADMIN.data;
    main().innerHTML = `<div class="head"><h2>Sections</h2><span class="sp"></span><button class="btn gold" id="nw">＋ Nouvelle section</button></div>
      <table><tr><th>Code</th><th>Nom</th><th>Outils communs (niveau max des membres)</th><th>Catégories</th><th>État</th><th></th></tr>${D.sections.map((s) => `<tr>
        <td><i class="dot" style="display:inline-block;width:10px;height:10px;border-radius:50%;background:${esc(s.color)}"></i> <b>${esc(s.key)}</b></td><td>${esc(s.icon || '')} ${esc(s.label)}</td>
        <td class="small">${D.tools.map((t) => `${esc(t.label)} : ${esc(LEVELS[s.tools[t.key] || 0])}`).join('<br>')}</td><td class="small">${esc((s.categories || []).join(', ') || 'par défaut')}</td>
        <td>${s.enabled ? '<span class="tag ok">Active</span>' : '<span class="tag mute">Désactivée</span>'}</td><td><button class="btn sm" data-e="${esc(s.key)}">Modifier</button><button class="btn sm danger" data-x="${esc(s.key)}">Supprimer</button></td></tr>`).join('')}</table>`;
    const edit = async (s) => {
      s = s || { tools: {}, enabled: true };
      const v = await UI.form(s.key ? `Section ${s.key}` : 'Nouvelle section', [
        { key: 'key', label: 'Code (2 à 16 lettres)', value: s.key, required: true }, { key: 'label', label: 'Nom', value: s.label, required: true },
        { key: 'color', label: 'Couleur (#rrggbb)', value: s.color || '#3b82f6' }, { key: 'icon', label: 'Icône (emoji)', value: s.icon }, { key: 'sort', label: 'Ordre', type: 'number', value: s.sort },
        { key: 'description', label: 'Mission', type: 'textarea', value: s.description },
        ...D.tools.map((t) => ({ key: `tool_${t.key}`, label: t.label, type: 'select', value: s.tools[t.key] || 0, options: LEVELS.map((l, i) => ({ v: i, l })) })),
        { key: 'categories', label: 'Catégories de dossiers (une par ligne, vide = par défaut)', type: 'textarea', value: (s.categories || []).join('\n') },
        { key: 'enabled', label: 'Section active', type: 'check', value: s.enabled }], 'Enregistrer', true);
      if (!v) return;
      const tools = {}; D.tools.forEach((t) => { tools[t.key] = Number(v[`tool_${t.key}`]); });
      const cats = v.categories.split('\n').map((x) => x.trim()).filter(Boolean);
      if (ok(await adm('sectionSave', { key: v.key, label: v.label, color: v.color, icon: v.icon, sort: Number(v.sort), description: v.description, tools, categories: cats.length ? cats : null, enabled: v.enabled }))) ADMIN.reload('sections');
    };
    $('#nw').onclick = () => edit(null);
    $$('[data-e]').forEach((b) => (b.onclick = () => edit(D.sections.find((s) => s.key === b.dataset.e))));
    $$('[data-x]').forEach((b) => (b.onclick = async () => { if (await UI.confirm('Supprimer', `Supprimer la section ${b.dataset.x} ? (utilisée : elle sera désactivée)`, true)) { if (ok(await adm('sectionDelete', { key: b.dataset.x }))) ADMIN.reload('sections'); } }));
  },

  // ---------- Grades de section ----------
  async t_secgrades() {
    const [r, m] = await Promise.all([adm('secGrades'), adm('members')]);
    if (!ok(r)) return;
    const D = ADMIN.data;
    const agents = (m.list || []);
    const holders = (gid, sec) => agents.filter((a) => ((r.assigned || {})[a.cid] || {})[sec] === gid);
    main().innerHTML = `<div class="head"><div><h2>Grades de section</h2><div class="muted">Chaque section a ses grades. Un agent qui a un grade dans une section la voit sur son ordinateur
      (accès selon le grade). Le grade « responsable » gère la section et attribue les grades inférieurs au sien.</div></div><span class="sp"></span><button class="btn gold" id="sgAssign">＋ Attribuer à un agent</button></div>
      ${D.sections.map((s) => { const list = r.list.filter((g) => g.section === s.key); return `<div class="panel" style="margin-bottom:12px">
        <div class="row" style="align-items:center"><h3 style="margin:0"><i class="dot" style="display:inline-block;width:10px;height:10px;border-radius:50%;background:${esc(s.color)}"></i> ${esc(s.key)} · ${esc(s.label)}</h3>
        <span class="sp"></span><button class="btn sm" data-new="${esc(s.key)}">＋ Grade</button></div>
        ${list.length ? `<table><tr><th>Rang</th><th>Grade</th><th>Accès à la section</th><th>Agents</th><th></th></tr>${list.map((g) => { const h = holders(g.id, s.key); return `<tr>
          <td class="mono">${g.rank}</td><td><b>${esc(g.name)}</b> ${g.head ? '<span class="tag ok">responsable</span>' : ''}</td><td>${esc(LEVELS[g.access])}</td>
          <td class="small">${h.length ? h.map((a) => esc(a.name)).join(', ') : '<span class="muted">—</span>'}</td>
          <td><button class="btn sm" data-ed="${g.id}">Modifier</button><button class="btn sm danger" data-del="${g.id}">Supprimer</button></td></tr>`; }).join('')}</table>` : '<div class="empty">Aucun grade.</div>'}</div>`; }).join('')}`;
    const edit = async (g, sec) => {
      g = g || { section: sec, rank: (r.list.filter((x) => x.section === sec).reduce((a, x) => Math.max(a, x.rank), 0) + 1), access: 2, head: false };
      const v = await UI.form(g.id ? `Grade de section · ${g.section}` : `Nouveau grade · ${g.section}`, [
        { key: 'name', label: 'Nom', value: g.name, required: true },
        { key: 'rank', label: 'Rang dans la section (1 = le plus bas)', type: 'number', value: g.rank },
        { key: 'access', label: 'Accès à la section', type: 'select', value: g.access, options: [1, 2, 3].map((i) => ({ v: i, l: LEVELS[i] })) },
        { key: 'head', label: 'Responsable de la section (gestion, attribue les grades inférieurs)', type: 'check', value: g.head }], 'Enregistrer');
      if (!v) return;
      if (ok(await adm('secGradeSave', { id: g.id, section: g.section, name: v.name, rank: Number(v.rank), access: Number(v.access), head: v.head }))) ADMIN.go('secgrades');
    };
    $$('[data-new]').forEach((b) => (b.onclick = () => edit(null, b.dataset.new)));
    $$('[data-ed]').forEach((b) => (b.onclick = () => edit(r.list.find((g) => g.id === Number(b.dataset.ed)))));
    $$('[data-del]').forEach((b) => (b.onclick = async () => { if (await UI.confirm('Supprimer', 'Supprimer ce grade de section ?', true)) { if (ok(await adm('secGradeDelete', { id: Number(b.dataset.del) }))) ADMIN.go('secgrades'); } }));
    $('#sgAssign').onclick = async () => {
      const v = await UI.form('Attribuer un grade de section', [
        { key: 'cid', label: 'Agent', type: 'select', options: agents.map((a) => ({ v: a.cid, l: `${a.name} · ${a.matricule || '?'} · ${a.grade}` })) },
        { key: 'gradeId', label: 'Grade de section (ou retirer)', type: 'select', options: D.sections.flatMap((s) => [{ v: `0:${s.key}`, l: `${s.key} · — retirer de la section —` }]
          .concat(r.list.filter((g) => g.section === s.key).map((g) => ({ v: `${g.id}:${s.key}`, l: `${s.key} · ${g.name}${g.head ? ' (responsable)' : ''}` })))) }], 'Attribuer');
      if (!v) return;
      const [gid, sec] = v.gradeId.split(':');
      if (ok(await adm('secAssign', { cid: v.cid, section: sec, gradeId: Number(gid) || null }))) ADMIN.go('secgrades');
    };
  },

  // ---------- Agents et comptes ----------
  async t_members() {
    const [r, ss] = await Promise.all([adm('members'), adm('sessions')]);
    if (!ok(r)) return;
    main().innerHTML = `<div class="head"><h2>Agents et comptes</h2></div>
      <h3>Sessions ouvertes</h3>${(ss.list || []).length ? `<table>${ss.list.map((s) => `<tr><td>${esc(s.name)}</td><td class="mono">${esc(s.login)}</td><td>${esc(s.computer)}</td><td class="small">depuis ${dt(s.since)} · ${s.locked ? 'verrouillée' : 'active'}</td>
        <td><button class="btn sm danger" data-end="${s.src}">Révoquer</button></td></tr>`).join('')}</table>` : '<div class="empty">Aucune session.</div>'}
      <h3>Agents du LSPD</h3><table><tr><th>Agent</th><th>Grade</th><th>Section</th><th>Compte</th><th>Dernière connexion</th><th></th></tr>${r.list.map((a) => `<tr>
        <td>${a.online ? '🟢' : '⚫'} ${esc(a.name)} <span class="muted small">${esc(a.matricule || '')}</span></td><td>${esc(a.grade)}</td><td>${esc(a.section || '—')} ${a.role !== 'membre' ? `<span class="tag ok">${esc(a.role)}</span>` : ''} ${esc(a.func || '')}</td>
        <td class="mono small">${esc(a.login || '—')} ${a.status ? `<span class="tag ${a.status === 'active' ? 'ok' : 'bad'}">${esc(a.status)}</span>` : ''}${a.lockedUntil > Date.now() / 1000 ? ' <span class="tag warn">bloqué</span>' : ''}</td>
        <td class="small">${esc(a.lastLogin || '—')}</td><td><button class="btn sm" data-as="${esc(a.cid)}">Affecter</button><button class="btn sm" data-rs="${esc(a.cid)}">${a.login ? 'Nouveau code' : 'Créer le compte'}</button>
        ${a.login ? `<select data-st="${esc(a.cid)}" style="width:auto;padding:3px">${opt('', 'Statut…')}${opt('active', 'Actif / débloquer')}${opt('suspended', 'Suspendu')}${opt('disabled', 'Désactivé')}</select>` : ''}
        <button class="btn sm ghost" data-lg="${esc(a.cid)}">Connexions</button></td></tr>`).join('')}</table>`;
    $$('[data-end]').forEach((b) => (b.onclick = async () => { if (ok(await adm('sessionEnd', { src: Number(b.dataset.end) }))) ADMIN.go('members'); }));
    $$('[data-rs]').forEach((b) => (b.onclick = async () => { if (await UI.confirm('Code personnel', 'Envoyer un nouveau code temporaire sur le téléphone de service ?')) { if (ok(await adm('accountReset', { cid: b.dataset.rs }))) ADMIN.go('members'); } }));
    $$('[data-st]').forEach((s) => (s.onchange = async () => { if (!s.value) return; const v = await UI.form('Statut du compte', [{ key: 'reason', label: 'Motif' }]); if (v && ok(await adm('accountStatus', { cid: s.dataset.st, status: s.value, reason: v.reason }))) ADMIN.go('members'); }));
    $$('[data-as]').forEach((b) => (b.onclick = async () => {
      const a = r.list.find((x) => x.cid === b.dataset.as);
      const v = await UI.form(`Affectation de ${a.name}`, [{ key: 'section', label: 'Section', type: 'select', value: a.section || '', options: [{ v: '', l: '— Aucune —' }].concat(ADMIN.data.sections.map((s) => ({ v: s.key, l: `${s.key} · ${s.label}` }))) },
        { key: 'role', label: 'Rôle', type: 'select', value: a.role, options: [{ v: 'membre', l: 'Membre' }, { v: 'adjoint', l: 'Responsable adjoint' }, { v: 'responsable', l: 'Responsable' }] }, { key: 'func', label: 'Fonction', value: a.func }]);
      if (v && ok(await adm('assign', { cid: a.cid, ...v }))) ADMIN.go('members');
    }));
    $$('[data-lg]').forEach((b) => (b.onclick = async () => {
      const l = await adm('logins', { cid: b.dataset.lg });
      UI.open(`<h2>Connexions</h2>${(l.list || []).length ? `<table>${l.list.map((x) => `<tr><td class="small">${dt(x.t)}</td><td>${esc(x.computer || '')}</td><td>${x.success ? '<span class="tag ok">OK</span>' : `<span class="tag bad">${esc(x.reason || '')}</span>`}</td><td class="small">${esc(x.name || '')}</td></tr>`).join('')}</table>` : '<div class="empty">—</div>'}<div class="foot"><button class="btn" onclick="UI.close()">Fermer</button></div>`, true);
    }));
  },

  // ---------- Autorisations ----------
  async t_grants() {
    const [r, m] = await Promise.all([adm('grants', {}), adm('members')]);
    if (!ok(r)) return;
    const name = (cid) => ((m.list || []).find((a) => a.cid === cid) || {}).name || cid;
    main().innerHTML = `<div class="head"><div><h2>Autorisations individuelles</h2><div class="muted">Exceptions au grade et à la section : rubrique (sec:XX, tool:xx, iad_sensitive, personnel, discipline), dossier précis ou organisation GMU. Niveau 0 = retrait d'accès.</div></div>
      <span class="sp"></span><button class="btn gold" id="nw">＋ Attribuer</button></div>
      <table><tr><th>Agent</th><th>Portée</th><th>Niveau</th><th>Expiration</th><th>Motif</th><th>Par</th><th></th></tr>${r.list.map((g) => `<tr style="${g.revoked_at ? 'opacity:.5' : ''}"><td>${esc(name(g.citizenid))}</td><td class="mono">${esc(g.scope)}:${esc(g.target)}</td>
        <td>${esc(g.level)}</td><td class="small">${g.expires_at ? dt(g.expires_at) : 'Permanente'}</td><td class="small">${esc(g.reason || '')}</td><td class="small">${esc(g.granted_by || '')} · ${dt(g.t)}</td>
        <td>${g.revoked_at ? `<span class="small">retirée par ${esc(g.revoked_by || '')}</span>` : `<button class="btn sm danger" data-x="${g.id}">Retirer</button>`}</td></tr>`).join('')}</table>`;
    $$('[data-x]').forEach((b) => (b.onclick = async () => { if (ok(await adm('grantRevoke', { id: Number(b.dataset.x) }))) ADMIN.go('grants'); }));
    $('#nw').onclick = async () => {
      const v = await UI.form('Autorisation individuelle', [{ key: 'cid', label: 'Agent', type: 'select', options: (m.list || []).map((a) => ({ v: a.cid, l: `${a.name} · ${a.matricule || ''} · ${a.grade}` })) },
        { key: 'scope', label: 'Portée', type: 'select', options: [{ v: 'rubric', l: 'Rubrique' }, { v: 'dossier', l: 'Dossier' }, { v: 'org', l: 'Organisation GMU' }] }, { key: 'target', label: 'Cible', required: true },
        { key: 'level', label: 'Niveau (0 à 4)', type: 'number', value: 1 }, { key: 'hours', label: 'Durée (heures, 0 = permanente)', type: 'number', value: 0 }, { key: 'reason', label: 'Motif', required: true }], 'Attribuer');
      if (v && ok(await adm('grantAdd', { ...v, level: Number(v.level), hours: Number(v.hours) }))) ADMIN.go('grants');
    };
  },

  // ---------- Ordinateurs ----------
  t_computers() {
    const D = ADMIN.data;
    main().innerHTML = `<div class="head"><div><h2>Ordinateurs</h2><div class="muted">Points d'accès à la base centrale. Les PC posés avec l'éditeur d'admin_menu (rôle « police_pc ») apparaissent aussi.</div></div><span class="sp"></span>
      <button class="btn gold" id="nw">＋ Ordinateur à ma position</button></div><div class="map" id="map" style="height:420px"></div>
      <table style="margin-top:12px"><tr><th>Nom</th><th>Origine</th><th>Position</th><th>Rayon</th><th>Accès</th><th>État</th><th></th></tr>${D.computers.map((c) => `<tr><td><b>${esc(c.name)}</b><div class="muted small">${esc(c.description || '')}</div></td>
        <td>${c.source === 'editor' ? 'Éditeur' : 'Admin'}</td><td class="mono small">${c.x.toFixed(1)}, ${c.y.toFixed(1)}, ${c.z.toFixed(1)}</td><td>${esc(c.radius)} m</td>
        <td class="small">${c.sections.length ? esc(c.sections.join(', ')) : 'Toutes sections'}${c.minLevel ? ` · niveau ≥ ${esc(c.minLevel)}` : ''}${c.requireDuty ? ' · en service' : ''}</td>
        <td>${c.enabled ? '<span class="tag ok">Actif</span>' : '<span class="tag mute">Désactivé</span>'}</td>
        <td><button class="btn sm" data-e="${esc(c.id)}">Modifier</button><button class="btn sm" data-g="${esc(c.id)}">Y aller</button>${c.source === 'admin' ? `<button class="btn sm danger" data-x="${esc(c.id)}">Supprimer</button>` : ''}</td></tr>`).join('')}</table>`;
    const M = drawMap($('#map'), {});
    M.layer(D.computers.map((c) => { const [x, y] = M.g.toPx(c.x, c.y); return `<g data-e="${esc(c.id)}" style="cursor:pointer"><circle cx="${x}" cy="${y}" r="5" fill="${c.enabled ? '#e2c35a' : '#64748b'}" stroke="#0a1222" stroke-width="1.5" vector-effect="non-scaling-stroke"/><title>${esc(c.name)}</title></g>`; }).join(''));
    M.legend('<div><i style="background:#e2c35a;border-radius:50%"></i>Ordinateur actif</div><div><i style="background:#64748b;border-radius:50%"></i>Désactivé</div>');
    const edit = async (c, here) => {
      c = c || { enabled: true, sections: [], radius: 1.6 };
      const v = await UI.form(c.id ? `Ordinateur : ${c.name}` : 'Nouvel ordinateur (position actuelle)', [{ key: 'name', label: 'Nom', value: c.name, required: true }, { key: 'description', label: 'Emplacement / description', value: c.description },
        { key: 'radius', label: 'Rayon d\'interaction (m)', type: 'number', value: c.radius }, { key: 'minLevel', label: 'Niveau de grade minimum (0 = tous)', type: 'number', value: c.minLevel || 0 },
        { key: 'html', type: 'html', html: `<div class="field"><label>Sections autorisées (aucune cochée = toutes)</label><div class="row">${D.sections.map((s) => `<label class="check"><input type="checkbox" data-sec="${esc(s.key)}" ${c.sections.includes(s.key) ? 'checked' : ''}> ${esc(s.key)}</label>`).join('')}</div></div>` },
        { key: 'requireDuty', label: 'Réservé aux agents en service', type: 'check', value: c.requireDuty }, { key: 'enabled', label: 'Ordinateur actif', type: 'check', value: c.enabled },
        ...(c.id && c.source === 'admin' ? [{ key: 'move', label: 'Déplacer à ma position actuelle', type: 'check', value: false }] : [])], 'Enregistrer');
      if (!v) return;
      const secs = ADMIN._secs || [];
      const r = await adm('computerSave', { id: c.id, name: v.name, description: v.description, radius: Number(v.radius), minLevel: Number(v.minLevel), sections: secs, requireDuty: v.requireDuty, enabled: v.enabled,
        here: here || v.move, x: c.x, y: c.y, z: c.z });
      if (ok(r)) ADMIN.reload('computers');
    };
    // Sections cochées : lues juste avant la fermeture du formulaire
    if (!ADMIN._secHook) { ADMIN._secHook = true; document.addEventListener('change', (e) => { if (e.target.dataset && e.target.dataset.sec !== undefined) ADMIN._secs = $$('[data-sec]').filter((x) => x.checked).map((x) => x.dataset.sec); }); }
    const open = (c, here) => { ADMIN._secs = c ? c.sections.slice() : []; edit(c, here); };
    $('#nw').onclick = () => open(null, true);
    $$('[data-e]').forEach((b) => (b.onclick = () => open(D.computers.find((c) => c.id === b.dataset.e))));
    $$('[data-g]').forEach((b) => (b.onclick = () => adm('computerGoto', { id: b.dataset.g })));
    $$('[data-x]').forEach((b) => (b.onclick = async () => { if (await UI.confirm('Supprimer', 'Supprimer cet ordinateur ? Les sessions ouvertes dessus sont fermées.', true)) { if (ok(await adm('computerDelete', { id: b.dataset.x }))) ADMIN.reload('computers'); } }));
  },

  // ---------- Contenus ----------
  t_contents() {
    const D = ADMIN.data;
    const labels = { offenses: 'Infractions et amendes (carnet de PV)', categories: 'Catégories de dossiers par section', registries: 'Registres et formulaires (champs ajoutables)', trainings: 'Formations et certifications',
      xp: 'Règles de progression (XP, niveaux, éligibilité)', minigames: 'Paramètres des mini-jeux', alcohol: 'Seuils d\'alcoolémie', messages: 'Messages automatiques (téléphone)', substances: 'Substances et réactions (NU)',
      tactical: 'Scénarios d\'exercice tactique (SWAT)', operationKinds: 'Types d\'opérations', evidenceTypes: 'Types de preuves', reportKinds: 'Types de rapports', entryKinds: 'Types d\'entrées de dossier', security: 'Sécurité des comptes' };
    main().innerHTML = `<div class="head"><div><h2>Contenus</h2><div class="muted">Chaque réglage est un document JSON. Les valeurs sont vérifiées et journalisées ; « Par défaut » revient à config.lua.</div></div>
      <span class="sp"></span><button class="btn" id="gmu">Réimporter les dossiers GMU d'origine</button></div>
      <div class="grid g2">${Object.keys(labels).map((k) => `<div class="panel"><div class="row"><b>${esc(labels[k])}</b><span style="flex:1"></span><button class="btn sm" data-ed="${k}">Modifier</button><button class="btn sm ghost" data-rs="${k}">Par défaut</button></div>
        <div class="muted small mono" style="margin-top:6px;max-height:60px;overflow:hidden">${esc(JSON.stringify(D.settings[k]).slice(0, 220))}</div></div>`).join('')}</div>`;
    $('#gmu').onclick = async () => { if (ok(await adm('reseedGmu'))) ADMIN.reload('contents'); };
    $$('[data-rs]').forEach((b) => (b.onclick = async () => { if (await UI.confirm('Par défaut', 'Revenir à la valeur de config.lua ?')) { if (ok(await adm('setting', { key: b.dataset.rs, reset: true }))) ADMIN.reload('contents'); } }));
    $$('[data-ed]').forEach((b) => (b.onclick = () => {
      const k = b.dataset.ed;
      const d = UI.open(`<h2>${esc(labels[k])}</h2><textarea id="js" class="mono" style="min-height:420px;font-size:12px" spellcheck="false">${esc(JSON.stringify(D.settings[k], null, 2))}</textarea><div class="err" id="er" style="text-align:left"></div>
        <div class="foot"><button class="btn ghost" id="x">Annuler</button><button class="btn gold" id="y">Enregistrer</button></div>`, true);
      $('#x', d).onclick = () => UI.close();
      $('#y', d).onclick = async () => {
        let v; try { v = JSON.parse($('#js').value); } catch (e) { $('#er').textContent = `JSON invalide : ${e.message}`; return; }
        if (ok(await adm('setting', { key: k, value: v }))) { UI.close(); ADMIN.reload('contents'); }
      };
    }));
  },

  // ---------- Historiques ----------
  async t_logs() {
    main().innerHTML = `<div class="head"><h2>Historiques</h2><span class="sp"></span><input id="q" placeholder="Rechercher" style="width:260px">
      <select id="f" style="width:auto">${opt('all', 'Tout')}${opt('sens', 'Accès sensibles')}${opt('adm', 'Modifications administratives')}${opt('log', 'Connexions')}</select><button class="btn" id="go">Afficher</button></div><div id="lst"></div>`;
    const load = async () => {
      const f = $('#f').value;
      if (f === 'log') {
        const r = await adm('logins', {});
        $('#lst').innerHTML = `<table><tr><th>Date</th><th>Identifiant</th><th>Personnage</th><th>Poste</th><th>Résultat</th></tr>${(r.list || []).map((x) => `<tr><td class="small">${dt(x.t)}</td><td class="mono">${esc(x.login || '')}</td><td>${esc(x.name || '')}</td><td>${esc(x.computer || '')}</td>
          <td>${x.success ? '<span class="tag ok">OK</span>' : `<span class="tag bad">${esc(x.reason || '')}</span>`}</td></tr>`).join('')}</table>`;
        return;
      }
      const r = await adm('audit', { q: $('#q').value, sensitive: f === 'sens', admin: f === 'adm' });
      $('#lst').innerHTML = `<table><tr><th>Date</th><th>Auteur</th><th>Action</th><th>Cible</th><th>Détails</th></tr>${(r.list || []).map((l) => `<tr><td class="small">${dt(l.t)}</td><td>${esc(l.actor_name)}</td><td>${l.sensitive ? '🔒 ' : ''}${esc(l.action)}</td>
        <td class="mono small">${esc(l.ttype || '')} ${esc(l.tid || '')}</td><td class="small">${esc(l.details || '')}</td></tr>`).join('')}</table>`;
    };
    $('#go').onclick = load; $('#f').onchange = load;
    load();
  },

  // ---------- Sauvegardes ----------
  async t_backups() {
    const r = await adm('snapshots');
    main().innerHTML = `<div class="head"><div><h2>Sauvegardes de configuration</h2><div class="muted">Sections, droits des grades, contenus et ordinateurs. Les dossiers, preuves et comptes ne sont jamais touchés.</div></div>
      <span class="sp"></span><button class="btn gold" id="nw">Sauvegarder maintenant</button></div>
      ${(r.list || []).length ? `<table><tr><th>Date</th><th>Libellé</th><th>Auteur</th><th>Taille</th><th></th></tr>${r.list.map((s) => `<tr><td class="small">${dt(s.t)}</td><td>${esc(s.label)}</td><td>${esc(s.author)}</td><td class="small">${Math.round(s.size / 1024)} Ko</td>
        <td><button class="btn sm danger" data-r="${s.id}">Restaurer</button></td></tr>`).join('')}</table>` : '<div class="empty">Aucune sauvegarde.</div>'}`;
    $('#nw').onclick = async () => { const v = await UI.form('Sauvegarde', [{ key: 'label', label: 'Libellé' }]); if (v && ok(await adm('snapshot', v))) ADMIN.go('backups'); };
    $$('[data-r]').forEach((b) => (b.onclick = async () => { if (await UI.confirm('Restaurer', 'Restaurer cette configuration ? L\'état actuel est sauvegardé avant.', true)) { if (ok(await adm('restore', { id: Number(b.dataset.r), confirm: true }))) ADMIN.reload('backups'); } }));
  },
};
