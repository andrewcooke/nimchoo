// The plots under the map: each of one value, chosen on it, along the distance or the time of the things compared, a
// line a thing in its colour, from the start of each, or one for each time it passes the place.  They share the x axis:
// the wheel zooms it round the pointer, dragging moves it, a double click shows it all; y fits what is in sight.  They
// draw what they are given (`draw`: the state, what is compared and the one thing that is not ticked but shown for now)
// and keep nothing of it: what the mouse does is told to `change`.  `values` are those there are (map/lines.nim), of
// which `timeName` is the time; `store` has their lines
function plots(parent, values, timeName, store, change) {
  const make = (tag, into, props) => into.appendChild(Object.assign(document.createElement(tag), props));
  const left = 52, right = 52, top = 6, bottom = 18;             // the margins of the drawing, in pixels
  const near = 12;                                                // how close to a line the mouse is on it, in pixels
  const named = (name) => values.find((l) => l.name === name);
  let state = null, shown = null, drawn = [];                  // as last given; and the things that are drawn, the guest too

  const clockFor = (thing) => (state.inTime ? store.clock(thing) : null);
  // (along the time the time itself says nothing: the distance is drawn in its place, so that who is ahead is above)
  const isDistance = (value) => state.inTime && value.name === timeName;
  const unitOf = (value) => (isDistance(value) ? 'km' : value.unit);
  const full = onChange((version, names, inTime, shown) => fullOf(names.flatMap((name) => store.lines(name, shown.ticked)), shown.starts, clockFor));
  const all = () => full(store.version, state.values, state.inTime, shown);
  const span = () => spanOf(state.zoom, all(), !!shown.passes);

  // which plots are folded, remembered by the browser
  const kept = 'nch-map-plots';
  let closed = [];
  try { closed = JSON.parse(localStorage.getItem(kept) || '[]') || []; } catch (e) { /* (no storage: they are open) */ }
  function showFolds() {
    for (const p of both) p.showHead();
    try { localStorage.setItem(kept, JSON.stringify(both.map((p) => p.folded))); } catch (e) { /* (no storage) */ }
  }
  const both = [0, 1].map((k) => {
    const plot = make('div', parent, { className: 'plot' });
    const head = make('button', plot, { type: 'button', className: 'head' });
    const box = make('div', plot, { className: 'body' });
    const choice = make('select', box, { title: 'what is plotted' });
    choice.setAttribute('aria-label', 'what plot ' + (k + 1) + ' shows');
    choice.addEventListener('change', () => change({ values: state.values.map((name, i) => (i === k ? choice.value : name)) }));
    const said = make('span', box, { className: 'said' });
    const p = {
      canvas: make('canvas', box, {}), folded: closed[k] === true,
      cursor: make('div', box, { className: 'cursor', hidden: true }),
      levels: [0, 1].map(() => make('div', box, { className: 'level', hidden: true })),
      apart: make('div', box, { className: 'apart', hidden: true }),
      value: null,                                                // the value drawn: the one chosen, once its lines are there
      picture: { paths: [], y: null, paint() {} },                // what is drawn (`pictureOf`)
      chosen: () => named(state.values[k]),
      // its title, with a mark as on the other panels: it points to where the plot opens, or back (they are turned with
      // the text)
      showHead() {
        plot.classList.toggle('folded', p.folded);
        head.setAttribute('aria-expanded', String(!p.folded));
        head.textContent = (p.folded ? '\u25be ' : '\u25b4 ') + (isDistance(p.chosen()) ? 'distance' : p.chosen().title);
      },
      names: onChange((inTime, name) => {
        choice.replaceChildren();
        for (const l of values) make('option', choice, isDistance(l) ? { value: l.name, textContent: 'distance (km)', title: 'the distance ridden' }
          : { value: l.name, textContent: l.title + ' (' + (l.unit === 's' ? 'h:m:s' : l.unit) + ')', title: l.summary });
        choice.value = name;
        p.showHead();
      }),
      // at the top: how the lines are coming, or if they are all there, what the mouse is on
      status: '', readout: '',
      say(what) { Object.assign(p, what); said.textContent = p.status || p.readout; },
      picturedOf: onChange((...of) => pictureOf(p, ...of)),
      paint: onChange((picture, picked) => picture.paint(picked))
    };
    head.addEventListener('click', () => { p.folded = !p.folded; showFolds(); });
    return p;
  });

  // a plot is drawn in two steps: what is slow, its lines, into a picture (when they, or what is in sight, are others),
  // and that on the canvas, faded under the one picked out (`paint`: as the mouse goes down the list).  It is { paths
  // (of each thing from each place: { thing, from, path }), y (where a value is; null: nothing is drawn), paint }
  function pictureOf(p, version, value, things, shown, inTime, a, b, w, h, dense) {
    const none = { paths: [], y: null, paint() {} };
    if (!w || !h) return none;
    p.canvas.width = Math.round(w * dense);
    p.canvas.height = Math.round(h * dense);
    const rows = value ? store.lines(value.name, things) : [];
    if (!rows.length) return none;
    const { passes, parts, starts } = shown, unit = unitOf(value);
    let low = Infinity, high = -Infinity;
    const how = { fromPlace: !!passes && value.fromPlace, asDistance: isDistance(value) };
    const paths = rows.flatMap((r) => starts(r.thing).map((from) => (
      { thing: r.thing, from, path: pathOf(r, clockFor(r.thing), from, [a, b], w - left - right, how) })));
    for (const { path } of paths) for (const [x, v] of path) if (!Number.isNaN(v) && x >= a && x <= b) { low = Math.min(low, v); high = Math.max(high, v); }
    if (low > high) return none;
    const another = () => {
      const canvas = Object.assign(document.createElement('canvas'), { width: p.canvas.width, height: p.canvas.height });
      const on = canvas.getContext('2d');
      on.scale(dense, dense);
      return { canvas, on };
    };
    const { canvas: axes, on: c } = another(), { canvas: lines, on: l } = another();
    const pad = (high - low) * 0.05 || 1;
    low -= pad; high += pad;
    const x = (v) => left + (v - a) / (b - a) * (w - left - right);
    const y = (v) => h - bottom - (v - low) / (high - low) * (h - top - bottom);
    c.font = '11px system-ui, sans-serif';
    c.lineWidth = 1;
    c.strokeStyle = '#e4e4e4';
    c.fillStyle = '#555';
    const rule = (x0, y0, x1, y1) => { c.beginPath(); c.moveTo(x0, y0); c.lineTo(x1, y1); c.stroke(); };
    c.textAlign = 'right'; c.textBaseline = 'middle';
    for (const t of ticks(low, high, (h - top - bottom) / 28, unit)) { rule(left, y(t.at), w - right, y(t.at)); c.fillText(t.text, left - 5, y(t.at)); }
    c.textAlign = 'center'; c.textBaseline = 'top';
    const along = ticks(a, b, (w - left - right) / 80, inTime ? 's' : 'km');
    along.forEach((t, i) => { rule(x(t.at), top, x(t.at), h - bottom); c.fillText(t.text + (i === along.length - 1 && !inTime ? 'km' : ''), Math.min(x(t.at), w - 14), h - bottom + 4); });
    // the sectors at the place: of each a bar at the bottom as long as most rode it, a line up from each end (along the
    // time each thing took its own, so the ends are dots on its line, below)
    if (!inTime) parts.forEach((s, k) => {
      const ends = endsOf(s, clockFor).map((of) => of.sort((m, n) => m - n)[of.length >> 1]), [from, to] = ends.map((v) => x(Math.max(a, Math.min(b, v))));
      c.strokeStyle = '#aaa';
      for (const v of ends) if (v >= a && v <= b) rule(x(v), top, x(v), h - bottom);
      c.fillStyle = '#bbb';
      c.fillRect(from, h - bottom - 3 - 4 * k, to - from, 2);
    });
    if (passes && a <= 0 && b >= 0) { c.strokeStyle = '#888'; rule(x(0), top, x(0), h - bottom); }
    const alpha = Math.max(0.25, Math.min(0.9, 20 / paths.length));
    const stroke = (on, q) => {
      on.strokeStyle = q.thing.colour;
      on.beginPath();
      let drawing = false;
      for (const [px, v] of q.path) {
        if (Number.isNaN(v)) { drawing = false; continue; }
        if (drawing) on.lineTo(x(px), y(v)); else on.moveTo(x(px), y(v));
        drawing = true;
      }
      on.stroke();
    };
    Object.assign(l, { lineJoin: 'round', lineWidth: 1.3, globalAlpha: alpha });
    for (const q of paths) stroke(l, q);
    function paint(picked) {
      const c = p.canvas.getContext('2d'), mine = picked && paths.some((q) => q.thing === picked);
      const whole = (picture, alpha) => { c.save(); c.setTransform(1, 0, 0, 1, 0, 0); c.globalAlpha = alpha; c.drawImage(picture, 0, 0); c.restore(); };
      c.setTransform(dense, 0, 0, dense, 0, 0);
      c.clearRect(0, 0, w, h);
      whole(axes, 1);
      c.save();
      c.beginPath(); c.rect(left, top, w - left - right, h - top - bottom); c.clip();
      c.lineJoin = 'round';
      whole(lines, mine ? 0.15 / alpha : 1);
      if (mine) { c.lineWidth = 2.5; for (const q of paths) if (q.thing === picked) stroke(c, q); }
      if (inTime) for (const s of parts) for (const o of s.on) for (const q of paths) if (q.thing === o.thing && q.from === o.at) {
        c.globalAlpha = mine && q.thing !== picked ? 0.15 : 1;
        c.fillStyle = q.thing.colour;
        for (const km of [o.from, o.to]) {
          const at = alongAt(clockFor(o.thing), km) - alongAt(clockFor(o.thing), o.at), v = heightAt(q.path, at);
          if (!Number.isNaN(v)) { c.beginPath(); c.arc(x(at), y(v), 3.5, 0, 2 * Math.PI); c.fill(); }
        }
      }
      c.restore();
    }
    return { paths, y, paint };
  }

  // what is given is drawn once a frame, however often it is given; the lines that are not there yet are asked for
  const listed = onChange((ticked, guest) => (guest ? ticked.concat(guest) : ticked));
  const asked = onChange((names, inTime, things) => { for (const name of new Set(names.concat(inTime ? timeName : []))) store.want(name, things); });
  let waiting = 0;
  function redraw() {
    if (!waiting) waiting = requestAnimationFrame(() => {
      waiting = 0;
      if (!state) return;
      const [a, b] = span();
      for (const p of both) {
        const value = p.chosen(), needed = [value.name].concat(state.inTime ? timeName : []);
        const why = needed.map(store.failure).find((w) => w), late = !why && needed.some((name) => store.waiting(name, drawn));
        if (!late || !p.value || store.lines(value.name, drawn).length) p.value = value; // (else what is drawn stays until there is another)
        p.say({ status: why ? 'could not load it: ' + why : late ? 'loading ...' : store.lines(value.name, drawn).length ? '' : 'none has it' });
        p.picture = p.picturedOf(store.version, p.value, drawn, shown, state.inTime, a, b, p.canvas.clientWidth, p.canvas.clientHeight, window.devicePixelRatio || 1);
        p.paint(p.picture, state.over);
      }
      showCursor();
    });
  }

  const mouse = (p, e) => {                                        // the x under the mouse
    const box = p.canvas.getBoundingClientRect(), [a, b] = span();
    return { x: a + (e.clientX - box.left - left) / (box.width - left - right) * (b - a), y: e.clientY - box.top, width: box.width - left - right };
  };
  // where the mouse is, or what is played: a line there on every plot, and from it to the right axis one at the highest
  // line and one at the lowest, with how far apart they are
  function showCursor() {
    const x = markedAt(state), [a, b] = span(), seen = x !== null && x >= a && x <= b;
    for (const p of both) {
      const w = p.canvas.clientWidth, px = left + (x - a) / (b - a) * (w - left - right);
      p.cursor.hidden = !seen;
      p.cursor.style.left = px + 'px';
      const cut = seen ? p.picture.paths.map((q) => heightAt(q.path, x)).filter((v) => !Number.isNaN(v)) : [];
      const ends = [cut.reduce((m, v) => Math.max(m, v), -Infinity), cut.reduce((m, v) => Math.min(m, v), Infinity)];
      p.levels.forEach((l, k) => {
        l.hidden = !cut.length;
        if (cut.length) Object.assign(l.style, { left: px + 'px', width: w - right - px + 'px', top: p.picture.y(ends[k]) + 'px' });
      });
      p.apart.hidden = cut.length < 2;
      if (cut.length < 2) continue;
      p.apart.textContent = written(ends[0] - ends[1], unitOf(p.value));
      Object.assign(p.apart.style, { left: w - right + 4 + 'px', top: (p.picture.y(ends[0]) + p.picture.y(ends[1])) / 2 + 'px' });
    }
  }
  const least = () => (state.inTime ? 10 : 0.1);                  // the shortest x to zoom to
  function look(a, b) {                                           // the x from a to b, within what there is
    const there = all();
    change({ zoom: b - a >= there[1] - there[0] ? null : spanOf([a, b], there, true) });
  }
  let drag = null;
  for (const p of both) {
    const pointer = (e) => change({ cursor: mouse(p, e).x });
    p.canvas.addEventListener('wheel', (e) => {
      e.preventDefault();
      const m = mouse(p, e).x, [a, b] = span();
      const k = Math.max(least() / (b - a), Math.pow(1.002, e.deltaY * (e.deltaMode === 1 ? 30 : 1)));
      look(m - (m - a) * k, m + (b - m) * k);
      pointer(e);
    }, { passive: false });
    p.canvas.addEventListener('dblclick', () => change({ zoom: null }));
    p.canvas.addEventListener('pointerdown', (e) => { drag = { x: e.clientX, span: span() }; p.canvas.setPointerCapture(e.pointerId); });
    const drop = () => { drag = null; };
    p.canvas.addEventListener('pointerup', drop);
    p.canvas.addEventListener('pointercancel', drop);
    p.canvas.addEventListener('pointermove', (e) => {
      const m = mouse(p, e);
      if (drag) {
        const by = (drag.x - e.clientX) / m.width * (drag.span[1] - drag.span[0]);
        look(drag.span[0] + by, drag.span[1] + by);
        return pointer(e);
      }
      pointer(e);
      let best = null, far = near;
      for (const q of p.picture.paths) {
        const v = heightAt(q.path, m.x), d = Math.abs(p.picture.y(v) - m.y);
        if (d < far) { far = d; best = { thing: q.thing, v }; }
      }
      p.say({ readout: best ? (state.inTime ? seconds(m.x) : m.x.toFixed(1) + 'km') + '  ' + written(best.v, unitOf(p.value)) + '  ' + best.thing.label : '' });
    });
    p.canvas.addEventListener('pointerleave', () => { change({ cursor: null }); p.say({ readout: '' }); });
    new ResizeObserver(redraw).observe(p.canvas);
  }
  return {
    draw(...given) {
      let guest = null;
      [state, shown, guest] = given;
      drawn = listed(shown.ticked, guest);
      for (const p of both) p.names(state.inTime, p.chosen().name);
      asked(state.values, state.inTime, drawn);
      redraw();
    },
    // the x in sight (null: the lines are not there yet, to say what there is)
    span: () => (state.values.concat(timeName).some((name) => store.waiting(name, drawn)) ? null : span()),
    // the same, or null if that is all there is
    sight() { const x = span(); return x === all() ? null : x; },
    // the plots are all folded, or if they are, all open
    fold() { const any = both.some((p) => !p.folded); for (const p of both) p.folded = any; showFolds(); }
  };
}
