/* =====================================================================
   Terrain : carnet de PV, éthylotest (mini-jeu de souffle), insigne et carte
   ===================================================================== */
const FIELD = {
  cur: null,
  async field(op, data) { return (await post('field', { op, data: data || {} })) || {}; },
  hide(silent) {
    const o = $('#overlay');
    o.classList.add('hidden'); o.classList.remove('passive'); o.innerHTML = '';
    if (!silent && FIELD.cur) post('overlayClosed', { name: FIELD.cur });
    FIELD.cur = null;
  },
  show(d) {
    FIELD.cur = d.name;
    const o = $('#overlay');
    o.classList.remove('hidden');
    o.classList.toggle('passive', !!d.shown);
    if (d.name === 'pv') return FIELD.pv(o, d.data);
    if (d.name === 'alco') return FIELD.alco(o, d.data);
    if (d.name === 'card') return FIELD.card(o, d.data, d.shown);
  },

  pv(o, r) {
    const now = new Date();
    o.innerHTML = `<div class="carnet"><div class="row"><h2 style="margin:0">PROCÈS-VERBAL DE CONTRAVENTION</h2><span style="flex:1"></span><span class="mono small">${pad(now.getDate())}/${pad(now.getMonth() + 1)}/${now.getFullYear()} ${pad(now.getHours())}:${pad(now.getMinutes())}</span></div>
      <div class="muted small" style="margin-bottom:10px">Los Santos Police Department · agent ${esc(r.officer.name)} · matricule ${esc(r.officer.matricule || '?')}</div>
      <div class="form" style="display:grid;gap:8px">
        <div class="field"><label>Contrevenant à proximité (identifie la personne, facultatif)</label><select id="pt">${opt('', '— Personne non identifiée —')}${r.near.map((n) => opt(n.id, n.label)).join('')}</select></div>
        <div class="grid g2"><div class="field"><label>Nom et prénom</label><input id="pn" placeholder="Rempli à partir de ses papiers"></div><div class="field"><label>Date de naissance</label><input id="pb" placeholder="JJ/MM/AAAA"></div></div>
        <div class="grid g2"><div class="field"><label>Infraction</label><select id="po">${r.offenses.map((x) => `<option value="${esc(x.id)}" data-a="${esc(x.amount)}" data-l="${esc(x.label)}">${esc(x.label)}</option>`).join('')}</select></div>
        <div class="field"><label>Montant ($)</label><input id="pa" type="number" min="0" max="${esc(r.maxAmount)}"></div></div>
        <div class="field"><label>Lieu</label><input id="pl" value="${esc(r.place || '')}"></div>
        <div class="field"><label>Observations</label><textarea id="pv" style="min-height:60px"></textarea></div></div>
      <div class="dlg" style="all:unset"><div class="foot" style="display:flex;justify-content:flex-end;gap:8px;margin-top:12px"><button class="btn ghost" id="x" style="color:#1d2430">Annuler</button><button class="btn gold" id="y">Signer et remettre</button></div></div></div>`;
    const amt = () => { const s = $('#po').selectedOptions[0]; $('#pa').value = s ? s.dataset.a : 0; };
    $('#po').onchange = amt; amt();
    $('#x').onclick = () => FIELD.hide();
    $('#y').onclick = async () => {
      const s = $('#po').selectedOptions[0];
      const res = await FIELD.field('pv', { target: Number($('#pt').value) || null, name: $('#pn').value, birthdate: $('#pb').value, offense: s ? s.dataset.l : '', amount: Number($('#pa').value), observations: $('#pv').value });
      if (ok(res)) FIELD.hide();
    };
  },

  // Éthylotest : maintenir le bouton pendant la durée du souffle, relâcher dans la zone verte
  alco(o, r) {
    const hold = r.holdMs || 4000; const tol = r.tolerance || 0.12;
    const total = hold * 1.6;
    o.innerHTML = `<div class="alco"><div class="lcd" id="lcd">PRÊT<small>Maintenez « Souffler » et relâchez dans la zone verte</small></div>
      <div class="gauge"><div class="zone2" style="left:${((hold * (1 - tol)) / total) * 100}%;width:${((hold * 2 * tol) / total) * 100}%"></div><div class="fill" id="fl"></div></div>
      <div class="row" style="margin-top:14px;justify-content:center"><button class="btn gold" id="bl" style="padding:14px 30px;font-size:15px">SOUFFLER</button><button class="btn ghost" id="x">Fermer</button></div></div>`;
    let t0 = 0; let raf = 0; let done = false;
    const loop = () => { const p = Math.min(1, (Date.now() - t0) / total); $('#fl').style.width = `${p * 100}%`; if (p < 1) raf = requestAnimationFrame(loop); else release(); };
    const press = () => { if (done || t0) return; t0 = Date.now(); $('#lcd').innerHTML = 'MESURE…<small>Gardez la pression</small>'; loop(); };
    const release = async () => {
      if (!t0 || done) return;
      done = true; cancelAnimationFrame(raf);
      const held = Date.now() - t0;
      $('#lcd').innerHTML = 'ANALYSE…';
      const res = await FIELD.field('alcoEnd', { held });
      if (res.error) { $('#lcd').innerHTML = `ERREUR<small>${esc(res.error)}</small>`; return; }
      if (res.retry) { $('#lcd').innerHTML = `---<small>${esc(res.message)}</small>`; return; }
      $('#lcd').innerHTML = `${Number(res.breath).toFixed(2)} mg/L<small>${esc(res.label)} · ${esc(res.name)} · qualité ${esc(res.quality)} %</small>`;
    };
    const b = $('#bl');
    b.onmousedown = press; b.onmouseup = release; b.onmouseleave = release;
    $('#x').onclick = () => FIELD.hide();
  },

  // Insigne / carte professionnelle : validité vérifiée par le serveur
  card(o, p, shown) {
    const m = p.meta || {};
    const isBadge = m.kind === 'badge';
    const status = `<div class="valid" style="color:${p.valid ? '#1f8f55' : '#c43b3b'}">${p.valid ? '✔ VALIDE' : `✖ ${esc(p.status)}`}</div>`;
    const inner = isBadge ? `<div class="badge3d"><svg viewBox="0 0 200 230" width="230" height="265">
        <defs><linearGradient id="bm" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#fbf0c0"/><stop offset=".45" stop-color="#d3ad3a"/><stop offset=".7" stop-color="#9c7a16"/><stop offset="1" stop-color="#f1dc8a"/></linearGradient></defs>
        <polygon points="100,6 120,62 178,52 140,98 188,132 128,136 132,200 100,160 68,200 72,136 12,132 60,98 22,52 80,62" fill="url(#bm)" stroke="#6d540c" stroke-width="2.5"/>
        <circle cx="100" cy="104" r="42" fill="#0f1a2f" stroke="#f1dc8a" stroke-width="3"/>
        <text x="100" y="94" text-anchor="middle" font-family="Cinzel" font-size="12" fill="#ece8df" font-weight="700">POLICE</text>
        <text x="100" y="112" text-anchor="middle" font-family="Cinzel" font-size="15" fill="#e2c35a" font-weight="700">LSPD</text>
        <text x="100" y="128" text-anchor="middle" font-family="JetBrains Mono" font-size="10" fill="#ece8df">${esc(m.matricule || '')}</text>
        <rect x="45" y="206" width="110" height="20" rx="4" fill="#0f1a2f" stroke="#d3ad3a"/><text x="100" y="220" text-anchor="middle" font-family="Inter" font-size="10" fill="#ece8df" font-weight="700">${esc((m.grade || '').toUpperCase().slice(0, 22))}</text></svg></div>
        <div class="chip mono">${esc(m.serial)} · ${p.valid ? '✔ valide' : '✖ ' + esc(p.status)}</div>`
      : `<div class="idcard">${p.valid ? '' : '<div class="void">INVALIDE</div>'}<div class="band">${SEAL.replace('class="seal"', 'width="38" height="38"')}<div><b>LOS SANTOS POLICE DEPARTMENT</b><small>Carte professionnelle</small></div></div>
        <div class="ph" ${p.photo ? `style="background-image:url('${esc(p.photo)}')"` : ''}></div>
        <div class="info"><div><div class="k">Nom</div><div class="v">${esc(m.lastname || m.name || '')}</div></div><div><div class="k">Prénom</div><div class="v">${esc(m.firstname || '')}</div></div>
          <div><div class="k">Matricule</div><div class="v mono">${esc(m.matricule || '')}</div></div><div><div class="k">Grade</div><div class="v">${esc(m.grade || '')}</div></div>
          <div><div class="k">Section</div><div class="v">${esc(m.section ? `${m.section} · ${m.sectionLabel}` : m.sectionLabel || '—')}</div></div></div>
        <div class="serial">${esc(m.serial)} · délivrée le ${esc(m.issued || '')}</div>${status}</div>`;
    o.innerHTML = `<div class="cardwrap">${inner}${shown ? '' : `<div class="row"><button class="btn gold" id="sh">Présenter à la personne la plus proche</button><button class="btn ghost" id="x">Ranger</button></div>`}</div>`;
    if (shown) return;
    $('#sh').onclick = async () => { const r = await FIELD.field('show', { slot: p.slot }); if (ok(r)) FIELD.hide(); };
    $('#x').onclick = () => FIELD.hide();
  },
};
