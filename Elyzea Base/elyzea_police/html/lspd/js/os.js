/* =====================================================================
   LSPD-OS · le poste informatique de la police, comme un vrai PC :
   démarrage, écran de connexion, bureau (icônes, fond), fenêtres
   (déplacer, agrandir, réduire, fermer), barre des tâches, menu Démarrer,
   notifications, verrouillage et inactivité.
   Tout ce qui s'affiche vient du serveur, qui revérifie les droits à chaque requête.
   ===================================================================== */
const SEAL = `<svg class="seal" viewBox="0 0 100 100" aria-hidden="true">
  <defs><linearGradient id="sg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#f2dc8c"/><stop offset=".5" stop-color="#c9a227"/><stop offset="1" stop-color="#8a6d12"/></linearGradient></defs>
  <polygon points="50,3 59,30 88,22 70,46 94,62 64,64 66,94 50,74 34,94 36,64 6,62 30,46 12,22 41,30" fill="url(#sg)" stroke="#5a4708" stroke-width="1.2"/>
  <circle cx="50" cy="50" r="19" fill="#0f1a2f" stroke="#e2c35a" stroke-width="1.5"/>
  <text x="50" y="54" text-anchor="middle" font-family="Cinzel, serif" font-size="11" font-weight="700" fill="#ece8df" letter-spacing="1">LSPD</text></svg>`;
const DAYS = ['dimanche', 'lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi'];
const MONTHS = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];

const OS = {
  idle: { last: Date.now(), pinged: Date.now(), timer: null },
  win: { min: false, max: false, x: null, y: null },
  lastBoot: 0,

  show(d) {
    S.admin = false;
    S.computer = d.computer || '';
    $('#os').classList.remove('hidden', 'suspended');
    const go = () => (d.screen === 'locked' ? OS.lock(true, d) : OS.login(d));
    // Démarrage complet si le poste était éteint depuis plus de 2 minutes, sinon sortie de veille
    if (Date.now() - OS.lastBoot > 120000) { OS.lastBoot = Date.now(); return OS.boot(d, go); }
    go();
  },
  hide() { $('#os').classList.add('hidden'); UI.close(); OS.stopIdle(); OS.startMenu(false); },
  close() { OS.stopIdle(); post('close'); $('#os').classList.add('hidden'); UI.close(); OS.startMenu(false); },
  // MDT de la police ouvert depuis le bureau : l'ordinateur passe en veille, puis revient tel quel
  suspend(on) {
    $('#os').classList.toggle('suspended', !!on);
    if (on && document.activeElement) document.activeElement.blur();
  },

  // ---------- Démarrage ----------
  boot(d, done) {
    const lines = ['LSPD-OS BIOS v4.12 · Los Santos Police Department', 'Processeur ........................ OK', 'Mémoire 32768 Mo .................. OK',
      'Disque chiffré AES-256 ............ OK', `Poste : ${d.computer || 'inconnu'}`, 'Réseau sécurisé MDT ............... connecté', 'Chargement de LSPD-OS…'];
    $('#screen').innerHTML = `<div class="boot" id="boot"><div class="bios" id="bios"></div></div>`;
    let i = 0, finished = false;
    const end = () => { if (finished) return; finished = true; clearInterval(t); document.removeEventListener('keydown', end); done(); };
    const t = setInterval(() => {
      if (i < lines.length) { $('#bios').insertAdjacentHTML('beforeend', `<div>${esc(lines[i])}</div>`); i++; return; }
      clearInterval(t);
      $('#boot').innerHTML = `<div class="splash">${SEAL}<div class="splash-t">LSPD<span>OS</span></div><div class="bar"><i></i></div><div class="muted small">Démarrage sécurisé</div></div>`;
      setTimeout(end, 750);
    }, 95);
    $('#boot').onclick = end;
    document.addEventListener('keydown', end, { once: true });
  },

  // ---------- Identification ----------
  login(d, err) {
    S.me = null;
    OS.stopIdle();
    $('#screen').innerHTML = `<div class="lockscreen"><div class="wall"></div>
      <div class="ls-clock"><b id="lsTime"></b><span id="lsDate"></span></div>
      <div class="ls-card">
        <div class="avatar">${SEAL}</div><h1>LSPD-OS</h1><div class="sub">Système d'information de la police</div>
        <div class="who">Poste : <b>${esc(S.computer)}</b>${d && d.name ? ` · ${esc(d.name)}` : ''}</div>
        <div class="field"><label>Identifiant</label><input id="lg" placeholder="LSPD-0000" autocomplete="off" spellcheck="false"></div>
        <div class="field"><label>Code personnel</label><input id="pw" type="password" autocomplete="off"></div>
        <div class="err" id="er">${esc(err || '')}</div>
        <button class="btn gold" id="go">Se connecter</button></div>
      <div class="ls-foot"><span>Accès réservé aux agents habilités · Toute connexion est journalisée</span><button class="power" id="qt" title="Quitter le poste">⏻</button></div></div>`;
    OS.lsClock();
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
    OS.startMenu(false);
    if (!fromOpen) api('lock');
    const name = (S.me && S.me.name) || (d && d.name) || '';
    $('#screen').innerHTML = `<div class="lockscreen"><div class="wall"></div>
      <div class="ls-clock"><b id="lsTime"></b><span id="lsDate"></span></div>
      <div class="ls-card"><div class="avatar">${SEAL}</div><h1>${esc(name || 'Session verrouillée')}</h1>
        <div class="sub">Session verrouillée${d && d.login ? ` · ${esc(d.login)}` : ''}</div><div class="who">Poste : <b>${esc(S.computer)}</b></div>
        <div class="field"><label>Code personnel</label><input id="pw" type="password" autocomplete="off"></div>
        <div class="err" id="er"></div>
        <button class="btn gold" id="go">Déverrouiller</button><button class="btn ghost" id="out">Changer d'utilisateur</button></div>
      <div class="ls-foot"><span>Verrouillage automatique après inactivité</span><button class="power" id="qt" title="Quitter le poste">⏻</button></div></div>`;
    OS.lsClock();
    const go = async () => {
      const r = await api('unlock', { code: $('#pw').value });
      if (r.error) { $('#er').textContent = r.error; $('#pw').value = ''; return; }
      OS.enter(r, true);
    };
    $('#go').onclick = go;
    $('#pw').onkeydown = (e) => { if (e.key === 'Enter') go(); };
    $('#out').onclick = async () => { await api('logout'); S.me = null; OS.login({}); };
    $('#qt').onclick = () => OS.close();
    $('#pw').focus();
  },
  lsClock() {
    const d = new Date();
    const t = $('#lsTime'), dd = $('#lsDate');
    if (t) t.textContent = `${pad(d.getHours())}:${pad(d.getMinutes())}`;
    if (dd) dd.textContent = `${DAYS[d.getDay()]} ${d.getDate()} ${MONTHS[d.getMonth()]}`;
  },

  ended(reason) {
    S.me = null;
    if (!$('#os').classList.contains('hidden') && !S.admin) OS.login({}, reason || 'Session fermée.');
  },

  // ---------- Bureau ----------
  enter(r, keepView) {
    S.me = r.me; S.cfg = r.cfg || S.cfg;
    S.mustChange = !!r.mustChange;
    rosterCache = null;
    OS.desktop();
    OS.startIdle();
    if (r.mustChange) return OS.go('account', { force: true });
    if (keepView && S.view) OS.go(S.view, S.arg);
  },

  async refresh() {
    if (!S.me) return;
    const r = await api('home');
    if (r.me) { S.me = r.me; const v = S.view, a = S.arg, open = !$('#win').classList.contains('hidden'); OS.desktop(); if (open && v) OS.go(v, a); toast('Vos droits ont été mis à jour.'); }
  },

  // Applications visibles selon les droits (le serveur revérifie tout)
  apps() {
    const me = S.me, t = me.tools || {}, list = [];
    const add = (id, icon, label, group, extra) => list.push({ id, icon, label, group, ...(extra || {}) });
    add('home', '🏠', 'Accueil', 'Général');
    if (t.citizens >= 1) add('citizens', '🪪', 'Base citoyenne', 'Général');
    if (t.vehicles >= 1) add('vehicles', '🚗', 'Base véhicules', 'Général');
    add('dossiers', '🗂️', 'Dossiers', 'Général');
    if (t.evidence >= 1 || (me.sections.FSU || 0) >= 1) add('evidence', '🧷', 'Preuves', 'Général');
    if (t.reports >= 1) add('reports', '📝', 'Rapports', 'Général');
    if (t.dispatch >= 1) add('dispatch', '📡', 'Dispatch', 'Général');
    add('mdt', '📟', 'MDT Police', 'Police', { hint: 'Rapports, recherchés, carte, direction, finances' });
    add('k9', '🐕', 'Unité cynophile', 'Police');
    if (me.secManage) add('secadmin', '🏛️', 'Gestion des sections', 'Police', { hint: me.secTop ? 'Attribuer, droits des grades, grades des sections' : 'Attribuer des sections aux agents' });
    add('sections', '📁', 'Mes sections', 'Sections');
    for (const s of S.cfg.sections || []) {
      if (s.enabled && (me.sections[s.key] || 0) >= 1) add('section', s.icon || '🏛️', `${s.key} · ${s.label}`, 'Sections', { arg: s.key, color: s.color, short: s.key, inStart: true });
    }
    add('agents', '👮', 'Effectifs', 'Personnel');
    add('trainings', '🎓', 'Formations', 'Personnel');
    add('photos', '📷', 'Pellicule', 'Personnel');
    add('account', '🔐', 'Mon compte', 'Personnel');
    if (me.caps.audit || me.caps.global) add('audit', '📜', 'Journaux d\'accès', 'Personnel');
    return list;
  },
  appTitle(view, arg) {
    const a = OS.apps().find((x) => x.id === view && (view !== 'section' || x.arg === arg));
    if (a) return a;
    const extra = { agent: ['👤', 'Fiche agent'], dossier: ['🗂️', 'Dossier'], citizen: ['🪪', 'Fiche citoyenne'], vehicle: ['🚗', 'Fiche véhicule'], orgs: ['🕸️', 'Organisations'],
      gmap: ['🗺️', 'Carte des territoires'], analyses: ['🔬', 'Laboratoire'], operations: ['📌', 'Opérations'], registry: ['📋', 'Registre'], org: ['🕸️', 'Organisation'] }[view];
    return extra ? { icon: extra[0], label: extra[1] } : { icon: '🗔', label: 'Application' };
  },

  desktop() {
    const me = S.me;
    const apps = OS.apps().filter((a) => !a.inStart);
    const sg = Object.entries(me.secGrades || {}).map(([k, g]) => `${esc(k)} · ${esc(g.name)}`).join(' · ');
    $('#screen').innerHTML = `<div class="desktop">
      <div class="wall"></div>
      <div class="icons" id="icons">${apps.map((a) => `<button class="dicon" data-app="${a.id}" ${a.arg ? `data-arg="${esc(a.arg)}"` : ''} title="${esc(a.hint || a.label)}">
        <span class="di">${a.icon}</span><span class="dl">${esc(a.label)}</span></button>`).join('')}</div>
      <div class="win hidden" id="win"><div class="win-bar" id="winBar"><span class="win-ico" id="winIco"></span><b id="winTitle"></b><span class="sp"></span>
        <button data-w="min" title="Réduire">─</button><button data-w="max" title="Agrandir">▢</button><button data-w="close" class="x" title="Fermer">✕</button></div>
        <main id="main"></main></div>
      <div class="start-menu hidden" id="startMenu">
        <div class="sm-user"><div class="avatar">${SEAL}</div><div><b>${esc(me.name)}</b><small>${esc(me.grade)} · ${esc(me.matricule || '')}${me.section ? ` · ${esc(me.section)}` : ''}</small>${sg ? `<small class="gold">${sg}</small>` : ''}</div></div>
        <input id="smQ" class="sm-q" placeholder="Rechercher une application…" autocomplete="off">
        <div class="sm-list" id="smList"></div>
        <div class="sm-foot"><button id="smLock">🔒 Verrouiller</button><button id="smOut">⇄ Se déconnecter</button><button id="smQuit">⏻ Quitter le poste</button></div></div>
      <div class="taskbar">
        <button class="start" id="startBtn" title="Démarrer">${SEAL.replace('class="seal"', '')}</button>
        <div class="tasks" id="tasks"></div><span class="sp"></span>
        <div class="tray"><span class="net" title="Réseau sécurisé MDT">📶 MDT</span><span class="pc" title="Poste">🖥 ${esc(S.computer)}</span>
          <button class="bell" id="bell" title="Notifications">🔔<span class="badge hidden" id="bellN"></span></button>
          <div class="clock" id="clock"></div></div></div></div>`;
    $$('#icons [data-app]').forEach((b) => {
      b.onclick = () => { $$('#icons .dicon').forEach((x) => x.classList.toggle('sel', x === b)); };
      b.ondblclick = () => OS.open(b.dataset.app, b.dataset.arg || null);
      b.onkeydown = (e) => { if (e.key === 'Enter') OS.open(b.dataset.app, b.dataset.arg || null); };
    });
    $('#startBtn').onclick = (e) => { e.stopPropagation(); OS.startMenu(); };
    $('#smQ').oninput = () => OS.drawStart();
    $('#smLock').onclick = () => OS.lock(false);
    $('#smOut').onclick = async () => { OS.startMenu(false); await api('logout'); S.me = null; OS.login({}); };
    $('#smQuit').onclick = () => OS.close();
    $('#bell').onclick = () => OS.open('home');
    $('.desktop').addEventListener('mousedown', (e) => { if (!e.target.closest('#startMenu') && !e.target.closest('#startBtn')) OS.startMenu(false); });
    $('#winBar').ondblclick = () => OS.winMax();
    $$('#winBar [data-w]').forEach((b) => (b.onclick = (e) => {
      e.stopPropagation();
      if (b.dataset.w === 'close') return OS.winClose();
      if (b.dataset.w === 'min') return OS.winMin(true);
      OS.winMax();
    }));
    OS.drag();
    OS.drawStart();
    OS.drawTasks();
    OS.badge();
    OS.tick();
  },

  // ---------- Menu Démarrer ----------
  startMenu(on) {
    const m = $('#startMenu');
    if (!m) return;
    const show = on === undefined ? m.classList.contains('hidden') : !!on;
    m.classList.toggle('hidden', !show);
    if (show) { $('#smQ').value = ''; OS.drawStart(); setTimeout(() => $('#smQ').focus(), 30); }
  },
  drawStart() {
    const box = $('#smList');
    if (!box) return;
    const q = ($('#smQ').value || '').trim().toLowerCase();
    const apps = OS.apps().filter((a) => a.id !== 'sections' && (!q || a.label.toLowerCase().includes(q)));
    const groups = [];
    apps.forEach((a) => { let g = groups.find((x) => x.k === a.group); if (!g) groups.push(g = { k: a.group, items: [] }); g.items.push(a); });
    box.innerHTML = groups.map((g) => `<div class="sm-g">${esc(g.k)}</div>${g.items.map((a) => `<button class="sm-app" data-app="${a.id}" ${a.arg ? `data-arg="${esc(a.arg)}"` : ''}>
      <span class="di" ${a.color ? `style="box-shadow:inset 3px 0 0 ${esc(a.color)}"` : ''}>${a.icon}</span><span>${esc(a.label)}${a.hint ? `<small>${esc(a.hint)}</small>` : ''}</span></button>`).join('')}`).join('')
      || '<div class="empty">Aucune application.</div>';
    $$('#smList [data-app]').forEach((b) => (b.onclick = () => { OS.startMenu(false); OS.open(b.dataset.app, b.dataset.arg || null); }));
  },

  // ---------- Fenêtre ----------
  open(view, arg) {
    if (!S.me) return;
    if (S.mustChange && view !== 'account') return toast('Changez d\'abord votre code personnel.', 'err');
    if (view === 'mdt') { toast('Ouverture du MDT…'); return post('app', { app: 'mdt' }); }
    OS.go(view, arg);
  },
  winShow() {
    const w = $('#win');
    if (!w) return;
    w.classList.remove('hidden');
    OS.win.min = false;
    OS.drawTasks();
  },
  winMin(on) { const w = $('#win'); if (!w) return; w.classList.toggle('hidden', !!on); OS.win.min = !!on; OS.drawTasks(); },
  winMax() {
    const w = $('#win');
    OS.win.max = !OS.win.max;
    w.classList.toggle('max', OS.win.max);
    if (OS.win.max) { w.style.left = ''; w.style.top = ''; } else if (OS.win.x !== null) { w.style.left = `${OS.win.x}px`; w.style.top = `${OS.win.y}px`; }
  },
  winClose() { const w = $('#win'); if (!w) return; w.classList.add('hidden'); S.view = null; S.arg = null; $('#main').innerHTML = ''; OS.drawTasks(); },
  drag() {
    const bar = $('#winBar'), w = $('#win'), desk = $('.desktop');
    let sx = 0, sy = 0, ox = 0, oy = 0, on = false;
    bar.onmousedown = (e) => {
      if (e.button !== 0 || e.target.closest('[data-w]') || OS.win.max) return;
      on = true; sx = e.clientX; sy = e.clientY;
      const r = w.getBoundingClientRect(), d = desk.getBoundingClientRect();
      ox = r.left - d.left; oy = r.top - d.top;
      w.classList.add('dragging');
    };
    desk.onmousemove = (e) => {
      if (!on) return;
      const d = desk.getBoundingClientRect(), r = w.getBoundingClientRect();
      const x = Math.max(-r.width + 120, Math.min(d.width - 120, ox + e.clientX - sx));
      const y = Math.max(0, Math.min(d.height - 80, oy + e.clientY - sy));
      w.style.left = `${x}px`; w.style.top = `${y}px`; w.style.transform = 'none';
      OS.win.x = x; OS.win.y = y;
    };
    const stop = () => { on = false; w.classList.remove('dragging'); };
    desk.onmouseup = stop; desk.onmouseleave = stop;
  },
  drawTasks() {
    const box = $('#tasks');
    if (!box) return;
    if (!S.view) { box.innerHTML = ''; return; }
    const a = OS.appTitle(S.view, S.arg);
    box.innerHTML = `<button class="task ${OS.win.min ? '' : 'on'}" id="taskBtn"><span>${a.icon}</span>${esc(a.label)}</button>`;
    $('#taskBtn').onclick = () => OS.winMin(!OS.win.min);
  },

  badge() {
    const b = $('#bellN');
    if (!b) return;
    b.textContent = S.notifs || '';
    b.classList.toggle('hidden', !S.notifs);
  },

  tick() {
    const c = $('#clock');
    OS.lsClock();
    if (!c) return;
    const d = new Date();
    c.innerHTML = `<b>${pad(d.getHours())}:${pad(d.getMinutes())}</b><small>${pad(d.getDate())}/${pad(d.getMonth() + 1)}/${d.getFullYear()}</small>`;
  },

  async go(view, arg) {
    if (!S.me) return;
    if (S.mustChange && view !== 'account') return toast('Changez d\'abord votre code personnel.', 'err');
    if (view === 'mdt') return OS.open('mdt');
    S.view = view; S.arg = arg;
    if (view === 'home') { S.notifs = 0; OS.badge(); }
    const a = OS.appTitle(view, arg);
    if ($('#winIco')) { $('#winIco').textContent = a.icon; $('#winTitle').textContent = a.label; }
    OS.winShow();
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
      if ($('#os').classList.contains('suspended')) { OS.idle.last = Date.now(); return; }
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
// Horloge de l'écran de connexion (sans session)
setInterval(() => { if (!$('#os').classList.contains('hidden') && !S.me) OS.lsClock(); }, 10000);
