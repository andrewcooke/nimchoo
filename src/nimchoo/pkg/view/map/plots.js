  // the plots under the map (map/lines.nim): each of one value, chosen on it, along the distance of the things ticked, a line
  // a thing in its colour, from the start of each.  They share the x axis: the wheel zooms it round the pointer, dragging
  // moves it, a double click shows it all; y fits what is in sight.  `request(name)` gives the lines of a value (a CSV: the
  // distances in km, then a row a thing) for the things now ticked; `over(thing)` is called with the one the mouse is
  // nearest (null: none); `before` is what `state()` gave when the page was left
  function plots(parent, lines, things, request, over, before) {
    const make = (tag, into, props) => into.appendChild(Object.assign(document.createElement(tag), props));
    const byId = new Map(things.map((t) => [t.id, t]));
    const left = 52, right = 10, top = 6, bottom = 18;             // the margins of the drawing, in pixels
    const near = 12;                                              // how close to a line the mouse is on it, in pixels
    const named = (name) => lines.find((l) => l.name === name);
    let got = new Map();                                          // the name of a value -> its lines, asked for once
    let full = 1;                                                 // the longest distance there is
    let zoom = before && Array.isArray(before.zoom) && before.zoom.length === 2 && before.zoom.every(Number.isFinite) &&
      before.zoom[1] > before.zoom[0] ? before.zoom : null;       // the distances in sight (null: all)
    let picked = null;
    let waiting = 0;

    const seconds = (v) => {
      const s = Math.round(Math.abs(v)), two = (n) => String(n).padStart(2, '0');
      return (v < 0 ? '-' : '') + (s >= 3600 ? Math.floor(s / 3600) + ':' + two(Math.floor(s / 60) % 60) : Math.floor(s / 60)) + ':' + two(s % 60);
    };
    // the round numbers from a to b, about `n` of them (times: round in minutes and hours)
    function ticks(a, b, n, unit) {
      const least = (b - a) / Math.max(1, n);
      const power = Math.pow(10, Math.floor(Math.log10(least)));
      let step = [1, 2, 5, 10].map((m) => m * power).find((s) => s >= least * 0.999);
      if (unit === 's') step = [1, 2, 5, 10, 30, 60, 120, 300, 600, 1800, 3600, 7200, 18000, 36000].find((s) => s >= least) || 86400;
      const digits = Math.max(0, -Math.floor(Math.log10(step) + 1e-9));
      const all = [];
      for (let k = Math.ceil(a / step - 1e-9); k * step <= b + step * 1e-9; k++)
        all.push({ at: k * step, text: unit === 's' ? seconds(k * step) : (k * step).toFixed(digits) });
      return all;
    }
    function parsed(csv) {
      const rows = csv.trimEnd().split('\n').map((r) => r.split(','));
      const head = rows.shift();
      const step = head.length > 2 ? Number(head[2]) - Number(head[1]) : 1;
      return { step, rows: rows.map((r) => ({
        thing: byId.get(Number(r[0])), values: Float64Array.from(r.slice(1), (v) => (v === '' ? NaN : Number(v)))
      })).filter((r) => r.thing) };
    }
    const span = () => zoom || [0, full];

    const all = [0, 1].map((k) => {
      const box = make('div', parent, { className: 'plot' });
      const choice = make('select', box, { title: 'what is plotted' });
      for (const l of lines) make('option', choice, { value: l.name, textContent: l.unit === 's' ? l.name : l.name + ' (' + l.unit + ')', title: l.summary });
      const said = make('span', box, { className: 'said' });
      const canvas = make('canvas', box, {});
      const asked = before && Array.isArray(before.values) ? named(before.values[k]) : undefined;
      const usual = lines.filter((l) => l.shown).concat(lines);
      const p = { box, canvas, said, line: asked || usual[k] || usual[0], data: null, y: null };
      choice.value = p.line.name;
      choice.setAttribute('aria-label', 'what plot ' + (k + 1) + ' shows');
      choice.addEventListener('change', () => { p.line = named(choice.value); load(p); });
      return p;
    });

    function load(p) {
      const name = p.line.name, from = got;
      p.said.textContent = 'loading ...';
      if (!got.has(name)) got.set(name, things.some((t) => t.shown) ? request(name).then(parsed) : Promise.resolve({ step: 1, rows: [] }));
      return got.get(name).then((data) => {
        if (p.line.name !== name || got !== from) return;         // (something else has been asked for since)
        p.data = data;
        p.drawnLine = p.line;
        p.said.textContent = data.rows.length ? '' : 'none has it';
        full = Math.max(0.1, ...all.flatMap((q) => (q.data ? q.data.rows.map((r) => (r.values.length - 1) * q.data.step) : [])));
        if (zoom && zoom[0] >= full) zoom = null;
        redraw();
      }, (e) => { if (p.line.name === name && got === from) p.said.textContent = 'could not load it: ' + e; });
    }

    function draw(p) {
      const w = p.canvas.clientWidth, h = p.canvas.clientHeight, dense = window.devicePixelRatio || 1;
      if (!w || !h) return;
      p.canvas.width = Math.round(w * dense);
      p.canvas.height = Math.round(h * dense);
      const c = p.canvas.getContext('2d');
      c.scale(dense, dense);
      p.y = null;
      if (!p.data || !p.data.rows.length) return;
      const [a, b] = span(), step = p.data.step, unit = p.drawnLine.unit;
      // (as many values to a point as there are to a pixel, their mean; the groups stay the same as the view moves)
      const group = Math.max(1, Math.floor((b - a) / step / (w - left - right)));
      const first = Math.max(0, Math.floor(a / step / group) - 1);
      let low = Infinity, high = -Infinity;
      const paths = p.data.rows.map((r) => {
        const path = [], last = Math.min(Math.ceil((r.values.length - 1) / group), Math.ceil(b / step / group) + 1);
        for (let g = first; g <= last; g++) {
          let sum = 0, n = 0;
          for (let i = g * group; i < (g + 1) * group && i < r.values.length; i++) if (!Number.isNaN(r.values[i])) { sum += r.values[i]; n++; }
          const x = (g * group + (group - 1) / 2) * step, v = n ? sum / n : NaN;
          path.push([x, v]);
          if (n && x >= a && x <= b) { low = Math.min(low, v); high = Math.max(high, v); }
        }
        return { thing: r.thing, path };
      });
      if (low > high) return;
      const pad = (high - low) * 0.05 || 1;
      low -= pad; high += pad;
      const x = (v) => left + (v - a) / (b - a) * (w - left - right);
      const y = (v) => h - bottom - (v - low) / (high - low) * (h - top - bottom);
      p.y = y;
      c.font = '11px system-ui, sans-serif';
      c.lineWidth = 1;
      c.strokeStyle = '#e4e4e4';
      c.fillStyle = '#555';
      const rule = (x0, y0, x1, y1) => { c.beginPath(); c.moveTo(x0, y0); c.lineTo(x1, y1); c.stroke(); };
      c.textAlign = 'right'; c.textBaseline = 'middle';
      for (const t of ticks(low, high, (h - top - bottom) / 28, unit)) { rule(left, y(t.at), w - right, y(t.at)); c.fillText(t.text, left - 5, y(t.at)); }
      c.textAlign = 'center'; c.textBaseline = 'top';
      const along = ticks(a, b, (w - left - right) / 80, 'km');
      along.forEach((t, i) => { rule(x(t.at), top, x(t.at), h - bottom); c.fillText(t.text + (i === along.length - 1 ? 'km' : ''), Math.min(x(t.at), w - 14), h - bottom + 4); });
      c.save();
      c.beginPath(); c.rect(left, top, w - left - right, h - top - bottom); c.clip();
      c.lineJoin = 'round';
      const mine = picked && paths.some((q) => q.thing === picked);
      const stroke = (q) => {
        c.strokeStyle = q.thing.colour || '#475569';
        c.beginPath();
        let on = false;
        for (const [px, v] of q.path) {
          if (Number.isNaN(v)) { on = false; continue; }
          if (on) c.lineTo(x(px), y(v)); else c.moveTo(x(px), y(v));
          on = true;
        }
        c.stroke();
      };
      c.lineWidth = 1.3;
      c.globalAlpha = mine ? 0.15 : Math.max(0.25, Math.min(0.9, 20 / paths.length));
      for (const q of paths) if (!(mine && q.thing === picked)) stroke(q);
      if (mine) { c.globalAlpha = 1; c.lineWidth = 2.5; stroke(paths.find((q) => q.thing === picked)); }
      c.restore();
    }
    // (once a frame, however often it is asked for)
    function redraw() {
      if (!waiting) waiting = requestAnimationFrame(() => { waiting = 0; all.forEach(draw); });
    }

    const at = (p, e) => {                                        // the distance under the mouse
      const box = p.canvas.getBoundingClientRect(), [a, b] = span();
      return { x: a + (e.clientX - box.left - left) / (box.width - left - right) * (b - a), y: e.clientY - box.top, width: box.width - left - right };
    };
    function look(a, b) {                                         // the distances a to b, within what there is
      const wide = Math.min(b - a, full);
      const from = Math.max(0, Math.min(a, full - wide));
      zoom = wide >= full ? null : [from, from + wide];
      redraw();
    }
    let drag = null;
    for (const p of all) {
      p.canvas.addEventListener('wheel', (e) => {
        e.preventDefault();
        const m = at(p, e).x, [a, b] = span();
        const k = Math.max(0.1 / (b - a), Math.pow(1.002, e.deltaY * (e.deltaMode === 1 ? 30 : 1)));
        look(m - (m - a) * k, m + (b - m) * k);
      }, { passive: false });
      p.canvas.addEventListener('dblclick', () => { zoom = null; redraw(); });
      p.canvas.addEventListener('pointerdown', (e) => { drag = { x: e.clientX, span: span() }; p.canvas.setPointerCapture(e.pointerId); });
      const drop = () => { drag = null; };
      p.canvas.addEventListener('pointerup', drop);
      p.canvas.addEventListener('pointercancel', drop);
      p.canvas.addEventListener('pointermove', (e) => {
        const m = at(p, e);
        if (drag) {
          const by = (drag.x - e.clientX) / m.width * (drag.span[1] - drag.span[0]);
          return look(drag.span[0] + by, drag.span[1] + by);
        }
        if (!p.y) return;
        let best = null, far = near;
        const i = Math.round(m.x / p.data.step);
        for (const r of p.data.rows) {
          const v = r.values[i];
          if (v === undefined || Number.isNaN(v)) continue;
          const d = Math.abs(p.y(v) - m.y);
          if (d < far) { far = d; best = { r, v }; }
        }
        if ((best ? best.r.thing : null) !== picked) over(best ? best.r.thing : null);
        const unit = p.drawnLine.unit;
        p.said.textContent = best ? (i * p.data.step).toFixed(1) + 'km  ' + (unit === 's' ? seconds(best.v) : best.v + unit) + '  ' + best.r.thing.label : '';
      });
      p.canvas.addEventListener('pointerleave', () => { if (p.data && p.data.rows.length) p.said.textContent = ''; if (picked) over(null); });
      new ResizeObserver(redraw).observe(p.canvas);
    }
    return {
      // the things ticked are others: what is drawn stays until their lines are there
      load() { got = new Map(); return Promise.all(all.map(load)); },
      pick(t) { if (t !== picked) { picked = t; redraw(); } },
      state: () => ({ values: all.map((p) => p.line.name), zoom })
    };
  }
