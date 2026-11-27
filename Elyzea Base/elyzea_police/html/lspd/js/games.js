/* =====================================================================
   Mini-jeux : chronologie (CID), analyses (FSU / NU), exercice tactique (SWAT)
   Les solutions restent sur le serveur : le navigateur n'envoie que les réponses.
   ===================================================================== */
const GAMES = {};
const timer = (el, max, onEnd) => {
  const t0 = Date.now();
  const h = setInterval(() => {
    if (!document.body.contains(el)) return clearInterval(h);
    const s = Math.floor((Date.now() - t0) / 1000);
    el.textContent = `${s} s${max ? ` / ${max} s` : ''}`;
    if (max && s >= max && onEnd) { clearInterval(h); onEnd(); }
  }, 250);
  return () => clearInterval(h);
};

// ---------- Chronologie ----------
GAMES.chrono = async (id, done) => {
  const r = await api('chronoStart', { id });
  if (!ok(r)) return;
  let cards = r.cards.slice();
  const d = UI.open(`<h2>Reconstitution chronologique</h2><div class="row"><span class="muted">Classez les événements du plus ancien au plus récent.</span><span style="flex:1"></span><span class="chip mono" id="tm"></span></div>
    <div class="cards" id="cd" style="margin-top:10px"></div><div class="foot"><button class="btn ghost" id="x">Abandonner</button><button class="btn gold" id="y">Valider l'ordre</button></div>`, true);
  const draw = () => {
    $('#cd').innerHTML = cards.map((c, i) => `<div class="card-ev"><span class="n">${i + 1}</span><div class="t"><b>${esc(c.title)}</b><div class="small muted">${esc(c.body)}</div></div>
      <button class="btn sm" data-u="${i}" ${i === 0 ? 'disabled' : ''}>▲</button><button class="btn sm" data-d="${i}" ${i === cards.length - 1 ? 'disabled' : ''}>▼</button></div>`).join('');
    $$('[data-u]', d).forEach((b) => (b.onclick = () => { const i = Number(b.dataset.u); [cards[i - 1], cards[i]] = [cards[i], cards[i - 1]]; draw(); }));
    $$('[data-d]', d).forEach((b) => (b.onclick = () => { const i = Number(b.dataset.d); [cards[i + 1], cards[i]] = [cards[i], cards[i + 1]]; draw(); }));
  };
  draw();
  const submit = async () => {
    stop();
    const res = await api('chronoSubmit', { order: cards.map((c) => c.id) });
    if (!ok(res)) return UI.close();
    const pos = {}; res.reference.forEach((id2, i) => { pos[id2] = i; });
    UI.open(`<h2>Résultat : ${res.score}/100</h2><div>${res.errors} erreur(s) · ${res.seconds} s</div>
      <div class="cards" style="margin-top:10px">${cards.map((c, i) => `<div class="card-ev"><span class="n">${i + 1}</span><div class="t">${esc(c.title)}</div><span class="tag ${pos[c.id] === i ? 'ok' : 'bad'}">${pos[c.id] === i ? 'Bonne place' : `Place réelle : ${pos[c.id] + 1}`}</span></div>`).join('')}</div>
      <div class="foot"><button class="btn gold" id="z">Fermer</button></div>`, true);
    $('#z').onclick = () => { UI.close(); done && done(); };
  };
  const stop = timer($('#tm'), r.maxSeconds, submit);
  $('#y', d).onclick = submit;
  $('#x', d).onclick = () => { stop(); UI.close(); };
};

// ---------- Analyses scientifiques ----------
const COLORS4 = ['#3b6fd8', '#3fbf7f', '#e0a43a', '#e05656'];
const pattern = (p, alphabet) => `<div class="pattern">${p.map((v) => (typeof v === 'number' ? `<i style="background:${COLORS4[v]}"></i>` : `<i style="background:${COLORS4[alphabet.indexOf(v)]}22;color:${COLORS4[alphabet.indexOf(v)]};border:1px solid ${COLORS4[alphabet.indexOf(v)]}">${esc(v)}</i>`)).join('')}</div>`;

// Empreinte digitale dessinée (aléatoire mais stable pendant la partie), découpée en 9 morceaux
function fingerprintSVG(seed) {
  let s = seed; const rnd = () => ((s = (s * 9301 + 49297) % 233280) / 233280);
  let paths = '';
  for (let i = 0; i < 26; i++) {
    const r = 18 + i * 5.2; const w = 0.6 + rnd() * 0.5; const a0 = -2.6 + rnd() * 0.4; const a1 = 2.6 - rnd() * 0.4;
    const x0 = 165 + r * Math.sin(a0) * w; const y0 = 175 - r * Math.cos(a0); const x1 = 165 + r * Math.sin(a1) * w; const y1 = 175 - r * Math.cos(a1);
    paths += `<path d="M${x0.toFixed(1)},${y0.toFixed(1)} A${(r * w).toFixed(1)},${r.toFixed(1)} 0 1 1 ${x1.toFixed(1)},${y1.toFixed(1)}" fill="none" stroke="#2a2a2a" stroke-width="3.2" stroke-dasharray="${(20 + rnd() * 60).toFixed(0)} ${(3 + rnd() * 6).toFixed(0)}"/>`;
  }
  return paths;
}

GAMES.analysis = async (id, done) => {
  const r = await api('analysisStart', { id });
  if (!ok(r)) return;
  let answer = null; let order = r.tiles ? r.tiles.slice() : null; let moves = 0; let selTile = null;
  const extra = `<div class="grid g2" style="margin-top:12px"><div class="field"><label>Observations complémentaires</label><textarea id="rr"></textarea></div>
    <div class="field"><label>Limites de l'analyse</label><textarea id="rl" placeholder="Ex. échantillon dégradé, comparaison partielle…"></textarea></div></div>`;
  let body = '';
  if (r.game === 'match' || r.game === 'sequence') {
    body = `<p class="muted">Comparez l'échantillon prélevé (${esc(r.seal)}) aux éléments de comparaison et choisissez la correspondance.</p>
      <div class="panel"><b>Échantillon</b>${pattern(r.sample, r.alphabet)}</div><div class="grid g2" style="margin-top:10px">${r.candidates.map((c) => `<div class="cand" data-c="${esc(c.id)}"><b>${esc(c.label)}</b>${c.pattern ? pattern(c.pattern, r.alphabet) : '<span class="muted small">Aucun élément ne correspond.</span>'}</div>`).join('')}</div>`;
  } else if (r.game === 'puzzle') {
    body = `<p class="muted">Reconstituez l'empreinte : cliquez sur deux fragments pour les échanger.</p><div class="row"><span class="chip" id="mv">0 déplacement</span></div><div class="puzzle" id="pz" style="margin-top:10px"></div>`;
  } else if (r.game === 'reagent') {
    body = `<p class="muted">Déposez une goutte de chaque réactif sur l'échantillon (${esc(r.seal)}), comparez au tableau de référence, puis identifiez la substance. Chaque test compte.</p>
      <div class="reagent">${r.reagents.map((x) => `<div class="r"><div class="tube" id="tb-${esc(x)}"></div><button class="btn sm" data-rg="${esc(x)}">${esc(x)}</button></div>`).join('')}</div>
      <h3>Tableau de référence</h3><table class="chart"><tr><th>Substance</th>${r.reagents.map((x) => `<th>${esc(x)}</th>`).join('')}</tr>${(S.cfg.substances || []).map((s) => `<tr><td>${esc(s.label)}</td>${s.colors.map((c) => `<td><i style="background:${esc(c)}"></i></td>`).join('')}</tr>`).join('')}</table>
      <div class="field" style="margin-top:10px"><label>Substance identifiée</label><select id="ans">${r.substances.map((s) => opt(s.key, s.label)).join('')}</select></div>`;
  }
  const d = UI.open(`<h2>${esc(r.label)}</h2><div class="row"><span class="mono">${esc(r.seal)}</span><span style="flex:1"></span><span class="chip mono" id="tm"></span></div>${body}${extra}
    <div class="foot"><button class="btn ghost" id="x">Abandonner</button><button class="btn gold" id="y">Rendre les conclusions</button></div>`, true);
  const stop = timer($('#tm'), null);
  $$('.cand', d).forEach((el) => (el.onclick = () => { $$('.cand', d).forEach((x) => x.classList.remove('on')); el.classList.add('on'); answer = el.dataset.c; }));
  if (r.game === 'puzzle') {
    const fp = fingerprintSVG(id * 7919 % 233280);
    const draw = () => {
      $('#pz').innerHTML = order.map((n, i) => { const sx = ((n - 1) % 3) * 110; const sy = Math.floor((n - 1) / 3) * 110;
        return `<div data-i="${i}" class="${selTile === i ? 'sel' : ''}"><svg viewBox="${sx} ${sy} 110 110" style="width:110px;height:110px"><rect x="0" y="0" width="330" height="330" fill="#f3efe6"/>${fp}</svg></div>`; }).join('');
      $$('#pz [data-i]').forEach((el) => (el.onclick = () => {
        const i = Number(el.dataset.i);
        if (selTile === null) selTile = i; else { [order[selTile], order[i]] = [order[i], order[selTile]]; selTile = null; moves++; $('#mv').textContent = `${moves} déplacement(s)`; }
        draw();
      }));
    };
    draw();
  }
  $$('[data-rg]', d).forEach((b) => (b.onclick = async () => { const x = await api('analysisReagent', { reagent: b.dataset.rg }); if (x.color) $(`#tb-${CSS.escape(b.dataset.rg)}`).style.background = x.color; }));
  $('#x', d).onclick = () => { stop(); UI.close(); };
  $('#y', d).onclick = async () => {
    if ((r.game === 'match' || r.game === 'sequence') && !answer) return toast('Choisissez une correspondance.', 'err');
    stop();
    const res = await api('analysisSubmit', { answer: r.game === 'reagent' ? $('#ans').value : answer, order, moves, result: $('#rr').value, limits: $('#rl').value });
    UI.close();
    if (ok(res)) { UI.open(`<h2>Analyse enregistrée</h2><div class="pre">${esc(res.conclusion)}</div><div style="margin-top:8px">Fiabilité : <b>${res.score} %</b></div><div class="foot"><button class="btn gold" onclick="UI.close()">Fermer</button></div>`); done && done(); }
  };
};

// ---------- Exercice tactique SWAT ----------
GAMES.tactical = async () => {
  const r = await api('tacticalStart');
  if (!ok(r)) return;
  const ans = [];
  let i = 0;
  const step = () => {
    const q = r.questions[i];
    const d = UI.open(`<h2>Exercice tactique · ${i + 1} / ${r.questions.length}</h2><div class="pre" style="font-size:14px">${esc(q.q)}</div>
      <div class="cards" style="margin-top:12px">${q.a.map((a, k) => `<button class="btn" style="text-align:left;white-space:normal" data-k="${k + 1}">${esc(a)}</button>`).join('')}</div>`);
    $$('[data-k]', d).forEach((b) => (b.onclick = async () => {
      ans[i] = Number(b.dataset.k); i++;
      if (i < r.questions.length) return step();
      const res = await api('tacticalSubmit', { answers: ans });
      if (!ok(res)) return UI.close();
      UI.open(`<h2>Résultat : ${res.score} %</h2><div>${res.good} bonne(s) décision(s) sur ${res.total}. ${res.score >= 75 ? 'Exercice validé.' : 'Exercice à refaire.'}</div>
        <div class="foot"><button class="btn gold" onclick="UI.close()">Fermer</button></div>`);
    }));
  };
  step();
};
