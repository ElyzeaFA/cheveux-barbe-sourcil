/* =====================================================================
   Application « Gestion des sections » (ordinateur)
   · Attribuer : une ou plusieurs sections (grades de section) à un agent.
   · Droits (Commissaire) : quels grades de police peuvent attribuer des sections.
   · Grades des sections (Commissaire) : créer, renommer, supprimer les grades de chaque section.
   Le serveur revérifie tout (hiérarchie, droits) à chaque enregistrement.
   ===================================================================== */
const SA = { tab: 'assign', data: null, cid: null, q: '' };

MODS.secadmin = async (tab) => {
  if (tab) SA.tab = tab;
  const r = await api('secAdmin');
  if (!ok(r)) return;
  SA.data = r;
  if (!r.top && SA.tab !== 'assign') SA.tab = 'assign';
  const tabs = [['assign', '👥 Attribuer des sections']].concat(r.top ? [['rights', '🔑 Qui peut attribuer'], ['grades', '🎗️ Grades des sections']] : []);
  main().innerHTML = `<div class="head"><div><h2>Gestion des sections</h2><div class="muted">${r.top
    ? 'Vous êtes le plus haut grade : vous attribuez des sections à tous les agents et choisissez quels grades peuvent le faire.'
    : 'Votre grade vous autorise à attribuer des sections aux agents de grade inférieur au vôtre.'}</div></div></div>
    <div class="tabs">${tabs.map(([k, l]) => `<button data-sat="${k}" class="${SA.tab === k ? 'on' : ''}">${l}</button>`).join('')}</div><div id="saBody"></div>`;
  $$('[data-sat]').forEach((b) => (b.onclick = () => { SA.tab = b.dataset.sat; MODS.secadmin(); }));
  ({ assign: saAssign, rights: saRights, grades: saGrades })[SA.tab]();
};

const saSec = (key) => (SA.data.sections || []).find((s) => s.key === key) || { key, label: key, color: '#64748b' };
const saGrade = (id) => (SA.data.grades || []).find((g) => g.id === Number(id));

function saAssign() {
  const d = SA.data;
  const q = SA.q.trim().toLowerCase();
  const list = d.agents.filter((a) => !q || `${a.name} ${a.matricule || ''} ${a.grade}`.toLowerCase().includes(q));
  const chips = (a) => Object.entries(a.secGrades).map(([s, gid]) => { const g = saGrade(gid); const sec = saSec(s);
    return `<span class="sg-chip" style="--c:${esc(sec.color)}">${esc(s)}${g ? ` · ${esc(g.name)}` : ''}</span>`; }).join('') || '<span class="muted small">Aucune section</span>';
  $('#saBody').innerHTML = `<div class="split2"><div class="panel">
      <input id="saQ" placeholder="Rechercher un agent (nom, matricule, grade)" value="${esc(SA.q)}" style="margin-bottom:10px">
      <div class="sa-list">${list.map((a) => `<button class="sa-agent ${SA.cid === a.cid ? 'on' : ''} ${a.locked ? 'locked' : ''}" data-cid="${esc(a.cid)}">
        <div><b>${a.online ? '🟢' : '⚫'} ${esc(a.name)}</b> <span class="muted small">${esc(a.matricule || '')}</span><div class="muted small">${esc(a.grade)}${a.section ? ` · affectation ${esc(a.section)}` : ''}</div></div>
        <div class="sa-chips">${chips(a)}</div></button>`).join('') || '<div class="empty">Aucun agent.</div>'}</div></div>
    <div class="panel" id="saEdit">${SA.cid ? '' : '<div class="empty">Choisissez un agent à gauche.</div>'}</div></div>`;
  $('#saQ').oninput = (e) => { SA.q = e.target.value; const pos = e.target.selectionStart; saAssign(); const i = $('#saQ'); i.focus(); i.setSelectionRange(pos, pos); };
  $$('[data-cid]').forEach((b) => (b.onclick = () => { SA.cid = b.dataset.cid; saAssign(); }));
  if (SA.cid) saEdit();
}

function saEdit() {
  const d = SA.data, a = d.agents.find((x) => x.cid === SA.cid);
  if (!a) { SA.cid = null; return; }
  const box = $('#saEdit');
  if (a.locked) {
    box.innerHTML = `<h3 style="margin-top:0">${esc(a.name)}</h3><div class="banner warn">${a.self ? 'Vous ne pouvez pas modifier vos propres sections.' : 'Cet agent a un grade de police égal ou supérieur au vôtre.'}</div>`;
    return;
  }
  box.innerHTML = `<h3 style="margin-top:0">${esc(a.name)} <span class="muted small">${esc(a.grade)} · ${esc(a.matricule || '')}</span></h3>
    <div class="muted small" style="margin-bottom:10px">Cochez une ou plusieurs sections et choisissez le grade dans chacune. « Aucune » retire l'agent de la section.</div>
    <div class="sa-secs">${d.sections.filter((s) => s.enabled).map((s) => { const cur = a.secGrades[s.key] || 0; const gs = d.grades.filter((g) => g.section === s.key);
      return `<div class="sa-sec ${cur ? 'on' : ''}" style="--c:${esc(s.color)}"><div class="sa-sec-h"><span>${esc(s.icon || '🏛️')}</span><b>${esc(s.key)}</b><span class="muted small">${esc(s.label)}</span></div>
        <select data-sec="${esc(s.key)}">${opt(0, '— Aucune —', cur)}${gs.map((g) => opt(g.id, `${g.name}${g.head ? ' (responsable)' : ''} · ${LEVELS[g.access]}`, cur)).join('')}</select></div>`; }).join('')}</div>
    <div class="foot" style="margin-top:12px"><button class="btn gold" id="saSave">Enregistrer les sections</button></div>`;
  $$('[data-sec]').forEach((s) => (s.onchange = () => s.closest('.sa-sec').classList.toggle('on', Number(s.value) > 0)));
  $('#saSave').onclick = async () => {
    const grades = {};
    $$('[data-sec]').forEach((s) => { grades[s.dataset.sec] = Number(s.value) || 0; });
    if (ok(await api('secAssignMany', { cid: a.cid, grades }))) MODS.secadmin('assign');
  };
}

function saRights() {
  const d = SA.data;
  $('#saBody').innerHTML = `<div class="panel gold"><h3 style="margin-top:0">Grades autorisés à attribuer des sections</h3>
    <div class="muted small" style="margin-bottom:10px">Un grade coché peut attribuer des sections, depuis l'ordinateur, aux agents de grade de police inférieur au sien.
      Le plus haut grade (vous) et la direction (accès global) l'ont toujours.</div>
    <table><tr><th>Niveau</th><th>Grade de police</th><th>Attribuer des sections</th></tr>${d.rights.map((g) => `<tr>
      <td class="mono">${g.level}</td><td><b>${esc(g.name)}</b></td>
      <td>${g.top ? '<span class="tag ok">Toujours (plus haut grade)</span>' : g.global ? '<span class="tag ok">Toujours (direction)</span>'
        : `<label class="switch"><input type="checkbox" data-right="${g.id}" ${g.on ? 'checked' : ''}><span></span></label>`}</td></tr>`).join('')}</table></div>`;
  $$('[data-right]').forEach((c) => (c.onchange = async () => {
    const r = await api('secRight', { gradeId: Number(c.dataset.right), on: c.checked });
    if (!ok(r)) c.checked = !c.checked;
  }));
}

function saGrades() {
  const d = SA.data;
  $('#saBody').innerHTML = d.sections.filter((s) => s.enabled).map((s) => { const list = d.grades.filter((g) => g.section === s.key); return `<div class="panel" style="margin-bottom:12px">
    <div class="row" style="align-items:center"><h3 style="margin:0"><i class="dot" style="display:inline-block;width:10px;height:10px;border-radius:50%;background:${esc(s.color)}"></i> ${esc(s.key)} · ${esc(s.label)}</h3>
      <span class="sp"></span><button class="btn sm" data-gnew="${esc(s.key)}">＋ Grade</button></div>
    ${list.length ? `<table><tr><th>Rang</th><th>Grade</th><th>Accès</th><th></th></tr>${list.map((g) => `<tr><td class="mono">${g.rank}</td><td><b>${esc(g.name)}</b> ${g.head ? '<span class="tag ok">responsable</span>' : ''}</td>
      <td>${esc(LEVELS[g.access])}</td><td><button class="btn sm" data-ged="${g.id}">Modifier</button><button class="btn sm danger" data-gdel="${g.id}">Supprimer</button></td></tr>`).join('')}</table>` : '<div class="empty">Aucun grade.</div>'}</div>`; }).join('');
  const edit = async (g, sec) => {
    g = g || { section: sec, rank: d.grades.filter((x) => x.section === sec).reduce((m, x) => Math.max(m, x.rank), 0) + 1, access: 2, head: false };
    const v = await UI.form(g.id ? `Grade de section · ${g.section}` : `Nouveau grade · ${g.section}`, [
      { key: 'name', label: 'Nom', value: g.name, required: true }, { key: 'rank', label: 'Rang dans la section (1 = le plus bas)', type: 'number', value: g.rank },
      { key: 'access', label: 'Accès à la section', type: 'select', value: g.access, options: [1, 2, 3].map((i) => ({ v: i, l: LEVELS[i] })) },
      { key: 'head', label: 'Responsable de la section', type: 'check', value: g.head }], 'Enregistrer');
    if (v && ok(await api('secGradeSave', { id: g.id, section: g.section, name: v.name, rank: Number(v.rank), access: Number(v.access), head: v.head }))) MODS.secadmin('grades');
  };
  $$('[data-gnew]').forEach((b) => (b.onclick = () => edit(null, b.dataset.gnew)));
  $$('[data-ged]').forEach((b) => (b.onclick = () => edit(saGrade(b.dataset.ged))));
  $$('[data-gdel]').forEach((b) => (b.onclick = async () => { if (await UI.confirm('Supprimer', 'Supprimer ce grade de section ?', true)) { if (ok(await api('secGradeDelete', { id: Number(b.dataset.gdel) }))) MODS.secadmin('grades'); } }));
}
