/* =====================================================================
   Applications du bureau : Mes sections (dossier), Unité cynophile (K9)
   ===================================================================== */
MODS.sections = async () => {
  const me = S.me;
  const list = (S.cfg.sections || []).filter((s) => s.enabled && (me.sections[s.key] || 0) >= 1);
  main().innerHTML = `<div class="head"><div><h2>Mes sections</h2><div class="muted">Les sections auxquelles vous avez accès : votre affectation principale et vos grades de section.</div></div></div>
    ${list.length ? `<div class="folder">${list.map((s) => { const g = (me.secGrades || {})[s.key]; return `<button class="ftile" data-s="${esc(s.key)}" style="--c:${esc(s.color)}">
      <span class="fi">${s.icon || '🏛️'}</span><b>${esc(s.key)}</b><span class="fl">${esc(s.label)}</span>
      <span class="fg">${g ? esc(g.name) : me.section === s.key ? 'Affectation principale' : 'Autorisation'} · ${esc(LEVELS[me.sections[s.key]] || '')}</span></button>`; }).join('')}</div>`
      : '<div class="empty">Aucune section : un responsable ou la direction peut vous attribuer un grade de section.</div>'}`;
  $$('[data-s]').forEach((b) => (b.ondblclick = b.onclick = () => OS.go('section', b.dataset.s)));
};

MODS.k9 = async () => {
  const r = await api('k9Unit');
  if (!ok(r)) return;
  const status = (d) => (d.injured ? `<span class="tag bad">Blessé · ${d.injured} min</span>` : d.active ? '<span class="tag ok">En service</span>' : '<span class="tag mute">Au chenil</span>');
  main().innerHTML = `<div class="head"><div><h2>🐕 Unité cynophile</h2><div class="muted">Chiens de la police, maîtres-chiens formés et centres cynophiles. Un agent choisit son chien auprès du PNJ d'un centre,
      une fois sa formation « Maître-chien (K-9) » validée (Formations).</div></div></div>
    <div class="grid g3" style="margin-bottom:12px">
      <div class="panel stat"><span class="muted small">Chiens de la police</span><b>${r.dogs.length}</b></div>
      <div class="panel stat"><span class="muted small">Maîtres-chiens formés</span><b>${r.trained.length}</b></div>
      <div class="panel stat"><span class="muted small">Centres cynophiles</span><b>${r.centers.length}</b></div></div>
    <div class="grid g2"><div class="panel gold"><h3 style="margin-top:0">Chiens</h3>${r.dogs.length ? `<table><tr><th>Chien</th><th>Maître-chien</th><th>Niveau</th><th>État</th></tr>${r.dogs.map((d) => `<tr>
        <td><b>${esc(d.name)}</b>${d.mine ? ' <span class="tag ok">le mien</span>' : ''}<br><span class="muted small">${esc(d.breed)}${d.specialty ? ` · ${esc(d.specialty)}` : ''}</span></td>
        <td>${esc(d.handler)}<br><span class="muted small">${esc(d.grade || '')} ${esc(d.matricule || '')}</span></td><td class="mono">${d.level}</td><td>${status(d)}</td></tr>`).join('')}</table>` : '<div class="empty">Aucun chien.</div>'}</div>
      <div><div class="panel"><h3 style="margin-top:0">Maîtres-chiens formés</h3>${r.trained.length ? `<table>${r.trained.map((a) => `<tr><td>${esc(a.name)} <span class="muted small">${esc(a.matricule || '')}</span></td>
          <td>${esc(a.grade)}</td><td>${a.hasDog ? '<span class="tag ok">Chien attribué</span>' : '<span class="tag warn">Sans chien</span>'}</td></tr>`).join('')}</table>` : '<div class="empty">Aucun agent formé.</div>'}</div>
        <div class="panel" style="margin-top:12px"><h3 style="margin-top:0">Centres cynophiles</h3>${r.centers.length ? r.centers.map((c, i) => `<div class="row" style="align-items:center;margin-bottom:6px">
          <span>📍 ${esc(c.name)}</span><span class="sp"></span><button class="btn sm" data-gps="${i}">GPS</button></div>`).join('') : '<div class="empty">Aucun centre : le staff en pose un avec /k9_pnj.</div>'}</div></div></div>`;
  $$('[data-gps]').forEach((b) => (b.onclick = async () => { const c = r.centers[Number(b.dataset.gps)]; ok(await api('k9Gps', { x: c.x, y: c.y })); }));
};
