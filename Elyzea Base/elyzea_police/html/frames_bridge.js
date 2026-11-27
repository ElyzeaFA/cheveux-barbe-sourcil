/* =====================================================================
   Relais vers les interfaces chargées dans des cadres de la page de la police
   · LSPD (ordinateur, terrain, /lspd_admin) : html/lspd/index.html, messages { __lspd: … }
   · K9 (menu du chien, ciblage, exercices)   : html/k9/index.html,   messages { __k9: … }
   Les messages des clients Lua arrivent enveloppés et sont transmis au bon cadre.
   Un cadre ne reçoit la souris et le clavier que lorsqu'un de ses écrans est ouvert
   (il l'annonce lui-même : { __frameActive: true | false }).
   ===================================================================== */
(() => {
  const FRAMES = [{ key: '__lspd', id: 'lspdFrame' }, { key: '__k9', id: 'k9Frame' }];
  for (const f of FRAMES) {
    f.el = document.getElementById(f.id);
    f.queue = [];
    f.loaded = false;
    if (f.el) f.el.addEventListener('load', () => { f.loaded = true; while (f.queue.length) f.el.contentWindow.postMessage(f.queue.shift(), '*'); });
  }
  window.addEventListener('message', (e) => {
    const d = e.data || {};
    if (typeof d.__frameActive === 'boolean' || typeof d.__lspdActive === 'boolean') {
      const on = typeof d.__frameActive === 'boolean' ? d.__frameActive : d.__lspdActive;
      const f = FRAMES.find((x) => x.el && e.source === x.el.contentWindow);
      if (!f) return;
      f.el.classList.toggle('active', on);
      if (on) { f.el.focus(); try { f.el.contentWindow.focus(); } catch (err) { /* rien */ } }
      else { try { f.el.blur(); window.focus(); } catch (err) { /* rien */ } }   // le clavier revient à la page de la police (MDT…)
      return;
    }
    for (const f of FRAMES) {
      if (d[f.key] === undefined || !f.el) continue;
      if (f.loaded) f.el.contentWindow.postMessage(d[f.key], '*'); else f.queue.push(d[f.key]);
    }
  });
})();
