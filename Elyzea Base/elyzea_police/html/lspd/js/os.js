/* =====================================================================
   LSPD-OS · connexion, verrouillage, bureau, navigation, inactivité
   ===================================================================== */
const SEAL = `<svg class="seal" viewBox="0 0 100 100" aria-hidden="true">
  <defs><linearGradient id="sg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#f2dc8c"/><stop offset=".5" stop-color="#c9a227"/><stop offset="1" stop-color="#8a6d12"/></linearGradient></defs>
  <polygon points="50,3 59,30 88,22 70,46 94,62 64,64 66,94 50,74 34,94 36,64 6,62 30,46 12,22 41,30" fill="url(#sg)" stroke="#5a4708" stroke-width="1.2"/>
  <circle cx="50" cy="50" r="19" fill="#0f1a2f" stroke="#e2c35a" stroke-width="1.5"/>
  <text x="50" y="54" text-anchor="middle" font-family="Cinzel, serif" font-size="11" font-weight="700" fill="#ece8df" letter-spacing="1">LSPD</text></svg>`;

const OS = {
  idle: { last: Date.now(), pinged: Date.now(), timer: null },

  show(d) {
    S.admin = false;
    S.computer = d.computer || '';
    $('#os').classList.remove('hidden');
    if (d.screen === 'locked') return OS.lock(true, d);
    OS.login(d);
  },
  hide() { $('#os').classList.add('hidden'); UI.close(); OS.stopIdle(); },
  close() { OS.stopIdle(); post('close'); $('#os').classList.add('hidden'); UI.close(); },

  // ---------- Identification ----------
  login(d, err) {
    S.me = null;
    OS.stopIdle();
    $('#screen').innerHTML = `<div class="login">${SEAL}
      <div style="text-align:center"><h1>LOS SANTOS POLICE DEPARTMENT</h1><div class="sub">Système d'information · Elyzea</div></div>
      <div class="card">
        <div class="who">Poste : <b>${esc(S.computer)}</b>${d && d.name ? ` · ${esc(d.name)}` : ''}</div>
        <div class="field"><label>Identifiant</label><input id="lg" placeholder="LSPD-0000" autocomplete="off" spellcheck="false"></div>
        <div class="field"><label>Code personnel</label><input id="pw" type="password" autocomplete="off"></div>
        <div class="err" id="er">${esc(err || '')}</div>
        <button class="btn gold" id="go">Se connecter</button>
        <button class="btn ghost" id="qt">Quitter le poste</button>
      </div>
      <div class="foot">Accès réservé aux agents habilités · Toute connexion est journalisée</div></div>`;
    const go = async () => {
      const r = await api('login', { login: $('#lg').value.trim(), code: $('#pw').value });
      if (r.error) { $('#er').textContent = r.error; $('#pw').value = ''; return; }
      OS.enter(r);
    };
    $('#go').onclick = go;
    $('#pw').onkeydown = (e) => { if (e.key === 'Enter') go(); };
    $('#lg').onkeydown = (e) => { if (e.key === 'Enter') $('#pw').focus(); };
    $('#qt').onclick = () => OS.close();
    $('#lg').focus();
  },

  lock(fromOpen, d) {
    OS.stopIdle();
    if (!fromOpen) api('lock');
    const name = (S.me && S.me.name) || (d && d.name) || '';
    $('#screen').innerHTML = `<div class="login">${SEAL}
      <div style="text-align:center"><h1>SESSION VERROUILLÉE</h1><div class="sub">${esc(name)}${d && d.login ? ` · ${esc(d.login)}` : ''}</div></div>
      <div class="card"><div class="who">Poste : <b>${esc(S.computer)}</b></div>
        <div class="field"><label>Code personnel</label><input id="pw" type="password" autocomplete="off"></div>
        <div class="err" id="er"></div>
        <button class="btn gold" id="go">Déverrouiller</button>
        <button class="btn ghost" id="out">Fermer la session</button></div>
      <div class="foot">Verrouillage automatique après inactivité</div></div>`;
    const go = async () => {
      const r = await api('unlock', { code: $('#pw').value });
      if (r.error) { $('#er').textContent = r.error; $('#pw').value = ''; return; }
      OS.enter(r, true);
    };
    $('#go').onclick = go;
    $('#pw').onkeydown = (e) => { if (e.key === 'Enter') go(); };
    $('#out').onclick = async () => { await api('logout'); S.me = null; OS.login({}); };
    $('#pw').focus();
  },

  ended(reason) {
    S.me = null;
    if (!$('#os').classList.contains('hidden') && !S.admin) OS.login({}, reason || 'Session fermée.');
  },

  // ---------- Bureau ----------
  enter(r, keepView) {
    S.me = r.me; S.cfg = r.cfg || S.cfg;
    rosterCache = null;
    OS.desktop();
    OS.startIdle();
    if (r.mustChange) return MODS.account({ force: true });
    OS.go(keepView && S.view ? S.view : 'home', keepView ? S.arg : null);
  },

  async refresh() {
    if (!S.me) return;
    const r = await api('home');
    if (r.me) { S.me = r.me; OS.desktop(); OS.go(S.view || 'home', S.arg); toast('Vos droits ont été mis à jour.'); }
  },

  desktop() {
    const me = S.me;
    const t = me.tools || {};
    const nav = [];
    const item = (v, icon, label, extra) => nav.push(`<a data-v="${v}" ${extra || ''}><span>${icon}</span>${esc(label)}</a>`);
    nav.push('<div class="grp">Général</div>');
    item('home', '🏠', 'Accueil');
    if (t.citizens >= 1) item('citizens', '🪪', 'Base citoyenne');
    if (t.vehicles >= 1) item('vehicles', '🚗', 'Base véhicules');
    item('dossiers', '🗂️', 'Dossiers');
    if (t.evidence >= 1 || (me.sections.FSU || 0) >= 1) item('evidence', '🧷', 'Preuves');
    if (t.reports >= 1) item('reports', '📝', 'Rapports');
    if (t.dispatch >= 1) item('dispatch', '📡', 'Dispatch');
    nav.push('<div class="grp">Sections</div>');
    for (const s of S.cfg.sections || []) {
      if (s.enabled && (me.sections[s.key] || 0) >= 1) nav.push(`<a data-v="section" data-a="${esc(s.key)}"><i class="dot" style="background:${esc(s.color)}"></i>${esc(s.key)} · ${esc(s.label)}</a>`);
    }
    nav.push('<div class="grp">Personnel</div>');
    item('agents', '👮', 'Effectifs');
    item('trainings', '🎓', 'Formations');
    item('photos', '📷', 'Pellicule');
    item('account', '🔐', 'Mon compte');
    if (me.caps.audit || me.caps.global) item('audit', '📜', 'Journaux d\'accès');
    $('#screen').innerHTML = `<div class="desk">
      <div class="top"><div class="brand">${SEAL.replace('class="seal"', '')}<div>LSPD<small>Système d'information</small></div></div>
        <span class="pc">🖥 ${esc(S.computer)}</span><span class="sp"></span>
        <span class="chip">${esc(me.name)} · <b>${esc(me.grade)}</b> · ${esc(me.matricule || '')}${me.section ? ` · ${esc(me.section)}` : ''}</span>
        <span class="clock" id="clock"></span>
        <button class="ib" id="lk" title="Verrouiller">🔒</button><button class="ib" id="lo" title="Se déconnecter">⏻</button><button class="ib" id="cl" title="Quitter le poste (session verrouillée)">✕</button></div>
      <nav class="nav" id="nav">${nav.join('')}</nav><main id="main"></main></div>`;
    $$('#nav a').forEach((a) => (a.onclick = () => OS.go(a.dataset.v, a.dataset.a || null)));
    $('#lk').onclick = () => OS.lock(false);
    $('#lo').onclick = async () => { await api('logout'); S.me = null; OS.login({}); };
    $('#cl').onclick = () => OS.close();
    OS.tick();
  },

  badge() {
    const a = $('#nav a[data-v="home"]');
    if (!a) return;
    let b = a.querySelector('.badge');
    if (!b) { b = document.createElement('span'); b.className = 'badge'; a.appendChild(b); }
    b.textContent = S.notifs || '';
    if (!S.notifs) b.remove();
  },

  tick() {
    const c = $('#clock');
    if (!c) return;
    const d = new Date();
    c.textContent = `${pad(d.getDate())}/${pad(d.getMonth() + 1)} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
  },

  async go(view, arg) {
    if (!S.me) return;
    S.view = view; S.arg = arg;
    $$('#nav a').forEach((a) => a.classList.toggle('on', a.dataset.v === view && (view !== 'section' || a.dataset.a === arg)));
    const main = $('#main');
    if (!main) return;
    main.innerHTML = '<div class="empty">Chargement…</div>';
    main.scrollTop = 0;
    const f = MODS[view];
    if (!f) { main.innerHTML = '<div class="empty">Module indisponible.</div>'; return; }
    try { await f(arg); } catch (e) { main.innerHTML = `<div class="empty">Erreur d'affichage : ${esc(e.message)}</div>`; }
  },

  // ---------- Inactivité ----------
  startIdle() {
    OS.stopIdle();
    OS.idle.last = Date.now();
    const act = () => { OS.idle.last = Date.now(); };
    OS.idle.act = act;
    document.addEventListener('mousemove', act);
    document.addEventListener('keydown', act);
    OS.idle.timer = setInterval(() => {
      OS.tick();
      if (!S.me) return;
      const idleMin = (Date.now() - OS.idle.last) / 60000;
      if (idleMin >= (S.cfg.idleLock || 5)) return OS.lock(false);
      if (OS.idle.last > OS.idle.pinged && Date.now() - OS.idle.pinged > 60000) { OS.idle.pinged = Date.now(); api('ping'); }
    }, 5000);
  },
  stopIdle() {
    if (OS.idle.timer) clearInterval(OS.idle.timer);
    OS.idle.timer = null;
    if (OS.idle.act) { document.removeEventListener('mousemove', OS.idle.act); document.removeEventListener('keydown', OS.idle.act); }
  },
};
const main = () => $('#main');
