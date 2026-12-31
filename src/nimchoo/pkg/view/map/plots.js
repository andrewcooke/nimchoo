// the plots under the map (map/lines.nim): each of one value, chosen on it, along the distance of the things ticked, a line
// a thing in its colour, from the start of each, or (`align`) one for each time it passes a place, all from there.  They
// share the x axis: the wheel zooms it round the pointer, dragging moves it, a double click shows it all; y fits what is in
// sight.  `turn` changes x from the distance to the time since the start or the place (stops included) and back.
// `timeName` is that of the time among the values (`lines`).  `request(name, some)` gives the lines of a value (a CSV: the distances in km, then a row a thing), of those now ticked or of
// `some` of the things;
// `at(where)` is called as the mouse moves over a plot: `where(thing, from)` is the distance a thing that started, or passed
// the place, at `from` has then (NaN: none; `where` null: the mouse has left).  `before` is what `state()` gave when the page
// was left
function plots(parent, lines, timeName, things, request, at, before) {
  const make = (tag, into, props) => into.appendChild(Object.assign(document.createElement(tag), props));
  const byId = new Map(things.map((t) => [t.id, t]));
  const left = 52, right = 52, top = 6, bottom = 18;             // the margins of the drawing, in pixels
  const near = 12;                                              // how close to a line the mouse is on it, in pixels
  const named = (name) => lines.find((l) => l.name === name);
  let got = new Map();                                          // the name of a value -> its lines, asked for once
  const placedKm = 10;                                          // how much is in sight round a place, at first
  let inTime = !!(before && before.inTime) && !!named(timeName); // whether x is the time, in seconds, or the distance, in km
  let clocks = new Map();                                       // the seconds since the start at each step of a thing's distance, if x is the time
  let full = [0, 1];                                            // the x there are, from the start or the place
  let passes = null;                                            // where each thing passes the place (a Map to distances); null: no place
  let parts = [];                                               // the sectors at the place: { name, on: [{ thing, at (the place), from, to }] }, in km
  let zoom = before && Array.isArray(before.zoom) && before.zoom.length === 2 && before.zoom.every(Number.isFinite) &&
    before.zoom[1] > before.zoom[0] ? before.zoom : null;       // the x in sight (null: all)
  let picked = null;
  let guest = null;                                             // one that is not ticked but drawn for now: { thing, starts }
  let cursorX = null;                                           // the x the mouse is at (null: on no plot)
  let waiting = 0;

  const clockFor = (thing) => (inTime ? clocks.get(thing) : null);
  const setClocks = (rows) => { clocks = new Map(rows.map((r) => [r.thing, clockOf(r)])); };
  const least = () => (inTime ? 10 : 0.1);                      // the shortest x to zoom to
  const inSight = () => (zoom && zoom[0] < full[1] && zoom[1] > full[0] ? zoom : null); // (what there is may not be known yet)
  const span = () => inSight() || full;
  const starts = (thing) => (guest && guest.thing === thing ? guest.starts : passes ? passes.get(thing) || [] : [0]);
  // the rows of a plot: of the things ticked, and of the guest
  const rowsOf = (p) => (!p.data ? [] : guest && p.guest && p.guest.thing === guest.thing && !p.data.some((r) => r.thing === guest.thing) ? p.data.concat(p.guest) : p.data);
  // (along the time the time itself says nothing: the distance is drawn in its place, so that who is ahead is above)
  const isDistance = (line) => inTime && line.name === timeName;
  const unitOf = (line) => (isDistance(line) ? 'km' : line.unit);
  function measure() {
    let low = 0, high = 0.1;
    for (const p of all) for (const r of p.data || []) for (const from of starts(r.thing)) {
      const clock = clockFor(r.thing), x0 = alongAt(clock, from);
      if (Number.isNaN(x0)) continue;
      low = Math.min(low, -x0);
      high = Math.max(high, alongAt(clock, (r.values.length - 1) * r.step) - x0);
    }
    full = [low, high];
  }

  // which plots are folded, remembered by the browser
  const kept = 'nch-map-plots';
  let closed = [];
  try { closed = JSON.parse(localStorage.getItem(kept) || '[]') || []; } catch (e) { /* (no storage: they are open) */ }
  function showFolds() {
    for (const p of all) p.showHead();
    try { localStorage.setItem(kept, JSON.stringify(all.map((p) => p.folded))); } catch (e) { /* (no storage) */ }
  }
  const all = [0, 1].map((k) => {
    const plot = make('div', parent, { className: 'plot' });
    const head = make('button', plot, { type: 'button', className: 'head' });
    const box = make('div', plot, { className: 'body' });
    const choice = make('select', box, { title: 'what is plotted' });
    // its title, with a mark as on the other panels: it points to where the plot opens, or back (they are turned with the text)
    const showHead = () => {
      plot.classList.toggle('folded', p.folded);
      head.setAttribute('aria-expanded', String(!p.folded));
      head.textContent = (p.folded ? '\u25be ' : '\u25b4 ') + (isDistance(p.line) ? 'distance' : p.line.title);
    };
    head.addEventListener('click', () => { p.folded = !p.folded; showFolds(); });
    const names = () => {
      choice.replaceChildren();
      for (const l of lines) make('option', choice, isDistance(l) ? { value: l.name, textContent: 'distance (km)', title: 'the distance ridden' }
        : { value: l.name, textContent: l.title + ' (' + (l.unit === 's' ? 'h:m:s' : l.unit) + ')', title: l.summary });
      if (p) { choice.value = p.line.name; showHead(); }
    };
    let p = null;
    const said = make('span', box, { className: 'said' });
    const canvas = make('canvas', box, {});
    const asked = before && Array.isArray(before.values) ? named(before.values[k]) : undefined;
    const usual = lines.filter((l) => l.shown).concat(lines);
    const cursor = make('div', box, { className: 'cursor', hidden: true });
    const levels = [0, 1].map(() => make('div', box, { className: 'level', hidden: true }));
    const apart = make('div', box, { className: 'apart', hidden: true });
    p = { box, canvas, said, cursor, levels, apart, names, showHead, folded: closed[k] === true, guest: null, drawn: [], lines: document.createElement('canvas'), paint() {}, line: asked || usual[k] || usual[0], data: null, y: null };
    names();
    choice.setAttribute('aria-label', 'what plot ' + (k + 1) + ' shows');
    choice.addEventListener('change', () => { p.line = named(choice.value); showHead(); load(p); });
    return p;
  });

  // the lines of a value, of the things now ticked; those that fail are asked for again the next time
  function linesOf(name) {
    const from = got;
    if (!from.has(name)) {
      from.set(name, things.some((t) => t.shown) ? request(name).then((csv) => linesIn(csv, byId)) : Promise.resolve([]));
      from.get(name).catch(() => from.delete(name));
    }
    return from.get(name);
  }
  function load(p) {
    const name = p.line.name, from = got;
    p.said.textContent = 'loading ...';
    return Promise.all([linesOf(name), inTime ? linesOf(timeName) : null]).then(([data, times]) => {
      if (p.line.name !== name || got !== from) return;         // (something else has been asked for since)
      if (times) setClocks(times);
      p.data = data;
      p.drawnLine = p.line;
      if (guest) loadGuest(p);
      p.said.textContent = data.length ? '' : 'none has it';
      measure();
      redraw();
    }, (e) => {
      if (p.line.name !== name || got !== from) return;
      p.data = null;
      measure();
      redraw();
      p.said.textContent = 'could not load it: ' + e;
    });
  }

  // the line of the guest, for a plot, asked for once
  const guests = new Map();
  function guestRow(name) {
    const { thing } = guest, key = name + '/' + thing.id;
    if (!guests.has(key)) {
      guests.set(key, request(name, [thing]).then((csv) => linesIn(csv, byId)[0]));
      guests.get(key).catch(() => guests.delete(key));
    }
    return guests.get(key);
  }
  function loadGuest(p) {
    const mine = guest, name = p.line.name;
    if (!mine) return;
    Promise.all([guestRow(name), inTime ? guestRow(timeName) : null]).then(([row, time]) => {
      if (guest !== mine || p.line.name !== name) return;
      if (time) clocks.set(time.thing, clockOf(time));
      p.guest = row || null;
      redraw();
    }, (e) => { if (guest === mine) p.said.textContent = 'could not load it: ' + e; });
  }
  // where a sector starts and where it finishes along x, for each time it was ridden: [starts, finishes]
  const endsOf = (s) => ['from', 'to'].map((end) => s.on.map((o) => alongAt(clockFor(o.thing), o[end]) - alongAt(clockFor(o.thing), o.at)).filter((v) => !Number.isNaN(v)));
  // a plot is drawn in two steps: what is slow, its lines, into a picture (when the lines, or what is in sight, are others), and
  // that on the canvas, faded under the one picked out (`p.paint`: as the mouse goes down the list)
  function draw(p) {
    p.paint = () => {};
    const w = p.canvas.clientWidth, h = p.canvas.clientHeight, dense = window.devicePixelRatio || 1;
    if (!w || !h) return;
    p.canvas.width = Math.round(w * dense);
    p.canvas.height = Math.round(h * dense);
    const c = p.canvas.getContext('2d'), lines = p.lines.getContext('2d');
    Object.assign(p.lines, { width: p.canvas.width, height: p.canvas.height });
    for (const each of [c, lines]) each.scale(dense, dense);
    p.y = null;
    p.drawn = [];
    const rows = rowsOf(p);
    if (!rows.length) return;
    const [a, b] = span(), unit = unitOf(p.drawnLine);
    let low = Infinity, high = -Infinity;
    const how = { fromPlace: !!passes && p.drawnLine.fromPlace, asDistance: isDistance(p.drawnLine) };
    const paths = rows.flatMap((r) => starts(r.thing).map((from) => (
      { thing: r.thing, from, path: pathOf(r, clockFor(r.thing), from, [a, b], w - left - right, how) })));
    for (const { path } of paths) for (const [x, v] of path) if (!Number.isNaN(v) && x >= a && x <= b) { low = Math.min(low, v); high = Math.max(high, v); }
    if (low > high) return;
    const pad = (high - low) * 0.05 || 1;
    low -= pad; high += pad;
    const x = (v) => left + (v - a) / (b - a) * (w - left - right);
    const y = (v) => h - bottom - (v - low) / (high - low) * (h - top - bottom);
    p.y = y;
    p.drawn = paths;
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
    // the sectors at the place: of each a bar at the bottom as long as most rode it, a line up from each end (along the time each
    // thing took its own, so the ends are dots on its line, below)
    if (!inTime) parts.forEach((s, k) => {
      const ends = endsOf(s).map((of) => of.sort((m, n) => m - n)[of.length >> 1]), [from, to] = ends.map((v) => x(Math.max(a, Math.min(b, v))));
      c.strokeStyle = '#aaa';
      for (const v of ends) if (v >= a && v <= b) rule(x(v), top, x(v), h - bottom);
      c.fillStyle = '#bbb';
      c.fillRect(from, h - bottom - 3 - 4 * k, to - from, 2);
    });
    if (passes && a <= 0 && b >= 0) { c.strokeStyle = '#888'; rule(x(0), top, x(0), h - bottom); }
    const under = Object.assign(document.createElement('canvas'), { width: p.canvas.width, height: p.canvas.height }); // (the axes, as drawn so far)
    under.getContext('2d').drawImage(p.canvas, 0, 0);
    const whole = (picture, alpha) => { c.save(); c.setTransform(1, 0, 0, 1, 0, 0); c.globalAlpha = alpha; c.drawImage(picture, 0, 0); c.restore(); };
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
    Object.assign(lines, { lineJoin: 'round', lineWidth: 1.3, globalAlpha: alpha });
    for (const q of paths) stroke(lines, q);
    p.paint = () => {
      const mine = picked && paths.some((q) => q.thing === picked);
      c.clearRect(0, 0, w, h);
      whole(under, 1);
      c.save();
      c.beginPath(); c.rect(left, top, w - left - right, h - top - bottom); c.clip();
      c.lineJoin = 'round';
      whole(p.lines, mine ? 0.15 / alpha : 1);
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
    };
    p.paint();
  }
  // (once a frame, however often it is asked for; `lines`: they are others)
  let stale = false;
  function redraw(lines = true) {
    stale ||= lines;
    if (!waiting) waiting = requestAnimationFrame(() => {
      waiting = 0;
      for (const p of all) if (stale) draw(p); else p.paint();
      stale = false;
      showCursor();
    });
  }

  const mouse = (p, e) => {                                        // the x under the mouse
    const box = p.canvas.getBoundingClientRect(), [a, b] = span();
    return { x: a + (e.clientX - box.left - left) / (box.width - left - right) * (b - a), y: e.clientY - box.top, width: box.width - left - right };
  };
  // where the mouse is: a line there on every plot, and from it to the right axis one at the highest line and one at the
  // lowest, with how far apart they are
  function showCursor() {
    const x = cursorX, [a, b] = span(), seen = x !== null && x >= a && x <= b;
    for (const p of all) {
      const w = p.canvas.clientWidth, px = left + (x - a) / (b - a) * (w - left - right);
      p.cursor.hidden = !seen;
      p.cursor.style.left = px + 'px';
      const cut = seen ? p.drawn.map((q) => heightAt(q.path, x)).filter((v) => !Number.isNaN(v)) : [];
      const ends = [cut.reduce((m, v) => Math.max(m, v), -Infinity), cut.reduce((m, v) => Math.min(m, v), Infinity)];
      p.levels.forEach((l, k) => {
        l.hidden = !cut.length;
        if (cut.length) Object.assign(l.style, { left: px + 'px', width: w - right - px + 'px', top: p.y(ends[k]) + 'px' });
      });
      p.apart.hidden = cut.length < 2;
      if (cut.length < 2) continue;
      p.apart.textContent = written(ends[0] - ends[1], unitOf(p.drawnLine));
      Object.assign(p.apart.style, { left: w - right + 4 + 'px', top: (p.y(ends[0]) + p.y(ends[1])) / 2 + 'px' });
    }
  }
  // the mouse is at x (null: it has left): it is shown on every plot, and the distances of the things there are told
  function pointer(x) {
    cursorX = x;
    if (!waiting) showCursor();
    at(x === null ? null : (thing, from) => kmAt(clockFor(thing), x + alongAt(clockFor(thing), from)));
  }
  function look(a, b) {                                         // the x from a to b, within what there is
    const wide = Math.min(b - a, full[1] - full[0]);
    const from = Math.max(full[0], Math.min(a, full[1] - wide));
    zoom = wide >= full[1] - full[0] ? null : [from, from + wide];
    redraw();
  }
  // the two ends of a view, as `to(thing, from, x)` has them for the first thing drawn (as they are, if there is none)
  function converted(ends, to) {
    const first = things.find((t) => t.shown && clocks.has(t) && starts(t).length);
    if (!first) return ends;
    const both = ends.map((x) => to(first, starts(first)[0], x));
    return both.every(Number.isFinite) && both[1] > both[0] ? both : ends;
  }
  let drag = null;
  for (const p of all) {
    p.canvas.addEventListener('wheel', (e) => {
      e.preventDefault();
      const m = mouse(p, e).x, [a, b] = span();
      const k = Math.max(least() / (b - a), Math.pow(1.002, e.deltaY * (e.deltaMode === 1 ? 30 : 1)));
      look(m - (m - a) * k, m + (b - m) * k);
      pointer(mouse(p, e).x);
    }, { passive: false });
    p.canvas.addEventListener('dblclick', () => { zoom = null; redraw(); });
    p.canvas.addEventListener('pointerdown', (e) => { drag = { x: e.clientX, span: span() }; p.canvas.setPointerCapture(e.pointerId); });
    const drop = () => { drag = null; };
    p.canvas.addEventListener('pointerup', drop);
    p.canvas.addEventListener('pointercancel', drop);
    p.canvas.addEventListener('pointermove', (e) => {
      const m = mouse(p, e);
      if (drag) {
        const by = (drag.x - e.clientX) / m.width * (drag.span[1] - drag.span[0]);
        look(drag.span[0] + by, drag.span[1] + by);
        return pointer(mouse(p, e).x);
      }
      pointer(m.x);
      if (!p.y) return;
      let best = null, far = near;
      for (const q of p.drawn) {
        const v = heightAt(q.path, m.x), d = Math.abs(p.y(v) - m.y);
        if (d < far) { far = d; best = { thing: q.thing, v }; }
      }
      p.said.textContent = best ? (inTime ? seconds(m.x) : m.x.toFixed(1) + 'km') + '  ' + written(best.v, unitOf(p.drawnLine)) + '  ' + best.thing.label : '';
    });
    p.canvas.addEventListener('pointerleave', () => { pointer(null); if (p.data && p.data.length) p.said.textContent = ''; });
    new ResizeObserver(() => redraw()).observe(p.canvas);
  }
  return {
    // the things ticked are others: what is drawn stays until their lines are there
    load() { got = new Map(); return Promise.all(all.map(load)); },
    // the plots are all folded, or if they are, all open
    fold() { const any = all.some((p) => !p.folded); for (const p of all) p.folded = any; showFolds(); },
    // draw one that is not ticked too, from these distances, until another is picked out
    visit(thing, from) { guest = { thing, starts: from }; all.forEach(loadGuest); },
    // draw from where each thing passes a place (a Map from things to distances; null: from the starts).  The place is in the
    // middle, with as much round it as was in sight if that was not everything; `keep`: the view stays as it is.  `sectors` are
    // those there, marked (see `parts`); `whole`: they are what is in sight
    align(to, keep, sectors, whole) {
      const was = inSight(), wide = was ? was[1] - was[0] : 0;
      passes = to;
      parts = sectors;
      if (!keep || (!to && zoom && zoom[0] < 0)) zoom = null;
      measure();
      if (!to || keep) return redraw();
      if (whole) {
        const ends = sectors.flatMap((s) => endsOf(s).flat()), from = Math.min(...ends), long = Math.max(...ends) - from;
        if (long > 0) return look(from - 0.05 * long, from + 1.05 * long);
      }
      const [a, b] = wide ? [-wide / 2, wide / 2] : converted([-placedKm / 2, placedKm / 2], (r, from, km) => alongAt(clockFor(r), from + km) - alongAt(clockFor(r), from));
      look(a, b);
    },
    // x is the time in place of the distance, or the distance again; what is in sight of the first thing stays so
    turn() {
      if (!named(timeName)) return;
      const from = got;
      linesOf(timeName).then((times) => {
        if (got !== from) return;
        setClocks(times);
        const seen = zoom && converted(zoom, (r, start, x) => { const c = clockFor(r); return kmAt(c, Math.max(alongAt(c, 0), Math.min(alongAt(c, Infinity), alongAt(c, start) + x))) - start; });
        inTime = !inTime;
        zoom = seen && converted(seen, (r, start, km) => alongAt(clockFor(r), start + km) - alongAt(clockFor(r), start));
        for (const p of all) { p.names(); if (guest) loadGuest(p); }
        measure();
        if (zoom) look(zoom[0], Math.max(zoom[1], zoom[0] + least())); else redraw();
        pointer(null);
      }, (e) => { for (const p of all) p.said.textContent = 'could not load the time: ' + e; });
    },
    pick(t) { if (t !== picked || guest) { const other = !!guest; picked = t; guest = null; redraw(other); } },
    state: () => ({ values: all.map((p) => p.line.name), zoom, inTime })
  };
}
