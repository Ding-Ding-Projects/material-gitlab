// Drawing board for Material GitLab Host, modelled on Drawesome: seven pens with their own width
// behaviour, a partial eraser, Shift-locked strokes, one toolbar that changes shape, undo and
// redo that survive a restart, a guarded clear, and SVG or PNG (1x to 3x) export of exactly what
// is shown. Plain script: sets window.MaterialDraw. Strokes never leave this computer.
(function (root) {
  'use strict';
  const NS = 'http://www.w3.org/2000/svg';
  const PENS = [
    { id: 'pencil', label: 'Pencil', key: '1', base: 2, speed: true, opacity: 0.9 },
    { id: 'pen', label: 'Pen', key: '2', base: 3, speed: true, opacity: 1 },
    { id: 'fineliner', label: 'Fineliner', key: '3', base: 2, opacity: 1 },
    { id: 'marker', label: 'Marker', key: '4', base: 8, opacity: 1 },
    { id: 'highlighter', label: 'Highlighter', key: '5', base: 18, opacity: 0.35 },
    { id: 'brush', label: 'Brush', key: '6', base: 10, speed: true, opacity: 0.95 },
    { id: 'fountain', label: 'Fountain pen', key: '7', base: 5, angle: true, opacity: 1 },
  ];
  const ERASER = { id: 'eraser', label: 'Eraser', key: 'e' };
  // Presets for an empty board. "Defaults" is exactly the fresh-board state below, so a preset and
  // a reset can never disagree; every other preset changes only the paper, pen and colour it names.
  const DEFAULTS = { paper: 'plain', pen: 'pen', colour: '#ff7a59', size: 1 };
  const PRESETS = [
    { id: 'defaults', label: 'Start from defaults', sets: { ...DEFAULTS } },
    { id: 'squared', label: 'Squared paper', sets: { paper: 'squared', pen: 'fineliner', colour: '#1d1b20', size: 1 } },
    { id: 'lined', label: 'Lined paper', sets: { paper: 'lined', pen: 'fountain', colour: '#1d1b20', size: 1 } },
    { id: 'dots', label: 'Dot grid', sets: { paper: 'dots', pen: 'pen', colour: '#8ab4f8', size: 1 } },
    { id: 'sketch', label: 'Sketch', sets: { paper: 'plain', pen: 'pencil', colour: '#1d1b20', size: 1.5 } },
  ];
  function paperSvg(paper, w, h) {
    if (paper === 'squared') return `<defs><pattern id="pp" width="24" height="24" patternUnits="userSpaceOnUse"><path d="M24 0H0V24" fill="none" stroke="#c9d6ea" stroke-width="1"/></pattern></defs><rect width="${w}" height="${h}" fill="url(#pp)"/>`;
    if (paper === 'lined') return `<defs><pattern id="pp" width="${w}" height="32" patternUnits="userSpaceOnUse"><path d="M0 31.5H${w}" stroke="#c9d6ea" stroke-width="1"/></pattern></defs><rect width="${w}" height="${h}" fill="url(#pp)"/>`;
    if (paper === 'dots') return `<defs><pattern id="pp" width="24" height="24" patternUnits="userSpaceOnUse"><circle cx="12" cy="12" r="1.4" fill="#b9c4d6"/></pattern></defs><rect width="${w}" height="${h}" fill="url(#pp)"/>`;
    return '';
  }
  /** What applying a preset to a state gives: a new state, never a change in place. */
  function applyPreset(st, id) {
    const p = PRESETS.find((x) => x.id === id);
    if (!p) return st;
    return { ...st, ...p.sets };
  }
  const COLOURS = ['#1d1b20', '#ff7a59', '#e0c38c', '#6bd8a2', '#8ab4f8', '#d0bcff', '#ffb4ab', '#ffffff'];

  /** Width of a segment for a pen, from its speed (px per ms) and direction (radians). */
  function segmentWidth(pen, size, speed, angle) {
    const w = pen.base * size;
    if (pen.speed) return Math.max(w * 0.35, w * (1.25 - Math.min(speed, 3) * 0.3));
    if (pen.angle) return Math.max(w * 0.25, w * Math.abs(Math.sin(angle - Math.PI / 4)) * 1.2);
    return w;
  }
  /** Locks a point to the nearest of eight directions from the stroke's start. */
  function lockPoint(start, p) {
    const dx = p.x - start.x; const dy = p.y - start.y;
    const a = Math.round(Math.atan2(dy, dx) / (Math.PI / 4)) * (Math.PI / 4);
    const len = Math.hypot(dx, dy);
    return { x: start.x + Math.cos(a) * len, y: start.y + Math.sin(a) * len, t: p.t };
  }
  /** Removes the part of every stroke within radius r of (x, y); a stroke cut in the middle splits. */
  function eraseAt(strokes, x, y, r) {
    const out = [];
    for (const s of strokes) {
      let run = [];
      for (const pt of s.points) {
        if (Math.hypot(pt.x - x, pt.y - y) <= r) { if (run.length > 1) out.push({ ...s, points: run }); run = []; }
        else run.push(pt);
      }
      if (run.length > 1) out.push({ ...s, points: run });
    }
    return out;
  }
  function strokeSvg(s, forFile) {
    const pen = PENS.find((p) => p.id === s.pen) || PENS[0];
    const parts = [];
    for (let i = 1; i < s.points.length; i++) {
      const a = s.points[i - 1]; const b = s.points[i];
      const dt = Math.max(1, (b.t || 0) - (a.t || 0));
      const w = segmentWidth(pen, s.size, Math.hypot(b.x - a.x, b.y - a.y) / dt, Math.atan2(b.y - a.y, b.x - a.x));
      parts.push(`<line x1="${a.x.toFixed(1)}" y1="${a.y.toFixed(1)}" x2="${b.x.toFixed(1)}" y2="${b.y.toFixed(1)}" stroke-width="${w.toFixed(2)}"/>`);
    }
    // On screen the blend comes from a class (the page CSP blocks style attributes); a saved file
    // carries it inline so it looks the same anywhere.
    const blend = pen.id !== 'highlighter' ? '' : forFile ? ' style="mix-blend-mode:multiply"' : ' class="hl"';
    return `<g stroke="${s.colour}" stroke-linecap="round" opacity="${pen.opacity}"${blend}>${parts.join('')}</g>`;
  }
  function toSvg(strokes, w, h, bg) {
    return `<svg xmlns="${NS}" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}">${bg ? `<rect width="100%" height="100%" fill="${bg}"/>` : ''}${strokes.map((x) => strokeSvg(x, true)).join('')}</svg>`;
  }

  function mount(host, opts) {
    const key = opts.storageKey;
    const say = opts.say || ((x) => x);
    let st = { strokes: [], undo: [], redo: [], ...DEFAULTS, mode: 'pens' };
    try { st = Object.assign(st, JSON.parse(localStorage.getItem(key) || '{}')); } catch { /* fresh board */ }
    const persist = () => { try { localStorage.setItem(key, JSON.stringify({ ...st, undo: st.undo.slice(-50), redo: st.redo.slice(-50) })); } catch { /* storage full */ } };
    const commit = (next) => { st.undo.push(st.strokes); st.redo = []; st.strokes = next; persist(); draw(); };
    const tools = [...PENS, ERASER];
    host.innerHTML = '';
    host.className = 'draw';
    const surface = document.createElementNS(NS, 'svg');
    surface.setAttribute('class', 'draw__surface'); surface.setAttribute('role', 'img'); surface.setAttribute('aria-label', say('Drawing board'));
    const bar = document.createElement('div'); bar.className = 'draw__bar'; bar.setAttribute('role', 'toolbar'); bar.setAttribute('aria-label', say('Drawing tools'));
    host.append(bar, surface);
    let clearArmed = 0;

    function draw() {
      const r = surface.getBoundingClientRect();
      surface.setAttribute('viewBox', `0 0 ${Math.max(1, r.width)} ${Math.max(1, r.height)}`);
      surface.innerHTML = paperSvg(st.paper, Math.max(1, r.width), Math.max(1, r.height)) + st.strokes.map((x) => strokeSvg(x, false)).join('') + (live ? strokeSvg(live, false) : '');
    }
    function button(label, onClick, extra) {
      const b = document.createElement('button'); b.type = 'button'; b.className = 'draw__btn'; b.textContent = label;
      if (extra) for (const [k, v] of Object.entries(extra)) b.setAttribute(k, v);
      b.addEventListener('click', onClick); return b;
    }
    function renderBar() {
      bar.dataset.mode = st.mode;
      bar.replaceChildren();
      if (st.mode === 'disc') { const t = tools.find((x) => x.id === st.pen); bar.append(button(say(t.label), () => { st.mode = 'pens'; persist(); renderBar(); }, { class: 'draw__btn draw__disc', title: say('Show the toolbar'), 'aria-label': say('Show the toolbar') })); return; }
      if (st.mode === 'colour') { for (const c of COLOURS) bar.append(button('', () => { st.colour = c; st.mode = 'pens'; persist(); renderBar(); }, { class: 'draw__swatch', title: c, 'aria-label': c, 'data-c': c })); bar.querySelectorAll('[data-c]').forEach((el) => { el.style.background = el.dataset.c; }); return; }
      if (st.mode === 'presets') {
        for (const p of PRESETS) bar.append(button(say(p.label), () => { st.mode = 'pens'; preset(p.id); }, { title: `${say(p.label)}: ${say(Object.entries(p.sets).map(([k, v]) => `${k} ${v}`).join(', '))}` }));
        bar.append(button(say('Done'), () => { st.mode = 'pens'; renderBar(); }));
        return;
      }
      if (st.mode === 'size') {
        const r = document.createElement('input'); r.type = 'range'; r.min = '0.5'; r.max = '3'; r.step = '0.25'; r.value = String(st.size); r.setAttribute('aria-label', say('Pen size'));
        r.addEventListener('input', () => { st.size = Number(r.value); persist(); });
        bar.append(r, button(say('Done'), () => { st.mode = 'pens'; renderBar(); }));
        return;
      }
      for (const t of tools) {
        const sc = t.key.length === 1 ? t.key.toUpperCase() : t.key;
        bar.append(button(say(t.label), () => { st.pen = t.id; persist(); renderBar(); }, { title: `${say(t.label)} (${sc})`, 'aria-keyshortcuts': sc, 'aria-pressed': String(st.pen === t.id), class: `draw__btn${st.pen === t.id ? ' draw__btn--on' : ''}` }));
      }
      const sw = button('', () => { st.mode = 'colour'; renderBar(); }, { class: 'draw__swatch', title: say('Colour'), 'aria-label': say('Colour') }); sw.style.background = st.colour; bar.append(sw);
      bar.append(button(say('Size'), () => { st.mode = 'size'; renderBar(); }, { title: say('Size') }));
      bar.append(button(say('Presets'), () => { st.mode = 'presets'; renderBar(); }, { title: say('Start from a preset (undoable)') }));
      bar.append(button(say('Undo'), undo, { title: `${say('Undo')} (Ctrl+Z)`, 'aria-keyshortcuts': 'Control+Z' }));
      bar.append(button(say('Redo'), redo, { title: `${say('Redo')} (Ctrl+Shift+Z)`, 'aria-keyshortcuts': 'Control+Shift+Z' }));
      bar.append(button(clearArmed ? say('Press again to clear') : say('Clear'), clear, { class: `draw__btn${clearArmed ? ' draw__btn--danger' : ''}` }));
      bar.append(button('SVG', exportSvg, { title: say('Save as SVG') }));
      for (const s of [1, 2, 3]) bar.append(button(`PNG ${s}x`, () => exportPng(s), { title: say(`Save as PNG at ${s}x`) }));
      bar.append(button('–', () => { st.mode = 'disc'; persist(); renderBar(); }, { title: say('Minimise the toolbar'), 'aria-label': say('Minimise the toolbar') }));
    }
    const snap = () => ({ strokes: st.strokes, paper: st.paper, pen: st.pen, colour: st.colour, size: st.size });
    const restore = (e) => { if (Array.isArray(e)) st.strokes = e; else Object.assign(st, e); };
    function undo() { if (!st.undo.length) return; const e = st.undo.pop(); st.redo.push(Array.isArray(e) ? st.strokes : snap()); restore(e); persist(); renderBar(); draw(); }
    function redo() { if (!st.redo.length) return; const e = st.redo.pop(); st.undo.push(Array.isArray(e) ? st.strokes : snap()); restore(e); persist(); renderBar(); draw(); }
    function preset(id) { st.undo.push(snap()); st.redo = []; Object.assign(st, applyPreset(st, id)); persist(); renderBar(); draw(); }
    function clear() {
      if (!st.strokes.length) return;
      // Two presses within 3 seconds, so saved strokes are never lost by one stray click.
      if (!clearArmed) { clearArmed = setTimeout(() => { clearArmed = 0; renderBar(); }, 3000); renderBar(); return; }
      clearTimeout(clearArmed); clearArmed = 0; commit([]); renderBar();
    }
    function size() { const r = surface.getBoundingClientRect(); return [Math.round(r.width), Math.round(r.height)]; }
    function save(blob, name) { const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = name; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 5000); }
    function exportSvg() { const [w, h] = size(); save(new Blob([toSvg(st.strokes, w, h, opts.background && opts.background())], { type: 'image/svg+xml' }), 'drawing.svg'); }
    function exportPng(scale) {
      const [w, h] = size();
      const img = new Image();
      img.onload = () => { const c = document.createElement('canvas'); c.width = w * scale; c.height = h * scale; const g = c.getContext('2d'); g.scale(scale, scale); g.drawImage(img, 0, 0); c.toBlob((b) => b && save(b, `drawing@${scale}x.png`), 'image/png'); };
      img.src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(toSvg(st.strokes, w, h, opts.background && opts.background()))}`;
    }

    let live = null; let start = null;
    const point = (e) => { const r = surface.getBoundingClientRect(); return { x: e.clientX - r.left, y: e.clientY - r.top, t: e.timeStamp }; };
    surface.addEventListener('pointerdown', (e) => {
      surface.setPointerCapture(e.pointerId);
      const p = point(e); start = p;
      if (st.pen === 'eraser') { st.undo.push(st.strokes); st.redo = []; st.strokes = eraseAt(st.strokes, p.x, p.y, 12 * st.size); draw(); return; }
      live = { pen: st.pen, colour: st.colour, size: st.size, points: [p] };
    });
    surface.addEventListener('pointermove', (e) => {
      if (!start) return;
      let p = point(e);
      if (st.pen === 'eraser') { st.strokes = eraseAt(st.strokes, p.x, p.y, 12 * st.size); draw(); return; }
      if (e.shiftKey) { p = lockPoint(start, p); live.points = [live.points[0], p]; } else live.points.push(p);
      draw();
    });
    const end = () => { if (!start) return; start = null; if (st.pen === 'eraser') { persist(); return; } if (live && live.points.length > 1) commit([...st.strokes, live]); live = null; draw(); };
    surface.addEventListener('pointerup', end); surface.addEventListener('pointercancel', end);
    host.tabIndex = 0;
    host.addEventListener('keydown', (e) => {
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'z') { e.preventDefault(); if (e.shiftKey) redo(); else undo(); return; }
      if (e.ctrlKey || e.metaKey || e.altKey) return;
      const t = tools.find((x) => x.key === e.key.toLowerCase());
      if (t) { e.preventDefault(); st.pen = t.id; persist(); renderBar(); }
    });
    new ResizeObserver(draw).observe(surface);
    renderBar(); draw();
    return { undo, redo, state: () => st };
  }

  root.MaterialDraw = { mount, PENS, PRESETS, DEFAULTS, applyPreset, segmentWidth, lockPoint, eraseAt, toSvg };
})(typeof window !== 'undefined' ? window : globalThis);
