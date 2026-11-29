/* =========================================================
   FEUX D'ARTIFICE (permission « fireworks_manage »)
   · Où : devant moi (distance), sur moi, lieu enregistré, au-dessus d'un joueur.
   · Tir rapide : bouquet (10 styles), volée, fontaine, symbole (cœur, étoile…), texte écrit dans le ciel.
   · Spectacle : étapes minutées, enregistrées ; spectacles tout prêts.
   · Bruit des explosions : produit ici (sifflement, détonation, crépitement), avec le retard
     et le volume de la distance envoyés par le jeu.
   ========================================================= */
(() => {
    TABS.push({
        id: 'fireworks', group: 4, label: 'Feux d\'artifice', ico: '🎆',
        sub: 'Organise un feu d\'artifice : où, quels styles, des symboles (cœur, étoile…) ou un texte écrit dans le ciel. Tout le monde le voit et l\'entend.',
        show: () => has('fireworks_manage') && !!(D && D.fireworks),
    });
    const STYLE_L = { bouquet: 'Bouquet', etoile: 'Étoile', pluie: 'Pluie d\'or', traine: 'Traînées', anneau: 'Anneau', spirale: 'Spirale', rafale: 'Rafale', palmier: 'Palmier', crepitant: 'Crépitant', fontaine: 'Fontaine (sol)',
        chrysantheme: '✨ Chrysanthème', pivoine: '✨ Pivoine', saule: '✨ Saule pleureur (or)', double_anneau: '✨ Double anneau', crossette: '✨ Crossette (se divise en 4)',
        scintillant: '✨ Scintillant', cascade: '✨ Cascade', arc_en_ciel: '✨ Arc-en-ciel', tourbillon: '✨ Tourbillon', bombe: '💥 Bombe géante', comete: '✨ Comète' };
    const SYMBOL_L = { coeur: '❤ Cœur', etoile: '★ Étoile', cercle: '◯ Cercle', smiley: '☺ Smiley', losange: '◆ Losange', fleur: '✿ Fleur', eclair: '⚡ Éclair', couronne: '♛ Couronne', fleche: '➜ Flèche', note: '♫ Note' };
    const KIND_L = { burst: 'Bouquet', volley: 'Volée', fountain: 'Fontaine', symbol: 'Symbole', text: 'Texte' };
    const COLORS = ['multi', '#ff3b3b', '#ff4d8d', '#ffd166', '#ff9f1c', '#22c55e', '#3b82f6', '#a855f7', '#ffffff', '#00e5ff'];
    const F = { where: 'front', distance: 180, spot: '', target: '', kind: 'burst', style: 'chrysantheme', symbol: 'coeur', text: '', color: 'multi', height: 140, size: 1.5, count: 5, spread: 40, x: 0, steps: [], label: '', editId: null, t: 0 };
    const send = (name, data = {}) => action('fireworks', { name, data });

    const where = () => ({ where: F.where, distance: Number(F.distance), spot: Number(F.spot) || null, target: Number(F.target) || null });
    const current = () => {
        const s = { kind: F.kind, color: F.color, height: Number(F.height), size: Number(F.size), x: Number(F.x) || 0 };
        if (F.kind === 'burst' || F.kind === 'volley' || F.kind === 'fountain') { s.style = F.kind === 'fountain' ? 'fontaine' : F.style; s.count = Number(F.count); s.spread = Number(F.spread); }
        if (F.kind === 'symbol') s.symbol = F.symbol;
        if (F.kind === 'text') s.text = F.text;
        return s;
    };
    const stepTxt = (s) => `${KIND_L[s.kind] || s.kind}${s.kind === 'text' ? ` « ${esc(s.text)} »` : ''}${s.kind === 'symbol' ? ` ${esc(SYMBOL_L[s.symbol] || s.symbol)}` : ''}${(s.kind === 'burst' || s.kind === 'volley') ? ` · ${esc(STYLE_L[s.style] || s.style)}` : ''}${s.count > 1 ? ` × ${s.count}` : ''}`;
    const swatch = (c) => (c === 'multi' ? 'background:conic-gradient(#ff3b3b,#ffd166,#22c55e,#3b82f6,#a855f7,#ff3b3b)' : `background:${c}`);
    const opt = (v, l, cur) => `<option value="${esc(v)}" ${String(v) === String(cur) ? 'selected' : ''}>${esc(l)}</option>`;

    VIEWS.fireworks = () => {
        const fw = D.fireworks;
        const spots = fw.spots || [];
        const showEnd = F.steps.length ? Math.max(...F.steps.map((s) => s.t)) : 0;
        return `${fw.playing ? `<div class="protect">🎆 <span>En cours : <b>${esc(fw.playing.name)}</b> (lancé par ${esc(fw.playing.by)})</span><button class="btn danger" data-fw="stop" style="margin-left:auto">⏹ Arrêter</button></div>` : ''}
        <div class="section"><h2>📍 Où</h2>
            <div class="form-grid" style="grid-template-columns:repeat(4, minmax(150px,1fr));align-items:end;max-width:980px">
                <div><label>Endroit</label><select class="input" data-fk="where">${opt('front', 'Devant moi (je regarde)', F.where)}${opt('me', 'Sur moi', F.where)}${opt('spot', 'Lieu enregistré', F.where)}${opt('player', 'Au-dessus d\'un joueur', F.where)}</select></div>
                ${F.where === 'front' ? `<div><label>Distance (m)</label><input class="input" type="number" min="30" max="400" data-fk="distance" value="${esc(F.distance)}"></div>` : ''}
                ${F.where === 'spot' ? `<div><label>Lieu</label><select class="input" data-fk="spot">${opt('', '— choisir —', F.spot)}${spots.map((s) => opt(s.id, s.name, F.spot)).join('')}</select></div>` : ''}
                ${F.where === 'player' ? `<div><label>ID du joueur</label><input class="input" type="number" min="1" data-fk="target" value="${esc(F.target)}"></div>` : ''}
            </div>
            <p class="hint">« Devant moi » : le feu part à cette distance, dans la direction où tu regardes ; le texte se lit depuis ta place. Un lieu enregistré garde aussi la direction dans laquelle tu étais tourné.</p>
            <div class="inline" style="max-width:600px;margin-top:6px"><input class="input" data-fk="spotName" maxlength="40" placeholder="Nom du lieu (ex. Plage de Vespucci)" value="${esc(F.spotName || '')}">
                <button class="btn" data-fw="spot_save">💾 Enregistrer ma position</button></div>
            ${spots.length ? `<div class="btn-row" style="margin-top:6px">${spots.map((s) => `<span class="chip">📍 ${esc(s.name)} <button class="btn small danger" data-fwspotdel="${s.id}" title="Supprimer">✕</button></span>`).join('')}</div>` : ''}</div>

        <div class="section"><h2>🎆 Quoi</h2>
            <div class="fw-kinds">${Object.entries(KIND_L).map(([k, l]) => `<button class="btn ${F.kind === k ? 'primary' : ''}" data-fwkind="${k}">${{ burst: '🎆', volley: '🎇', fountain: '⛲', symbol: '❤', text: '🔤' }[k]} ${l}</button>`).join('')}</div>
            <div class="form-grid" style="grid-template-columns:repeat(4, minmax(150px,1fr));align-items:end;max-width:980px;margin-top:10px">
                ${F.kind === 'burst' || F.kind === 'volley' ? `<div><label>Style</label><select class="input" data-fk="style">${fw.styles.filter((s) => s !== 'fontaine').map((s) => opt(s, STYLE_L[s] || s, F.style)).join('')}</select></div>` : ''}
                ${F.kind === 'symbol' ? `<div><label>Symbole</label><select class="input" data-fk="symbol">${fw.symbols.map((s) => opt(s, SYMBOL_L[s] || s, F.symbol)).join('')}</select></div>` : ''}
                ${F.kind === 'text' ? `<div style="grid-column:span 2"><label>Texte écrit dans le ciel (${fw.limits.text} caractères max, * = ❤)</label><input class="input" data-fk="text" maxlength="${fw.limits.text}" placeholder="JOYEUX ANNIVERSAIRE" value="${esc(F.text)}"></div>` : ''}
                ${F.kind === 'volley' || F.kind === 'fountain' ? `<div><label>Nombre</label><input class="input" type="number" min="1" max="20" data-fk="count" value="${esc(F.count)}"></div>
                    <div><label>Largeur (m)</label><input class="input" type="number" min="0" max="150" data-fk="spread" value="${esc(F.spread)}"></div>` : ''}
                ${F.kind !== 'fountain' ? `<div><label>Hauteur (m)</label><input class="input" type="number" min="${fw.limits.minH}" max="${fw.limits.maxH}" data-fk="height" value="${esc(F.height)}"></div>` : ''}
                <div><label>Taille</label><input class="input" type="number" step="0.1" min="0.4" max="${fw.limits.maxSize || 4}" data-fk="size" value="${esc(F.size)}"></div>
                <div><label>Décalage gauche / droite (m)</label><input class="input" type="number" min="-150" max="150" data-fk="x" value="${esc(F.x)}"></div>
            </div>
            <label style="margin-top:10px;display:block">Couleur</label>
            <div class="fw-colors">${COLORS.map((c) => `<button class="fw-sw ${F.color === c ? 'on' : ''}" data-fwcolor="${c}" style="${swatch(c)}" title="${c === 'multi' ? 'Multicolore' : c}"></button>`).join('')}
                <input type="color" data-fk="colorPick" value="${F.color.startsWith('#') ? F.color : '#ffd166'}" title="Couleur libre"></div>
            <div class="btn-row" style="margin-top:12px"><button class="btn primary" data-fw="fire">🎆 Tirer maintenant</button>
                <span class="sep"></span><label style="margin:0 6px 0 0">au temps (s)</label><input class="input" type="number" min="0" max="${fw.limits.duration}" step="0.5" data-fk="t" value="${esc(F.t)}" style="width:90px">
                <button class="btn" data-fw="add">＋ Ajouter au spectacle</button></div></div>

        <div class="section"><h2>🎬 Spectacle ${F.editId ? `<span class="muted">(modification)</span>` : ''}</h2>
            ${F.steps.length ? `<table class="loot wide"><tr><th>Temps</th><th>Étape</th><th>Couleur</th><th>Hauteur</th><th></th></tr>${F.steps.map((s, i) => `<tr>
                <td>${Number(s.t).toFixed(1)} s</td><td>${stepTxt(s)}</td><td><span class="fw-sw mini" style="${swatch(s.color)}"></span></td><td>${s.kind === 'fountain' ? 'sol' : `${s.height} m`}</td>
                <td style="text-align:right"><button class="btn small" data-fwtest="${i}">▶</button> <button class="btn small danger" data-fwdel="${i}">✕</button></td></tr>`).join('')}</table>
                <p class="hint">Durée : ${Math.ceil(showEnd + 8)} s · ${F.steps.length} étape(s)</p>` : '<div class="empty">Aucune étape : règle un tir ci-dessus puis « Ajouter au spectacle », ou charge un spectacle.</div>'}
            <div class="btn-row" style="margin-top:8px"><button class="btn primary" data-fw="play" ${F.steps.length ? '' : 'disabled'}>🎬 Lancer le spectacle</button>
                <input class="input" data-fk="label" maxlength="60" placeholder="Nom du spectacle" value="${esc(F.label)}" style="max-width:260px">
                <button class="btn" data-fw="save" ${F.steps.length ? '' : 'disabled'}>💾 Enregistrer</button>
                <button class="btn" data-fw="clear" ${F.steps.length ? '' : 'disabled'}>Vider</button></div></div>

        <div class="section"><h2>📚 Spectacles enregistrés</h2>
            <table class="loot wide"><tr><th>Nom</th><th>Étapes</th><th>Durée</th><th></th></tr>${(fw.shows || []).map((s) => `<tr>
                <td>${s.preset ? '⭐ ' : ''}<b>${esc(s.name)}</b>${s.by ? ` <span class="muted">par ${esc(s.by)}</span>` : ''}</td><td>${s.steps.length}</td>
                <td>${Math.ceil(Math.max(0, ...s.steps.map((x) => x.t)) + 8)} s</td>
                <td style="text-align:right"><button class="btn small primary" data-fwshow="${esc(s.id)}">▶ Lancer</button>
                    <button class="btn small" data-fwload="${esc(s.id)}">✎ Charger</button>${s.preset ? '' : ` <button class="btn small danger" data-fwshowdel="${esc(s.id)}">✕</button>`}</td></tr>`).join('')}</table>
            <div class="btn-row" style="margin-top:10px"><button class="btn danger" data-fw="stop">⏹ Arrêter tous les feux</button></div></div>`;
    };

    const on = () => isOpen && tab === 'fireworks' && D && D.fireworks;
    const later = () => setTimeout(() => post('refresh'), 500);
    document.addEventListener('click', async (ev) => {
        if (!on()) return;
        const b = ev.target.closest('[data-fw],[data-fwkind],[data-fwcolor],[data-fwdel],[data-fwtest],[data-fwshow],[data-fwload],[data-fwshowdel],[data-fwspotdel]');
        if (!b) return;
        const ds = b.dataset;
        if (ds.fwkind) { F.kind = ds.fwkind; if (F.kind === 'text' || F.kind === 'symbol') F.height = Math.max(F.height, 150); return render(); }
        if (ds.fwcolor) { F.color = ds.fwcolor; return render(); }
        if (ds.fwdel) { F.steps.splice(Number(ds.fwdel), 1); return render(); }
        if (ds.fwtest) { const s = { ...F.steps[Number(ds.fwtest)], t: 0 }; send('launch', { ...where(), steps: [s], label: 'Essai' }); return later(); }
        if (ds.fwshow) { send('launch', { ...where(), showId: ds.fwshow }); return later(); }
        if (ds.fwload) { const s = D.fireworks.shows.find((x) => x.id === ds.fwload); if (s) { F.steps = s.steps.map((x) => ({ ...x })); F.label = s.preset ? '' : s.name; F.editId = s.preset ? null : s.id; } return render(); }
        if (ds.fwshowdel) { if (await confirmBox('Supprimer ce spectacle ?', 'Il disparaît de la liste.')) { send('show_delete', { id: ds.fwshowdel }); later(); } return; }
        if (ds.fwspotdel) { send('spot_delete', { id: Number(ds.fwspotdel) }); return later(); }
        const a = ds.fw;
        if (a === 'fire') { if (F.kind === 'text' && !F.text.trim()) return; send('launch', { ...where(), steps: [{ ...current(), t: 0 }], label: 'Tir rapide' }); return later(); }
        if (a === 'add') { if (F.kind === 'text' && !F.text.trim()) return; F.steps.push({ ...current(), t: Number(F.t) || 0 }); F.steps.sort((x, y) => x.t - y.t); F.t = (Number(F.t) || 0) + 4; return render(); }
        if (a === 'play') { send('launch', { ...where(), steps: F.steps, label: F.label || 'Spectacle' }); return later(); }
        if (a === 'save') { send('show_save', { id: F.editId, label: F.label, steps: F.steps }); return later(); }
        if (a === 'clear') { F.steps = []; F.editId = null; F.label = ''; return render(); }
        if (a === 'stop') { send('stop'); return later(); }
        if (a === 'spot_save') { send('spot_save', { label: F.spotName || '' }); F.spotName = ''; return later(); }
    });
    const keep = (ev) => {
        if (!on() || !ev.target.dataset || !ev.target.dataset.fk) return;
        const k = ev.target.dataset.fk;
        if (k === 'colorPick') { F.color = ev.target.value; if (ev.type === 'change') render(); return; }
        F[k] = ev.target.value;
        if (k === 'where' && ev.type === 'change') render();
    };
    document.addEventListener('input', keep);
    document.addEventListener('change', keep);

    /* ---------- Bruit des feux d'artifice (Web Audio) ---------- */
    let AC = null, noiseBuf = null;
    const ctx = () => {
        if (!AC) {
            AC = new (window.AudioContext || window.webkitAudioContext)();
            noiseBuf = AC.createBuffer(1, AC.sampleRate * 2, AC.sampleRate);
            const d = noiseBuf.getChannelData(0);
            for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
        }
        if (AC.state === 'suspended') AC.resume();
        return AC;
    };
    const noise = (a, at, dur, type, freq, q, gain, attack = 0.005) => {
        const src = a.createBufferSource(); src.buffer = noiseBuf;
        const f = a.createBiquadFilter(); f.type = type; f.frequency.value = freq; f.Q.value = q;
        const g = a.createGain();
        g.gain.setValueAtTime(0.0001, at); g.gain.exponentialRampToValueAtTime(gain, at + attack); g.gain.exponentialRampToValueAtTime(0.0001, at + dur);
        src.connect(f); f.connect(g); g.connect(a.destination);
        src.start(at, Math.random()); src.stop(at + dur + 0.05);
    };
    const SOUNDS = {
        // détonation : grave sourd + souffle filtré, plus aigu et plus sec quand c'est proche
        boom(a, at, vol, dist) {
            const near = Math.max(0, 1 - dist / 400);
            const o = a.createOscillator(); const g = a.createGain();
            o.type = 'sine'; o.frequency.setValueAtTime(90, at); o.frequency.exponentialRampToValueAtTime(38, at + 0.45);
            g.gain.setValueAtTime(0.0001, at); g.gain.exponentialRampToValueAtTime(0.9 * vol, at + 0.01); g.gain.exponentialRampToValueAtTime(0.0001, at + 0.7);
            o.connect(g); g.connect(a.destination); o.start(at); o.stop(at + 0.75);
            noise(a, at, 1.1 + (1 - near) * 0.6, 'lowpass', 500 + near * 2200, 0.7, 0.8 * vol);
        },
        // crépitement : petits claquements au hasard pendant 1,5 s
        crackle(a, at, vol) {
            const n = 18 + Math.floor(Math.random() * 16);
            for (let i = 0; i < n; i++) noise(a, at + 0.25 + Math.random() * 1.6, 0.03 + Math.random() * 0.04, 'highpass', 2500 + Math.random() * 3500, 1, (0.15 + Math.random() * 0.35) * vol, 0.002);
        },
        // sifflement de la fusée qui monte
        whistle(a, at, vol) {
            const o = a.createOscillator(); const g = a.createGain();
            o.type = 'sine'; o.frequency.setValueAtTime(2400, at); o.frequency.exponentialRampToValueAtTime(900, at + 1.4);
            g.gain.setValueAtTime(0.0001, at); g.gain.exponentialRampToValueAtTime(0.12 * vol, at + 0.1); g.gain.exponentialRampToValueAtTime(0.0001, at + 1.5);
            o.connect(g); g.connect(a.destination); o.start(at); o.stop(at + 1.55);
            noise(a, at, 1.4, 'bandpass', 3000, 2, 0.05 * vol, 0.08);
        },
    };
    // grosse bombe : détonation plus grave et plus longue, avec un grondement qui roule
    SOUNDS.big = (a, at, vol, dist) => {
        SOUNDS.boom(a, at, vol, dist);
        const o = a.createOscillator(); const g = a.createGain();
        o.type = 'sine'; o.frequency.setValueAtTime(55, at); o.frequency.exponentialRampToValueAtTime(24, at + 1.2);
        g.gain.setValueAtTime(0.0001, at); g.gain.exponentialRampToValueAtTime(0.8 * vol, at + 0.02); g.gain.exponentialRampToValueAtTime(0.0001, at + 1.6);
        o.connect(g); g.connect(a.destination); o.start(at); o.stop(at + 1.65);
        noise(a, at + 0.05, 2.6, 'lowpass', 260, 0.6, 0.7 * vol, 0.04);
    };
    // petits pétards secs (crossette, cascade)
    SOUNDS.pop = (a, at, vol) => {
        for (let i = 0; i < 4; i++) noise(a, at + i * 0.07 + Math.random() * 0.05, 0.18, 'bandpass', 1200 + Math.random() * 800, 0.9, 0.6 * vol, 0.002);
    };
    window.addEventListener('message', (ev) => {
        const m = ev.data || {};
        if (m.action !== 'fwSound' || !SOUNDS[m.kind]) return;
        try {
            const a = ctx();
            SOUNDS[m.kind](a, a.currentTime + Math.max(0, Number(m.delay) || 0) / 1000, Math.max(0, Math.min(1, Number(m.vol) || 0)), Number(m.dist) || 0);
        } catch (e) { /* son indisponible : rien */ }
    });
    window.__fwSounds = SOUNDS;
})();
