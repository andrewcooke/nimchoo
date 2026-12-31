// The page of the map: the map itself (Leaflet), what is asked of the program, the lists, the keys, and what the mouse does on the
// map.  It runs after the other scripts, in one with them, and `page` is what the program gives it (view/map/page.nim).
const caption = document.getElementById('caption');
let where = '';                                                 // where the pointer is, or was last (so that what is under it stays)
const map = L.map('map', { preferCanvas: true });
new ResizeObserver(() => map.invalidateSize()).observe(document.getElementById('map')); // (the window is another size)
L.tileLayer(page.tiles, {
  maxZoom: 19,
  attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'
}).addTo(map);
// as a position is typed: latitude, longitude, in degrees
map.on('mousemove', (e) => { where = e.latlng.lat.toFixed(5) + ',' + e.latlng.wrap().lng.toFixed(5); say(); });
// the metres a pixel is across, at a zoom and a latitude (the map's tiles are 256 pixels wide at zoom 0)
const metresPerPixel = (zoom, lat) => 156543.03392 * Math.cos(lat * Math.PI / 180) / Math.pow(2, zoom);

// corner cutting (Chaikin): each corner is replaced by two points a quarter of the way along each side, again and again, so
// that a polyline becomes a smooth curve that stays close to it (it never swings out past a corner, as some splines do).  The
// ends stay where they are
function smoothPath(points, rounds) {
  let p = points;
  for (let r = 0; r < rounds && p.length > 2; r++) {
    const q = [p[0]];
    for (let i = 0; i + 1 < p.length; i++) {
      const a = p[i], b = p[i + 1];
      q.push(a.map((v, k) => 0.75 * v + 0.25 * b[k]));
      q.push(a.map((v, k) => 0.25 * v + 0.75 * b[k]));
    }
    q.push(p[p.length - 1]);
    p = q;
  }
  return p;
}

const { style, look, things, selection } = page;                // (map-style.json; the colours; the activities, a box each; the mark)

// what is kept when the page is loaded again (in this tab: `sessionStorage`), as the selection may be another then: which
// things are not ticked, new ones being ticked (and all, if none would be), where the map is, what is plotted, the
// place compared at, and what is ticked in the lists of the climbs and segments.  In another database (made again by an
// import) the numbers are of other things
const kept = 'nch-map', database = selection.split('-')[0]; // (`command.selectionMark`)
let before = {};
try { before = JSON.parse(sessionStorage.getItem(kept) || '{}') || {}; } catch (e) { /* (no storage: the defaults) */ }
if (before.database !== database) for (const numbers of ['off', 'offPlaces', 'sector']) delete before[numbers];
const off = new Set(Array.isArray(before.off) ? before.off : []);
for (const t of things) t.shown = !off.has(t.id);
if (!things.some((t) => t.shown)) for (const t of things) t.shown = true;
function keep() {
  const c = map.getCenter(), at = seen ? [c.lat, c.lng, map.getZoom()] : before.view; // (what is there before anything is drawn is no view)
  try {
    sessionStorage.setItem(kept, JSON.stringify(
      { database, off: things.filter((t) => !t.shown).map((t) => t.id), view: at, plots: under ? under.state() : before.plots, place, sector: wanted, offPlaces: [...offPlaces], applied: [...applied] }));
  } catch (e) { /* (no storage: it just does not keep them) */ }
}
window.addEventListener('pagehide', keep);
// what the mouse is over in the list is picked out on the map and the plots (null: nothing is); not what it is over there, as
// what is drawn would change with every move.  One that is not ticked is drawn while the mouse is on it: on the map at once,
// on the plots a moment after, so that a mouse passing down the list asks for nothing
let under = null;                                               // the plots, if there are values to plot
function over(t) {
  picked = t;
  guest = t && !t.shown && allPaths.has(t) ? { t, path: allPaths.get(t), from: passes ? passing(allPaths.get(t), place) : [0] } : null;
  guestRoute.clearLayers();
  lookOfRoutes();
  if (guest) guestRoute.addLayer(routeOf(guest.path, { color: t.colour, weight: style.picked_weight, interactive: false }));
  under.pick(t);
  showDiscs();
  clearTimeout(over.waiting);
  if (guest) over.waiting = setTimeout(() => { if (picked === t && guest) under.visit(t, guest.from); }, 100);
}

// --- the place the things are compared at: a click on a route is where, and the way most go there; the plots are drawn from
// it, and a triangle marks it.  What of the climbs and segments selected is there is marked on the plots; with shift only the
// attempts on one of them are compared, the way it is ridden (again: on the next).  `r` is the other way, if any go it; a click away from every route is no place again.  The
// place is kept while nothing ticked passes it (the plots are then from the starts).  With the mouse on a plot, a disc is
// where each thing is at that distance, or time
const onPlace = 12;                                             // how near a route a click is on it, in pixels
const isAt = (p) => !!p && Number.isFinite(p.lat) && Number.isFinite(p.lon);
let place = isAt(before.place) && isAt(before.place.before) && isAt(before.place.after) ? before.place : null;
let allPaths = new Map();                                       // where each went (`pathsOf`),
let paths = new Map();                                          // and those ticked, in the order of the list
let allPlaces = [];                                             // the climbs and segments selected, as the program gives them
let sectors = new Map();                                        // and those that any ticked was on (`sectorsOf`)
let wanted = typeof before.sector === 'string' ? before.sector : null; // the one whose attempts are compared, by its number,
let sector = null;                                              // and itself, if any attempt on it is there (null: all that pass)
const offPlaces = new Set(Array.isArray(before.offPlaces) ? before.offPlaces : []); // those not ticked in their lists
const applied = new Set(Array.isArray(before.applied) ? before.applied : []);       // and the kinds whose list is applied
const there = () => new Map([...sectors].filter(([id, s]) => applied.has(s.kind) && !offPlaces.has(id)));
// the routes: a line each, all in one colour, but faint while parts of them are picked out; the one that the mouse is on in the
// list on top, in its colour there, and the others faded
const routes = new Map(), made = new Map();                     // those ticked; and every one made so far, as making them is slow
// (Leaflet works on every point of a line whenever the map moves, so it is given only what is seen; and corners are cut only
// where that can be seen, near by, where few points are in sight)
const nearM = 6;                                                // near by: a pixel is less than this, in metres
function show(line) {
  const b = map.getBounds().pad(0.2), size = metresPerPixel(map.getZoom(), map.getCenter().lat), near = size < nearM;
  const lines = seenOf(line.pieces, near ? 0 : size / 2, { south: b.getSouth(), west: b.getWest(), north: b.getNorth(), east: b.getEast() });
  return line.setLatLngs(near ? lines.map((l) => smoothPath(l, style.smooth_rounds)) : lines);
}
const lineOf = (pieces, how) => show(Object.assign(L.polyline([], how), { pieces }));
const routeOf = (path, how) => lineOf(piecesOf(path), how);
map.on('moveend', () => {
  for (const line of [...routes.values(), ...guestRoute.getLayers(), ...(parts ? parts.getLayers() : [])]) if (line.pieces) show(line);
});
function drawRoutes() {
  for (const [t, line] of routes) if (!paths.has(t)) { line.remove(); routes.delete(t); }
  for (const [t, path] of paths) if (!routes.has(t)) {
    if (!made.has(t)) made.set(t, routeOf(path, {}).bindTooltip(document.createTextNode(t.name), { sticky: true }));
    routes.set(t, show(made.get(t)).addTo(map));
  }
}
function lookOfRoutes() {
  for (const [t, line] of routes) line.setStyle(
    t === picked ? { color: t.colour, weight: style.picked_weight, opacity: style.opacity }
      : { color: parts ? look['route+ctxt'] : look.route, weight: style.route_weight, opacity: picked ? style.others_opacity : style.opacity });
  if (parts) { parts.setStyle({ opacity: picked ? style.others_opacity : style.opacity }); parts.bringToFront(); }
  if (routes.has(picked)) routes.get(picked).bringToFront();
}
// the parts of the rides on some of them, with their gates, as a layer: on the map over the routes, which are faint while it is.
// They are the one that the mouse is on in the lists, alone (`pointed`); else the one compared; else what is ticked in the
// lists that are applied; if that is nothing, none (null), and no part of a route is more than another
let pointed = null, standing = null, parts = null;
function drawPlaces(some) {
  const roads = partsOn(paths, some).map((piece) => lineOf([piece], { color: look.route, weight: style.route_weight, interactive: false }));
  const gates = some.flatMap((s) => s.gates.map((g, i) => L.polyline(g, { color: i ? look.finish : look.start, weight: style.gate_weight, interactive: false })));
  return L.featureGroup([...roads, ...gates]);
}
function showPlaces() {
  if (parts) parts.remove();
  parts = pointed ? drawPlaces([pointed]) : standing;
  if (parts) {
    for (const line of parts.getLayers()) if (line.pieces) show(line); // (the map may have moved since they were made)
    parts.addTo(map);
  }
  lookOfRoutes();
}
function changedPlaces() {
  const some = sector ? [sector] : [...there().values()];
  standing = some.length ? drawPlaces(some) : null;
  showPlaces();
}
let passes = null;                                              // where each passes the place, if any does
let others = false;                                             // whether any goes the other way
let picked = null;                                              // what the mouse is on in the list,
let guest = null;                                               // and if that is not ticked, its path and where it is compared from
const guestRoute = L.layerGroup().addTo(map);
let cursorAt = null;                                            // with the mouse on a plot, the distance of each thing there (`plots`, `at`)
let placeNote = '';
map.createPane('discs').style.pointerEvents = 'none';
map.getPane('discs').style.zIndex = 620;                       // (over what is drawn, and the triangle)
const discsOn = L.canvas({ pane: 'discs' });
const discs = L.layerGroup().addTo(map);
const mark = L.layerGroup().addTo(map);
function comparedAt(p, keepView, id = null) {
  place = p;
  wanted = id;
  const passed = new Map(), on = sectors.get(id);
  if (p) for (const [t, path] of paths) { const kms = passing(path, p); if (kms.length) passed.set(t, kms); }
  const attempts = new Map([...passed].map(([t, kms]) => [t, on ? kms.filter((km) => stretchAt(on, t, km)) : []]).filter(([, kms]) => kms.length));
  sector = attempts.size ? on : null;
  const found = sector ? attempts : passed;
  // the parts of the sectors there: of each, where the passes of it are, and its ends
  const parts = [...sector ? [sector] : there().values()].map((s) => ({ name: s.name, on: [...found].flatMap(([thing, kms]) =>
    kms.flatMap((at) => { const st = stretchAt(s, thing, at); return st ? [{ thing, at, from: st[0], to: st[1] }] : []; })) })).filter((s) => s.on.length);
  others = !!p && [...paths.values()].some((path) => passing(path, reversed(p)).length);
  passes = found.size ? found : null;
  under.align(passes, keepView, parts, !!sector);
  if (guest) over(picked);                                      // (it is compared from there too)
  mark.clearLayers();
  if (passes) mark.addLayer(L.marker([p.lat, p.lon], { interactive: false, keyboard: false, icon: L.divIcon({
    className: 'place', iconSize: [28, 28], html: '<svg viewBox="-14 -14 28 28" width="28" height="28"><path fill="' + look.focus + '" d="M0,-13 L8,10 L-8,10 Z" transform="rotate(' +
      (Math.atan2(p.east, p.north) * 180 / Math.PI).toFixed(1) + ')"/></svg>' }) }));
  const some = found.size + ' of ' + paths.size + ' activities', times = [...found.values()].flat().length;
  placeNote = !passes ? '' : 'compared at \u25b6\ufe0e' + (sector ? ' on ' + sector.name + ': ' + (times === 1 ? '1 attempt' : times + ' attempts') + ' by ' + some
    : ': ' + some + (parts.length ? ', on ' + parts.map((s) => s.name).join(', ') + ' (shift-click: only its attempts)' : '')) + (others ? ' (r to reverse)' : '');
  say();
  showDiscs();
  changedPlaces();
}
// --- the lists of the climbs and of the segments, those most ridden first: the mouse over one shows it alone
const placeLists = new Map();                                   // the panel of each kind
function listPlaces() {
  for (const s of sectors.values()) s.shown = !offPlaces.has(s.id);
  for (const kind of new Set([...placeLists.keys(), ...[...sectors.values()].map((s) => s.kind)])) {
    if (!placeLists.has(kind)) placeLists.set(kind, controls({ parent: lists, kept: 'nch-map-' + kind, folded: true, among: oneOpen }));
    const mine = [...sectors.values()].filter((s) => s.kind === kind).sort((a, b) => b.of.size - a.of.size || a.name.localeCompare(b.name));
    placeLists.get(kind).things(kind.replace(/s$/, '') + ' filters', mine, () => {
      for (const s of mine) if (s.shown) offPlaces.delete(s.id); else offPlaces.add(s.id);
      comparedAt(place, true, wanted);
    }, { over: overPlace, apply: { on: applied.has(kind), changed: (on) => {
      if (on) applied.add(kind); else applied.delete(kind);
      comparedAt(place, true, wanted);
    } } });
  }
}
// (leaving one, a moment is waited, so that all are not drawn again between it and the next)
function overPlace(s) {
  clearTimeout(overPlace.waiting);
  const change = () => { pointed = s; showPlaces(); };
  if (s) change(); else overPlace.waiting = setTimeout(change, 60);
}
// compare the attempts on a sector at a place on it, the way it is ridden
function compareOn(s, at) {
  const [here] = sectorsAt(new Map([[s.id, s]]), paths, at);
  if (here) comparedAt({ lat: at.lat, lon: at.lon, east: here.pass.east, north: here.pass.north, before: here.pass.before, after: here.pass.after }, false, s.id);
}
// a click on the map is on a road (where the routes are faint but on some climbs and segments, on one of those: the rest is as
// the bare map, no place), or with shift on the climb or the segment there (again at the same place: on the next there).
const reachOf = (lat) => onPlace * metresPerPixel(map.getZoom(), lat);
function clicked(at, shift) {
  const onM = reachOf(at.lat), mine = there(), end = endNear(mine, paths, at, onM);
  const dark = sector ? [sector] : [...mine.values()];
  const counts = (thing, km) => !dark.length || dark.some((s) => stretchAt(s, thing, km));
  const placeAt = (p) => placeNear(paths, p.lat, p.lon, Math.max(passM, onM), counts);
  const near = (end && placeAt(end)) || placeAt(at);            // (near where a sector starts or finishes: there exactly)
  const here = near && shift ? sectorsAt(mine, paths, near, end && end.sector) : [];
  if (!here.length) return comparedAt(near, false);
  const last = sector && metresApart(place, near) <= Math.max(passM, onM) ? here.findIndex((h) => h.sector === sector) : -1;
  compareOn(here[(last + 1) % here.length].sector, near);
}
function showDiscs() {
  discs.clearLayers();
  if (!cursorAt) return;
  const all = [];
  const from = (t) => (passes ? passes.get(t) || [] : [0]);
  const drawnNow = [...paths].map(([t, path]) => ({ t, path, from: from(t) })).concat(guest && !paths.has(guest.t) ? guest : []);
  for (const { t, path, from } of drawnNow) for (const start of from) {
    const p = pointAt(path, cursorAt(t, start));
    if (p) all.push([t, p]);
  }
  all.sort((a, b) => (a[0] === picked) - (b[0] === picked));    // (the one picked out on top)
  for (const [t, p] of all) discs.addLayer(L.circleMarker([p.lat, p.lon], {
    pane: 'discs', renderer: discsOn, interactive: false, radius: t === picked ? 9 : 6, color: '#ffffff', weight: 2, fillColor: t.colour, fillOpacity: 1 }));
}
// --- the data: where each went, and the climbs and segments, once; what is drawn is of those ticked
function request(name, ticked = things) {
  const q = new URLSearchParams({ data: name });
  if (ticked.length < things.length) q.set('things', ticked.map((t) => t.id).join('.'));
  return fetchFrame(location.pathname + '?' + q.toString(), name);
}
let wrong = [];                                                 // what the program said of the data, or why there are none,
const ofValues = new Map();                                     // and what it said of each value, by its name
// a request that failed says why, and what needs it is left out
const orNone = (name, what) => request(name).catch((e) => { wrong.push('could not load ' + what + ': ' + e.message); return null; });
async function load() {
  const [path, places] = await Promise.all([orNone(page.data.path, 'the routes'), orNone(page.data.places, 'the climbs and segments')]);
  for (const got of [path, places]) if (got) wrong.push(...got.warnings);
  if (path) {
    allPaths = pathsOf(await path.response.text(), new Map(things.map((t) => [t.id, t])));
    const missing = things.length - allPaths.size;
    if (missing) wrong.push(missing === things.length ? 'no activity selected has a route (no positions in the files)'
      : missing + ' of the ' + things.length + ' activities ' + (missing === 1 ? 'has' : 'have') + ' no route (no positions in the files)');
  }
  if (places) allPlaces = await places.response.json();
  draw();
}
function draw() {
  paths = new Map(things.filter((t) => t.shown && allPaths.has(t)).map((t) => [t, allPaths.get(t)]));
  sectors = sectorsOf(allPlaces, new Map([...paths.keys()].map((t) => [t.id, t])));
  drawRoutes();
  listPlaces();
  comparedAt(place, true, wanted);
}
// the lines of the caption: where the pointer is, what is compared, and what is wrong
function say() {
  const row = (textContent, className = '') => Object.assign(document.createElement('div'), { textContent, className });
  const all = wrong.concat([...ofValues.values()].flat(), things.some((t) => t.shown) ? [] : [things.length ? 'tick one of the activities to draw it' : 'no activity is selected']);
  caption.replaceChildren(...[where, placeNote].filter((t) => t).map((t) => row(t)), ...[...new Set(all)].map((w) => row(w, 'warning')));
}
// what is left of the map between the open panels, as how far it is from each side
function covered() {
  const open = (of) => [...document.querySelectorAll(of + ':not(.folded)')].map((e) => e.getBoundingClientRect());
  const size = map.getSize();
  return { left: 54, top: 54,
           right: Math.max(10, ...open('#menus .controls').map((r) => size.x - r.left + 10)),
           bottom: Math.max(10, ...open('#plots .plot').map((r) => size.y - r.top + 10)) };
}
function inSight(bounds) {
  const c = covered(), size = map.getSize();
  return L.latLngBounds(map.containerPointToLatLng([c.left, c.top]), map.containerPointToLatLng([size.x - c.right, size.y - c.bottom])).intersects(bounds);
}
function fit(bounds) {
  const c = covered();
  map.fitBounds(bounds, { paddingTopLeft: [c.left, c.top], paddingBottomRight: [c.right, c.bottom] });
}
// (the view stays, if any of it is in sight)
function see() {
  const bounds = L.latLngBounds([]);
  for (const line of routes.values()) for (const p of line.pieces) { bounds.extend([p.south, p.west]); bounds.extend([p.north, p.east]); }
  if (!bounds.isValid()) return;
  if (!(seen && inSight(bounds))) fit(bounds);
  seen = true;
}

const lists = document.getElementById('lists'), oneOpen = [];   // (one of the lists is open at a time)
const view = Array.isArray(before.view) && before.view.length === 3 && before.view.every(Number.isFinite) ? before.view : null;
let seen = !!view, waiting = null;
map.setView(...(view ? [[view[0], view[1]], view[2]] : [[0, 0], 2]));
if (!page.values.length) {                                            // (no activity has a distance, so none has a route)
  wrong = things.length ? ['none of the activities selected has a route'] : [];
  say();
} else {
  // (a moment after the last box, as several are often ticked one after another)
  controls({ parent: lists, kept: 'nch-map-things', among: oneOpen }).things('activities', things, () => {
    if (picked) over(picked);                                   // (it may be ticked now, or not)
    clearTimeout(waiting);
    waiting = setTimeout(() => { under.load(); draw(); see(); }, 200);
  }, { over, wholeEnd: 0 });
  under = plots(document.getElementById('plots'), page.values, page.data.time, things, (name, some = things.filter((t) => t.shown)) => request(name, some).then((got) => {
    ofValues.set(name, got.warnings);
    say();
    return got.response.text();
  }),
    (where) => { cursorAt = where; showDiscs(); }, before.plots);
  under.load();
  load().then(see);
  map.on('click', (e) => clicked({ lat: e.latlng.lat, lon: e.latlng.lng }, e.originalEvent.shiftKey));
}

// --- the selection: once another is made the page is loaded again, which keeps what is set on it (`keep`).  The server answers
// when the database has changed (`/changed`, web/handler.nim); whether that was the selection, the program says.  Only a page
// that is seen waits.  With no server, for now, or one that cannot say, it asks later, and less and less; to one that has another
// secret (`--new-token`) this page is nobody's
const laterMs = (failures) => Math.min(60000, 3000 * 2 ** failures);
async function follow() {
  for (let since = '', failures = 0; ;) {
    try {
      if (document.hidden) await new Promise((seen) => document.addEventListener('visibilitychange', seen, { once: true }));
      const answer = await fetch('/changed?since=' + since);
      if (answer.status === 403) {
        wrong.push('this page is from before the server was given a new token: run `nch map` again');
        return say();
      }
      if (!answer.ok) throw new Error('HTTP ' + answer.status);
      const stamp = await answer.text();
      if (stamp !== since && await request(page.data.selection).then((got) => got.response.json()) !== selection) return location.reload();
      since = stamp;
      failures = 0;
    } catch (e) { await new Promise((later) => setTimeout(later, laterMs(failures++))); }
  }
}
follow();

// --- the keys, and what the mouse does: listed in a box by `?`, until any key or a click closes it (as in the window of `nch`).
// Those with a `run` are the keys of the page
const keys = [
  { part: 'map', key: 'click a route', does: 'compare the activities there (while some of it is faint, on the dark parts)' },
  { part: 'map', key: 'shift-click', does: 'only the attempts on the climb or segment there; again: the next' },
  { part: 'map', key: 'click elsewhere', does: 'from their starts again' },
  { part: 'map', key: 'r', does: 'compare them the other way', run() { if (passes && others) comparedAt(reversed(place), true); } },
  { part: 'map', key: 'wheel, drag', does: 'zoom, move' },
  { part: 'plots', key: 'x', does: 'along the time, or the distance', run() { if (under) under.turn(); } },
  { part: 'plots', key: 'p', does: 'close them, or open them', run() { if (under) under.fold(); } },
  { part: 'plots', key: 'mouse over', does: 'where each is, on the map; how far apart, at the right' },
  { part: 'plots', key: 'wheel, drag', does: 'zoom, move along' },
  { part: 'plots', key: 'double click', does: 'all of it' },
  { part: 'list', key: 'mouse over', does: 'its whole name, and pick it out (or show it, if not ticked)' },
  { part: 'list', key: 'click a name', does: 'tick it, or not' },
  { part: 'list', key: 'apply', does: 'only the parts of the routes on the climbs or segments ticked are dark' },
  { part: 'page', key: 'click a title', does: 'open it, or close it' },
  { part: 'page', key: 'Ctrl-R', does: 'the data as they are now (another selection is shown by itself)' },
  { part: 'page', key: '?', does: 'the keys', run() { help.hidden = false; } }
];
const help = document.getElementById('keys');
for (const part of new Set(keys.map((k) => k.part))) {
  help.append(Object.assign(document.createElement('h2'), { textContent: part }));
  for (const k of keys) if (k.part === part) help.append(
    Object.assign(document.createElement('kbd'), { textContent: k.key }), Object.assign(document.createElement('span'), { textContent: k.does }));
}
document.addEventListener('pointerdown', () => { help.hidden = true; }, true);
document.addEventListener('keydown', (e) => {
  if (['Shift', 'Control', 'Alt', 'Meta'].includes(e.key)) return;
  if (!help.hidden) { help.hidden = true; if (e.key === '?' || e.key === 'Escape') return; }
  const k = keys.find((one) => one.run && one.key === e.key);
  if (!k || e.ctrlKey || e.metaKey || e.altKey || (e.target.tagName === 'SELECT' && e.key !== '?')) return; // (a letter chooses in a list)
  k.run();
});
