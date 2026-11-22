/* =====================================================================
   Accueil, mon compte, journaux d'accès
   ===================================================================== */
function link(l) {
  if (!l) return null;
  const [k, id] = String(l).split(':');
  if (k === 'dossier') return () => OS.go('dossier', Number(id));
  if (k === 'evidence') return () => OS.go('evidenceOne', Number(id));
  if (k === 'operation') return () => OS.go('operation', Number(id));
  if (k === 'photo') return () => OS.go('photos');
  return null;
}

MODS.home = async () => {
  const r = await api('home');
  if (!ok(r)) return;
  S.me = r.me;
  S.notifs = 0; OS.badge();
  const lv = S.cfg.xpLevels || [0];
  const cur = lv[r.xpLevel - 1] || 0; const next = lv[r.xpLevel] || cur;
  const pct = next > cur ? Math.min(100, Math.round(((r.xp - cur) / (next - cur)) * 100)) : 100;
  const me = r.me;
  main().innerHTML = `
    <div class="head"><div><h2>Bonjour, ${esc(me.name)}</h2><div class="muted">${esc(me.grade)} · ${esc(me.matricule || '')} · ${me.section ? esc(secName(me.section)) : 'Sans affectation'}${me.func ? ` · ${esc(me.func)}` : ''}</div></div>
      <span class="sp"></span><span class="muted small">Dernière connexion : ${esc(r.lastLogin || '—')}</span></div>
    <div class="grid g4">
      <div class="panel gold stat"><span class="muted small">Mes dossiers ouverts</span><b>${r.mine}</b></div>
      <div class="panel stat"><span class="muted small">Dossiers partagés avec moi</span><b>${r.shared.length}</b></div>
      <div class="panel stat"><span class="muted small">Alertes en cours</span><b>${r.alerts}</b></div>
      <div class="panel stat"><span class="muted small">Expérience · niveau ${r.xpLevel}</span><b>${r.xp} XP</b><div class="xp"><i style="width:${pct}%"></i></div></div>
    </div>
    ${r.pendingAnalyses ? `<div class="banner warn" style="margin-top:12px">🔬 ${r.pendingAnalyses} analyse(s) en attente au laboratoire. <button class="btn sm" id="goAn">Ouvrir</button></div>` : ''}
    <div class="grid g2" style="margin-top:12px">
      <div class="panel"><div class="row"><h3 style="margin:0">Notifications</h3><span class="sp" style="flex:1"></span><button class="btn sm ghost" id="rdAll">Tout marquer lu</button></div>
        <div id="nt" style="margin-top:8px">${r.notifs.length ? r.notifs.map((n) => `<div class="entry" data-l="${esc(n.link || '')}" data-id="${n.id}" style="${n.is_read ? 'opacity:.6' : ''};cursor:${n.link ? 'pointer' : 'default'}">
          <div class="m"><span>${dt(n.t)}</span><span class="tag mute">${esc(n.kind)}</span></div><div class="pre">${esc(n.body)}</div></div>`).join('') : '<div class="empty">Aucune notification.</div>'}</div></div>
      <div class="panel"><h3 style="margin-top:0">Partagés avec moi</h3>${r.shared.length ? `<table>${r.shared.map((d) => `<tr class="click" data-d="${d.id}"><td class="mono">${esc(d.ref)}</td><td>${esc(d.title)}</td><td>${clsTag(d.classification)}</td><td class="muted small">${esc(DLEVELS[d.level])}</td></tr>`).join('')}</table>` : '<div class="empty">Aucun partage.</div>'}
        <h3>Mes accès</h3><table>${Object.entries(me.sections).map(([k, v]) => `<tr><td><i class="dot" style="display:inline-block;width:8px;height:8px;border-radius:50%;background:${esc(secColor(k))}"></i> ${esc(k)}</td><td>${esc(LEVELS[v])}</td></tr>`).join('')}</table></div>
    </div>`;
  $$('#nt [data-id]').forEach((el) => (el.onclick = () => { api('notifRead', { id: Number(el.dataset.id) }); const f = link(el.dataset.l); if (f) f(); }));
  $('#rdAll').onclick = async () => { await api('notifRead', { all: true }); MODS.home(); };
  $$('[data-d]').forEach((el) => (el.onclick = () => OS.go('dossier', Number(el.dataset.d))));
  if ($('#goAn')) $('#goAn').onclick = () => OS.go('analyses');
};

MODS.account = async (arg) => {
  const force = arg && arg.force;
  const r = await api('myLogins');
  main().innerHTML = `<div class="head"><h2>Mon compte informatique</h2></div>
    ${force ? '<div class="banner warn">Première connexion ou code réinitialisé : choisissez votre code personnel pour continuer.</div>' : ''}
    <div class="grid g2"><div class="panel gold"><h3 style="margin-top:0">Changer mon code personnel</h3><div class="form" style="display:grid;gap:10px">
      <div class="field"><label>Code actuel</label><input id="o" type="password"></div>
      <div class="field"><label>Nouveau code (4 à 12 lettres ou chiffres)</label><input id="n1" type="password"></div>
      <div class="field"><label>Confirmer</label><input id="n2" type="password"></div>
      <button class="btn gold" id="sv">Enregistrer</button></div></div>
      <div class="panel"><h3 style="margin-top:0">Mes dernières connexions</h3>${(r.list || []).length ? `<table>${r.list.map((l) => `<tr><td>${dt(l.t)}</td><td>${esc(l.computer)}</td><td>${l.success ? '<span class="tag ok">OK</span>' : `<span class="tag bad">${esc(l.reason || 'refusée')}</span>`}</td></tr>`).join('')}</table>` : '<div class="empty">—</div>'}</div></div>`;
  $('#sv').onclick = async () => {
    if ($('#n1').value !== $('#n2').value) return toast('Les deux codes sont différents.', 'err');
    const x = await api('changeCode', { old: $('#o').value, new: $('#n1').value });
    if (ok(x) && force) { OS.desktop(); OS.go('home'); }
  };
  if (force) $$('#nav a').forEach((a) => (a.onclick = () => toast('Changez d\'abord votre code personnel.', 'err')));
};

MODS.audit = async () => {
  main().innerHTML = `<div class="head"><h2>Journaux d'accès</h2><span class="sp"></span><input id="q" placeholder="Rechercher (action, agent, détail, identifiant)" style="width:320px">
    <label class="check"><input type="checkbox" id="sens" checked> Sensibles seulement</label><button class="btn" id="go">Filtrer</button></div><div id="lst"></div>`;
  const load = async () => {
    const r = await api('audit', { q: $('#q').value, sensitive: $('#sens').checked });
    if (!ok(r)) return;
    $('#lst').innerHTML = r.list.length ? `<table><tr><th>Date</th><th>Agent</th><th>Action</th><th>Cible</th><th>Détails</th></tr>${r.list.map((l) => `<tr><td class="small">${dt(l.t)}</td><td>${esc(l.actor_name)}</td>
      <td>${l.sensitive ? '🔒 ' : ''}${esc(l.action)}</td><td class="mono small">${esc(l.ttype || '')} ${esc(l.tid || '')}</td><td class="small">${esc(l.details || '')}</td></tr>`).join('')}</table>` : '<div class="empty">Aucune entrée.</div>';
  };
  $('#go').onclick = load;
  load();
};
