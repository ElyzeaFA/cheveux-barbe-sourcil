/* =====================================================================
   Relais vers l'interface du LSPD (html/lspd/index.html, dans un cadre)
   · Les messages du client Lua du LSPD arrivent enveloppés ({ __lspd: … }) et sont transmis au cadre.
   · Le cadre ne reçoit la souris et le clavier que lorsqu'un écran du LSPD est affiché.
   ===================================================================== */
(() => {
  const frame = document.getElementById('lspdFrame');
  if (!frame) return;
  const queue = [];
  let loaded = false;
  frame.addEventListener('load', () => { loaded = true; while (queue.length) frame.contentWindow.postMessage(queue.shift(), '*'); });
  window.addEventListener('message', (e) => {
    const d = e.data || {};
    if (e.source === frame.contentWindow && typeof d.__lspdActive === 'boolean') {
      frame.classList.toggle('active', d.__lspdActive);
      if (d.__lspdActive) { frame.focus(); try { frame.contentWindow.focus(); } catch (err) { /* rien */ } }
      return;
    }
    if (d.__lspd !== undefined) {
      if (loaded) frame.contentWindow.postMessage(d.__lspd, '*'); else queue.push(d.__lspd);
    }
  });
})();
