/* =====================================================================
   LSPD-OS · outils communs : requêtes, échappement, fenêtres, messages
   Toute donnée affichée passe par esc() : rien n'est injecté tel quel.
   ===================================================================== */
// Page chargée dans un cadre de l'interface d'elyzea_police (html/frames_bridge.js) : nom de la ressource lu dans la page parente
const RES = (() => {
  try { if (window.parent !== window && typeof window.parent.GetParentResourceName === 'function') return window.parent.GetParentResourceName(); } catch (e) { /* aperçu */ }
  return typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'elyzea_police';
})();
const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
const esc = (v) => String(v ?? '').replace(/[&<>"'`]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;', '`': '&#96;' })[c]);
const MODS = {};
const S = { me: null, cfg: null, view: null, arg: null, computer: '', admin: false, notifs: 0 };

async function post(name, data) {
  if (window.__LSPD_MOCK) return window.__LSPD_MOCK(name, data || {});
  try {
    const r = await fetch(`https://${RES}/lspd_${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data || {}) });
    return await r.json();
  } catch (e) { return { error: 'Interface hors ligne.' }; }
}

// Requête agent (ordinateur) : la session est vérifiée par le serveur à chaque appel
async function api(action, data) {
  const r = (await post('req', { action, data: data || {} })) || {};
  if (r.session === false && S.me) OS.ended(r.error);
  else if (r.session === 'locked' && S.me) OS.lock(false);
  return r;
}
// Requête staff (/lspd_admin)
async function adm(action, data) { return (await post('admin', { action, data: data || {} })) || {}; }

// Résultat standard : erreur → message rouge ; succès avec message → message vert
function ok(r) {
  if (!r || r.error) { toast(r ? r.error : 'Erreur.', 'err'); return false; }
  if (r.message) toast(r.message, 'ok');
  return true;
}

function toast(msg, kind) {
  const el = document.createElement('div');
  el.className = `toast ${kind || ''}`;
  el.textContent = msg;
  $('#toasts').appendChild(el);
  setTimeout(() => el.remove(), kind === 'err' ? 6000 : 4200);
}

const pad = (n) => String(n).padStart(2, '0');
function dt(t, withTime = true) {
  if (!t) return '—';
  const d = new Date(Number(t) * 1000);
  if (isNaN(d)) return esc(t);
  return `${pad(d.getDate())}/${pad(d.getMonth() + 1)}/${d.getFullYear()}${withTime ? ` ${pad(d.getHours())}:${pad(d.getMinutes())}` : ''}`;
}
const opt = (v, label, sel) => `<option value="${esc(v)}" ${String(v) === String(sel ?? '') ? 'selected' : ''}>${esc(label)}</option>`;
const clsTag = (c) => `<span class="tag ${esc(c)}">${esc((S.cfg?.classifications || []).find((x) => x.key === c)?.label || c)}</span>`;
const secName = (k) => (S.cfg?.sections || []).find((s) => s.key === k)?.label || k || '—';
const secColor = (k) => (S.cfg?.sections || []).find((s) => s.key === k)?.color || '#64748b';
const LEVELS = ['Aucun accès', 'Consultation', 'Modification', 'Gestion'];
const DLEVELS = ['Aucun', 'Consultation', 'Ajout d\'informations', 'Modification', 'Gestion'];

// ---------- Fenêtres ----------
const UI = {
  _close: null,
  open(html, wide) {
    const m = $('#modal');
    m.innerHTML = `<div class="dlg ${wide ? 'wide' : ''}">${html}</div>`;
    m.classList.remove('hidden');
    m.onclick = (e) => { if (e.target === m) UI.close(); };
    return m.firstElementChild;
  },
  close() { $('#modal').classList.add('hidden'); $('#modal').innerHTML = ''; if (UI._close) { const f = UI._close; UI._close = null; f(); } },
  confirm(title, text, danger) {
    return new Promise((res) => {
      const d = UI.open(`<h2>${esc(title)}</h2><div class="pre">${esc(text)}</div><div class="foot"><button class="btn ghost" data-a="0">Annuler</button><button class="btn ${danger ? 'danger' : 'gold'}" data-a="1">Confirmer</button></div>`);
      UI._close = () => res(false);
      d.querySelectorAll('[data-a]').forEach((b) => (b.onclick = () => { UI._close = null; UI.close(); res(b.dataset.a === '1'); }));
    });
  },
  // Formulaire générique : fields = [{ key, label, type, options, value, required, help }]
  form(title, fields, okLabel, wide) {
    return new Promise((res) => {
      const html = fields.map((f) => {
        const v = f.value ?? '';
        let input;
        if (f.type === 'textarea') input = `<textarea data-k="${f.key}" ${f.rows ? `style="min-height:${f.rows * 22}px"` : ''}>${esc(v)}</textarea>`;
        else if (f.type === 'select') input = `<select data-k="${f.key}">${(f.options || []).map((o) => (typeof o === 'object' ? opt(o.v, o.l, v) : opt(o, o, v))).join('')}</select>`;
        else if (f.type === 'check') return `<label class="check"><input type="checkbox" data-k="${f.key}" ${v ? 'checked' : ''}> ${esc(f.label)}</label>`;
        else if (f.type === 'html') return f.html;
        else input = `<input type="${f.type || 'text'}" data-k="${f.key}" value="${esc(v)}" ${f.max ? `maxlength="${f.max}"` : ''} placeholder="${esc(f.placeholder || '')}">`;
        return `<div class="field"><label>${esc(f.label)}${f.required ? ' *' : ''}</label>${input}${f.help ? `<span class="muted small">${esc(f.help)}</span>` : ''}</div>`;
      }).join('');
      const d = UI.open(`<h2>${esc(title)}</h2><div class="form">${html}</div><div class="foot"><button class="btn ghost" data-a="0">Annuler</button><button class="btn gold" data-a="1">${esc(okLabel || 'Enregistrer')}</button></div>`, wide);
      UI._close = () => res(null);
      d.querySelector('[data-a="0"]').onclick = () => { UI._close = null; UI.close(); res(null); };
      d.querySelector('[data-a="1"]').onclick = () => {
        const out = {};
        d.querySelectorAll('[data-k]').forEach((el) => { out[el.dataset.k] = el.type === 'checkbox' ? el.checked : el.value; });
        for (const f of fields) if (f.required && !String(out[f.key] ?? '').trim()) { toast(`Champ obligatoire : ${f.label}`, 'err'); return; }
        UI._close = null; UI.close(); res(out);
      };
      const first = d.querySelector('input,textarea,select'); if (first) first.focus();
    });
  },
  zoom(src) {
    const m = $('#modal');
    m.innerHTML = `<img class="zoom" src="${esc(src)}" alt="">`;
    m.classList.remove('hidden');
    m.onclick = () => UI.close();
  },
};

// Photos de la pellicule : chargées une par une (contrôle d'accès serveur)
const photoCache = {};
async function photoUrl(id, via) {
  const key = `${id}:${JSON.stringify(via || {})}`;
  if (photoCache[key]) return photoCache[key];
  const r = await api('photo', { id, via });
  if (r.photo) photoCache[key] = r.photo.data;
  return r.photo ? r.photo.data : null;
}
async function fillPhotos(root, via) {
  for (const el of $$('[data-photo]', root)) {
    const src = await photoUrl(Number(el.dataset.photo), via);
    if (src) { el.style.backgroundImage = `url("${src}")`; el.onclick = () => UI.zoom(src); }
  }
}
// Choix de photos dans la pellicule (pièces jointes)
async function pickPhotos(multi) {
  const r = await api('photos');
  if (r.error) return ok(r) && null;
  if (!r.list.length) { toast('Pellicule vide : prenez des photos avec /lspd_photo.', 'err'); return null; }
  return new Promise((res) => {
    const d = UI.open(`<h2>Pellicule</h2><div class="photos">${r.list.map((p) => `<div class="photo" data-id="${p.id}"><div class="img" data-photo="${p.id}"></div>
      <div class="c"><label class="check"><input type="checkbox" value="${p.id}"> n°${p.id} ${esc(p.caption || '')}</label><span class="muted small">${dt(p.t)} · ${esc(p.place || '')}</span></div></div>`).join('')}</div>
      <div class="foot"><button class="btn ghost" data-a="0">Annuler</button><button class="btn gold" data-a="1">Joindre</button></div>`, true);
    $$('.img', d).forEach((el) => { el.onclick = null; });
    fillPhotos(d).then(() => $$('.img', d).forEach((el) => { el.onclick = () => { const c = el.parentElement.querySelector('input'); c.checked = !c.checked; }; }));
    UI._close = () => res(null);
    d.querySelector('[data-a="0"]').onclick = () => { UI._close = null; UI.close(); res(null); };
    d.querySelector('[data-a="1"]').onclick = () => {
      const ids = $$('input:checked', d).map((c) => Number(c.value));
      UI._close = null; UI.close(); res(multi ? ids : ids[0] || null);
    };
  });
}

// Liste d'agents (partage, équipe, transfert, dispatch)
let rosterCache = null;
async function roster(force) {
  if (!rosterCache || force) { const r = await api('roster'); rosterCache = r.list || []; }
  return rosterCache;
}
async function pickAgent(title, exclude) {
  const list = (await roster()).filter((a) => !exclude || a.cid !== exclude);
  const v = await UI.form(title, [{ key: 'cid', label: 'Agent', type: 'select', options: list.map((a) => ({ v: a.cid, l: `${a.name} · ${a.matricule || '?'} · ${a.grade}${a.section ? ` · ${a.section}` : ''}` })) }], 'Choisir');
  return v ? v.cid : null;
}

// Messages reçus du client Lua
window.addEventListener('message', (e) => {
  const d = e.data || {};
  if (d.action === 'process') return processShot(d);
  if (d.action === 'hideAll') { $('#os').classList.add('hidden'); $('#overlay').classList.add('hidden'); UI.close(); return; }
  if (d.action === 'os') return d.show ? OS.show(d) : OS.hide();
  if (d.action === 'ended') return OS.ended(d.reason);
  if (d.action === 'suspend') return OS.suspend(d.on);
  if (d.action === 'notif') { toast(`🔔 ${d.notif.body}`); S.notifs++; OS.badge(); return; }
  if (d.action === 'refresh') return OS.refresh();
  if (d.action === 'admin') return ADMIN.show();
  if (d.action === 'overlay') return FIELD.show(d);
  if (d.action === 'overlayHide') return FIELD.hide(true);
});

// Réduction d'une capture d'écran avant envoi (pellicule)
function processShot(d) {
  const img = new Image();
  img.onload = () => {
    const c = $('#cv');
    const w = Math.min(d.width || 960, img.width);
    c.width = w; c.height = Math.round(img.height * (w / img.width));
    c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
    post('processed', { data: c.toDataURL('image/jpeg', d.quality || 0.7) });
  };
  img.onerror = () => post('processed', { data: '' });
  img.src = d.data;
}

document.addEventListener('keydown', (e) => {
  if (e.key !== 'Escape' || window.__mapDrawing) return;
  if ($('#os').classList.contains('suspended')) return;
  if (!$('#modal').classList.contains('hidden')) return UI.close();
  const sm = $('#startMenu');
  if (sm && !sm.classList.contains('hidden')) return OS.startMenu(false);
  if (!$('#overlay').classList.contains('hidden')) return FIELD.hide();
  if (!$('#os').classList.contains('hidden')) return S.admin ? ADMIN.hide() : OS.close();
});

// Le cadre ne prend la souris et le clavier que lorsqu'un écran du LSPD est affiché (sinon l'interface de la police reste utilisable)
(() => {
  if (window.parent === window) return;
  let last = null;
  const check = () => {
    // Ordinateur en veille (MDT de la police ouvert par-dessus) : le cadre rend la souris
    const on = ['#os', '#overlay', '#modal'].some((s) => { const el = document.querySelector(s); return el && !el.classList.contains('hidden') && !el.classList.contains('suspended'); });
    if (on === last) return;
    last = on;
    try { window.parent.postMessage({ __frameActive: on }, '*'); } catch (e) { /* aperçu */ }
  };
  const mo = new MutationObserver(check);
  ['#os', '#overlay', '#modal'].forEach((s) => { const el = document.querySelector(s); if (el) mo.observe(el, { attributes: true, attributeFilter: ['class'] }); });
  check();
})();
