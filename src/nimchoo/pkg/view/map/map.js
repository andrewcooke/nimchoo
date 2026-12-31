// The page of the map: the map itself (Leaflet), what is asked of the program, the lists, the keys, and what the mouse
// does on the map.  It runs after the other scripts, in one with them, and `page` is what the program gives it
// (view/map/page.nim).
const caption = document.getElementById('caption');
const where = document.getElementById('where');                 // where the pointer is, or was last
const map = L.map('map', { preferCanvas: true });
new ResizeObserver(() => map.invalidateSize()).observe(document.getElementById('map')); // (the window is another size)
L.tileLayer(page.tiles, {
  maxZoom: 19,
  attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'
}).addTo(map);
// as a position is typed: latitude, longitude, in degrees
map.on('mousemove', (e) => { where.textContent = e.latlng.lat.toFixed(5) + ',' + e.latlng.wrap().lng.toFixed(5); });
// the metres a pixel is across, at a zoom and a latitude (the map's tiles are 256 pixels wide at zoom 0)
const metresPerPixel = (zoom, lat) => 156543.03392 * Math.cos(lat * Math.PI / 180) / Math.pow(2, zoom);

// corner cutting (Chaikin): each corner is replaced by two points a quarter of the way along each side, again and
// again, so that a polyline becomes a smooth curve that stays close to it (it never swings out past a corner, as some
// splines do).  The ends stay where they are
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

const { look, things, selection } = page;                       // (the colours; the activities, a box each; the mark)
// how what is drawn on the map looks but for its colours: the widths are in pixels, of a route, of the one that the
// mouse is on in the list (the others are then `faded`) and of the gates; `smooth` is how often corners are cut (0:
// not)
const style = { smooth: 2, route: 3, picked: 5, gate: 4, opacity: 0.85, faded: 0.2 };
const byId = new Map(things.map((t) => [t.id, t]));

// --- the state (state.js) is changed here alone, and what is shown is then drawn again, each part of it if what it is
// made of is another (`onChange`).  It is kept when the page is left, in this tab, for when it is loaded again
const kept = 'nch-map', database = selection.split('-')[0];     // (which database it is: `command.selectionMark`)
let before = {};
try { before = JSON.parse(sessionStorage.getItem(kept) || '{}') || {}; } catch (e) { /* (no storage: the defaults) */ }
let state = stateOf(before, { database, things, values: page.values });
let data = { things, paths: new Map(), places: [] };              // where each went (`pathsOf`), and the climbs and segments
let sight = {};                                                 // another whenever the map has moved
function change(patch) {
  state = { ...state, ...patch };
  draw();
}
const pass = onChange((off, place, data) => passingOf({ off, place }, data));
const compare = onChange((offSectors, applied, sector, passing) => comparedOf({ offSectors, applied, sector }, passing));
const comparedIn = (s) => compare(s.offSectors, s.applied, s.sector, pass(s.off, s.place, data));
function draw() {
  const compared = comparedIn(state), { over, visited, overSector } = state;
  const unticked = (t) => (t && !compared.ticked.includes(t) ? t : null), guest = unticked(over);
  showRoutes(compared.paths, sight);
  const parts = showParts(partsOf(compared.paths, compared.dark, overSector), sight);
  showGuest(guest, data, sight);
  lookOfRoutes(compared.paths, parts, over);
  showPlace(compared);
  listSectors(compared.sectors);
  showDiscs(compared.paths, compared.shown, markedAt(state), state.inTime, over, guest, store.version);
  if (graphs) { graphs.draw(state, compared.shown, unticked(visited)); buttons.draw(state); }
}

// --- the routes: a line each, all in one colour, but faint while parts of them are picked out; the one that the mouse
// is on in the list on top, in its colour there, and the others faded (Leaflet works on every point of a line whenever
// the map moves, so it is given only what is seen; and corners are cut only where that can be seen, near by, where few
// points are in sight)
const nearM = 6;                                                // near by: a pixel is less than this, in metres
const boxOf = (b) => ({ south: b.getSouth(), west: b.getWest(), north: b.getNorth(), east: b.getEast() });
function show(line) {
  if (line.sight === sight || !line.pieces) return line;
  line.sight = sight;
  const size = metresPerPixel(map.getZoom(), map.getCenter().lat), near = size < nearM;
  const lines = seenOf(line.pieces, near ? 0 : size / 2, boxOf(map.getBounds().pad(0.2)));
  return line.setLatLngs(near ? lines.map((l) => smoothPath(l, style.smooth)) : lines);
}
const lineOf = (pieces, how) => Object.assign(L.polyline([], how), { pieces });
const routes = new Map(), made = new Map();                     // those ticked; and every one made so far, as making them is slow
const showRoutes = onChange((paths) => {
  for (const [t, line] of routes) if (!paths.has(t)) { line.remove(); routes.delete(t); }
  for (const [t, path] of paths) {
    if (!made.has(t)) made.set(t, lineOf(piecesOf(path), {}).bindTooltip(document.createTextNode(t.name), { sticky: true }));
    show(made.get(t));
    if (!routes.has(t)) routes.set(t, made.get(t).addTo(map));
  }
});
// the parts of the routes on some climbs and segments, with their gates: over the routes, which are faint while they
// are there. They are of the one that the mouse is on in the lists, alone; else of those compared, or applied (null: of
// none)
const partsOf = onChange((paths, dark, over) => {
  const some = over ? [over] : dark;
  if (!some.length) return null;
  const roads = partsOn(paths, some).map((piece) => lineOf([piece], { color: look.route, weight: style.route, interactive: false }));
  const gates = some.flatMap((s) => s.gates.map((g, i) => L.polyline(g, { color: i ? look.finish : look.start, weight: style.gate, interactive: false })));
  return L.featureGroup([...roads, ...gates]);
});
let shownParts = null;
const showParts = onChange((parts) => {
  if (parts) parts.getLayers().forEach(show);
  if (parts !== shownParts) {
    if (shownParts) shownParts.remove();
    if (parts) parts.addTo(map);
    shownParts = parts;
  }
  return parts;
});
// one that is not ticked is drawn while the mouse is on it in the list
const guestRoute = L.layerGroup().addTo(map);
const showGuest = onChange((guest, { paths }) => {
  guestRoute.clearLayers();
  if (guest && paths.has(guest)) guestRoute.addLayer(show(lineOf(piecesOf(paths.get(guest)), { color: guest.colour, weight: style.picked, interactive: false })));
});
const lookOfRoutes = onChange((paths, parts, over) => {
  for (const [t, line] of routes) line.setStyle(
    t === over ? { color: t.colour, weight: style.picked, opacity: style.opacity }
      : { color: parts ? look['route+ctxt'] : look.route, weight: style.route, opacity: over ? style.faded : style.opacity });
  if (parts) { parts.setStyle({ opacity: over ? style.faded : style.opacity }); parts.bringToFront(); }
  if (routes.has(over)) routes.get(over).bringToFront();
});

// --- the place they are compared at: a triangle, the way they go, and a line of the caption
const mark = L.layerGroup().addTo(map);
let placeNote = '';
const showPlace = onChange(({ shown: { passes, parts }, paths, sector, others }) => {
  const { place } = state;
  mark.clearLayers();
  if (passes) mark.addLayer(L.marker([place.lat, place.lon], { interactive: false, keyboard: false, icon: L.divIcon({
    className: 'place', iconSize: [28, 28], html: '<svg viewBox="-14 -14 28 28" width="28" height="28"><path fill="' + look.focus + '" d="M0,-13 L8,10 L-8,10 Z" transform="rotate(' +
      (Math.atan2(place.east, place.north) * 180 / Math.PI).toFixed(1) + ')"/></svg>' }) }));
  const times = passes ? [...passes.values()].flat().length : 0, some = passes ? passes.size + ' of ' + paths.size + ' activities' : '';
  placeNote = !passes ? '' : 'compared at \u25b6\ufe0e' + (sector ? ' on ' + sector.name + ': ' + (times === 1 ? '1 attempt' : times + ' attempts') + ' by ' + some
    : ': ' + some + (parts.length ? ', on ' + parts.map((s) => s.name).join(', ') + ' (shift-click: only its attempts)' : '')) + (others ? ' (r to reverse)' : '');
  say();
});
// compare them at a place (or at none), with it in the middle of the plots and as much round it as was in sight, if
// that was not everything; or all of the climb or segment, if it is the attempts on one that are compared
const placedKm = 10;                                            // how much is in sight round a place, at first
const clockFor = (thing) => (state.inTime ? store.clock(thing) : null);
// (the thing that says how much time a distance is, and where it is compared from)
function first({ shown: { ticked, starts } }) {
  const thing = ticked.find((t) => store.clock(t) && starts(t).length);
  return thing ? { clock: store.clock(thing), from: starts(thing)[0] } : { clock: null, from: 0 };
}
function compareAt(there) {
  const compared = comparedIn({ ...state, ...there }), was = graphs.sight();
  const ends = compared.sector ? compared.shown.parts.flatMap((s) => endsOf(s, clockFor).flat()) : [];
  const from = Math.min(...ends), long = Math.max(...ends) - from, { clock, from: at } = first(compared);
  const zoom = !compared.shown.passes ? null : long > 0 ? [from - 0.05 * long, from + 1.05 * long]
    : was ? [(was[0] - was[1]) / 2, (was[1] - was[0]) / 2] : converted([-placedKm / 2, placedKm / 2], null, state.inTime ? clock : null, at);
  change({ ...there, zoom, ...stopped });
}
// along the time in place of the distance, or the distance again; what is in sight of the first thing stays so
async function turn() {
  const compared = comparedIn(state);
  await store.want(page.data.time, compared.ticked);
  const why = store.failure(page.data.time), { clock, from } = first(comparedIn(state)), was = graphs.sight();
  if (why) { notes.set('time', ['could not load the time: ' + why]); return say(); }
  const [then, now] = state.inTime ? [clock, null] : [null, clock], zoom = was && converted(was, then, now, from);
  change({ inTime: !state.inTime, zoom, cursor: null, ...stopped });
}

// --- the things played: the mark on the plots goes along the time that is in sight, and the discs with it, as if they
// had all set out (or passed the place) at once
let running = false;                                            // (a frame is waited for)
function play() {
  if (state.playing) return change({ playing: false });
  if (state.inTime) return start();
  return turn().then(() => { if (state.inTime) start(); });
}
function start() {
  const span = graphs.span(), over = span && state.played !== null && state.played >= span[1];
  change({ playing: true, played: over ? null : state.played });
  if (running) return;
  running = true;
  const longestMs = 100;                                        // (a page that was not seen goes on from where it was)
  let last = null;
  requestAnimationFrame(function step(now) {
    running = state.playing;
    if (!running) return;
    const span = graphs.span();
    if (span) { change(playedOn(state, last === null ? 0 : Math.min(longestMs, now - last), span)); last = now; }
    requestAnimationFrame(step);
  });
}

// --- with the mouse on a plot, or as they are played, a disc is where each thing is at that distance, or time
map.createPane('discs').style.pointerEvents = 'none';
map.getPane('discs').style.zIndex = 620;                       // (over what is drawn, and the triangle)
const discsOn = L.canvas({ pane: 'discs' });
const discs = L.layerGroup().addTo(map);
const showDiscs = onChange((paths, { starts }, cursor, inTime, over, guest) => {
  discs.clearLayers();
  if (cursor === null) return;
  const all = [];
  for (const t of guest && data.paths.has(guest) ? [...paths.keys(), guest] : paths.keys()) for (const from of starts(t)) {
    const clock = clockFor(t), p = pointAt(data.paths.get(t), kmAt(clock, cursor + alongAt(clock, from)));
    if (p) all.push([t, p]);
  }
  all.sort((a, b) => (a[0] === over) - (b[0] === over));        // (the one picked out on top)
  for (const [t, p] of all) discs.addLayer(L.circleMarker([p.lat, p.lon], {
    pane: 'discs', renderer: discsOn, interactive: false, radius: t === over ? 9 : 6, color: '#ffffff', weight: 2, fillColor: t.colour, fillOpacity: 1 }));
});

// --- the lists.  What the mouse is on in that of the activities is picked out on the map and the plots (not what it is
// on there, as what is drawn would change with every move); one that is not ticked is drawn meanwhile: on the map at
// once, on the plots a moment after, so that a mouse passing down the list asks for nothing
const lists = document.getElementById('lists'), oneOpen = [];   // (one of the lists is open at a time)
// run a function in a while, in place of the one that is waiting (null: of none); `now()` runs that one at once
function later(ms) {
  let waiting = 0, next = null;
  const now = () => { const f = next; next = null; clearTimeout(waiting); if (f) f(); };
  return Object.assign((f) => { next = f; clearTimeout(waiting); if (f) waiting = setTimeout(now, ms); }, { now });
}
const [visitLater, tickLater, leaveLater] = [100, 200, 60].map(later);
function over(t) {
  change({ over: t, visited: null });
  visitLater(t && (() => change({ visited: t })));
}
let thingList = null;                                           // (its panel)
function listThings() {
  thingList = controls({ parent: lists, kept: 'nch-map-things', among: oneOpen });
  // (a moment after the last box, as several are often ticked one after another)
  thingList.things('activities', things, state.off,
    (off) => tickLater(() => { change({ off }); say(); see(); }), { over, wholeEnd: 0, only: {
      // (those drawn, whatever panel is over them)
      name: 'visible', title: 'only those drawn that are on the map as it is now', which() {
        const box = boxOf(map.getBounds());
        return [...routes].filter(([, line]) => isIn(line.pieces, box)).map(([t]) => t);
      } } });
}
// the climbs, and the segments, those most ridden first: the mouse over one shows it alone (leaving one, a moment is
// waited, so that all are not drawn again between it and the next)
const sectorLists = new Map();                                  // the panel of each kind
const listSectors = onChange((sectors) => {
  const overSector = (s) => leaveLater(s ? change({ overSector: s }) : () => change({ overSector: null }));
  for (const kind of new Set([...sectorLists.keys(), ...[...sectors.values()].map((s) => s.kind)])) {
    if (!sectorLists.has(kind)) sectorLists.set(kind, controls({ parent: lists, kept: 'nch-map-' + kind, folded: true, among: oneOpen }));
    const mine = [...sectors.values()].filter((s) => s.kind === kind).sort((a, b) => b.of.size - a.of.size || a.name.localeCompare(b.name));
    const apply = (on) => change({ applied: new Set(on ? [...state.applied, kind] : [...state.applied].filter((k) => k !== kind)) });
    sectorLists.get(kind).things(kind.replace(/s$/, '') + ' filters', mine, state.offSectors,
      (off) => change({ offSectors: new Set([...state.offSectors].filter((id) => !mine.some((s) => s.id === id)).concat([...off])) }),
      { over: overSector, apply: { on: state.applied.has(kind), changed: apply } });
  }
});

// --- the data: where each went, and the climbs and segments, once; and the lines of the plots, as they are chosen
const notes = new Map();                                        // what is wrong, by what it is with: what the program said, or why
function request(name, some = things) {                         // there are no data
  const q = new URLSearchParams({ data: name });
  if (some.length < things.length) q.set('things', some.map((t) => t.id).join(','));
  const asked = q.toString().replaceAll('%2C', ',');              // (a comma may be as it is, and is then not three characters)
  return fetchFrame(location.pathname + '?' + asked, name).then((got) => {
    if (got.warnings.length) { notes.set(name, got.warnings); say(); }
    return got.response;
  });
}
const store = lineStore((name, some) => request(name, some).then((r) => r.text()), byId, page.data.time, page.finest, () => draw());
async function load() {
  // (one that failed says why, and what needs it is left out)
  const read = (name, what, as) => request(name).then(as).catch((e) => { notes.set(name, ['could not load ' + what + ': ' + e.message]); return null; });
  const [paths, places] = await Promise.all([
    read(page.data.path, 'the routes', async (r) => pathsOf(await r.text(), byId)), read(page.data.places, 'the climbs and segments', (r) => r.json())]);
  data = { things, paths: paths || new Map(), places: places || [] };
  const missing = paths ? things.length - paths.size : 0;
  if (missing) notes.set('routes', [missing === things.length ? 'no activity selected has a route (no positions in the files)'
    : missing + ' of the ' + things.length + ' activities ' + (missing === 1 ? 'has' : 'have') + ' no route (no positions in the files)']);
  draw();
  say();
  see();
}
// the lines of the caption: what is compared, and what is wrong
function say() {
  const row = (textContent, className = '') => Object.assign(document.createElement('div'), { textContent, className });
  const none = things.some((t) => !state.off.has(t.id)) ? [] : [things.length ? 'tick one of the activities to draw it' : 'no activity is selected'];
  const wrong = new Set([...notes.values()].flat().concat(none));
  caption.replaceChildren(...(placeNote ? [row(placeNote)] : []), ...[...wrong].map((w) => row(w, 'warning')));
}

// --- what is in sight: what is left of the map between the open panels, as how far it is from each side
function covered() {
  const open = (of) => [...document.querySelectorAll(of + ':not(.folded)')].map((e) => e.getBoundingClientRect());
  const size = map.getSize();
  return { left: 54, top: 54,
           right: Math.max(10, ...open('#lists .controls').map((r) => size.x - r.left + 10)),
           bottom: Math.max(10, ...open('#plots .plot').map((r) => size.y - r.top + 10)) };
}
function inSight(bounds) {
  const c = covered(), size = map.getSize();
  return L.latLngBounds(map.containerPointToLatLng([c.left, c.top]), map.containerPointToLatLng([size.x - c.right, size.y - c.bottom])).intersects(bounds);
}
// the map is moved to the routes, if none of them is in sight, or `always`
function see(always = false) {
  const bounds = L.latLngBounds([]), c = covered();
  for (const line of routes.values()) for (const p of line.pieces) { bounds.extend([p.south, p.west]); bounds.extend([p.north, p.east]); }
  if (!bounds.isValid()) return;
  if (always || !(seen && inSight(bounds))) map.fitBounds(bounds, { paddingTopLeft: [c.left, c.top], paddingBottomRight: [c.right, c.bottom] });
  seen = true;
}
const view = Array.isArray(before.view) && before.view.length === 3 && before.view.every(Number.isFinite) ? before.view : null;
let seen = !!view;                                              // (what is there before anything is drawn is no view, and not kept)
map.setView(...(view ? [[view[0], view[1]], view[2]] : [[0, 0], 2]));
map.on('moveend', () => { sight = {}; draw(); });
// a button under those of the zoom: all the routes again
const seeAll = Object.assign(document.createElement('a'), { className: 'see-all', href: '#', title: 'all of the routes (z)',
  innerHTML: '<svg viewBox="0 0 14 14" width="14" height="14"><path fill="none" stroke="currentColor" stroke-width="2" d="M1,5V1H5M9,1H13V5M13,9V13H9M5,13H1V9"/></svg>' });
seeAll.setAttribute('role', 'button');
seeAll.setAttribute('aria-label', seeAll.title);
seeAll.addEventListener('click', (e) => { e.preventDefault(); see(true); });
L.DomEvent.disableClickPropagation(seeAll);
map.zoomControl.getContainer().append(seeAll);
window.addEventListener('pagehide', () => {
  tickLater.now();
  const c = map.getCenter(), at = seen ? [c.lat, c.lng, map.getZoom()] : null;
  try { sessionStorage.setItem(kept, JSON.stringify({ ...keptOf(state, database), view: at })); } catch (e) { /* (no storage: it is not kept) */ }
});

let graphs = null, buttons = null;                              // the plots, if there are values to plot, and what plays them
if (!page.values.length) {                                      // (no activity has a distance, so none has a route)
  if (things.length) notes.set('routes', ['none of the activities selected has a route']);
  say();
} else {
  listThings();
  graphs = plots(document.getElementById('plots'), page.values, page.data.time, store, change);
  buttons = player(document.getElementById('player'), { play, back: () => change({ played: null }), faster: (speed) => change({ speed }) });
  draw();
  load();
  const onPlace = 12;                                           // how near a route a click is on it, in pixels
  map.on('click', ({ latlng, originalEvent }) => compareAt(clickedOn(comparedIn(state), state.place, { lat: latlng.lat, lon: latlng.lng },
    onPlace * metresPerPixel(map.getZoom(), latlng.lat), originalEvent.shiftKey)));
}

// --- the selection: once another is made the page is loaded again, which keeps what is set on it (`keptOf`).  The
// server answers when the database has changed (`/changed`, web/handler.nim); whether that was the selection, the
// program says.  Only a page that is seen waits.  With no server, for now, or one that cannot say, it asks later, and
// less and less; to one that has another secret (`--new-token`) this page is nobody's
const laterMs = (failures) => Math.min(60000, 3000 * 2 ** failures);
async function follow() {
  for (let since = '', failures = 0; ;) {
    try {
      if (document.hidden) await new Promise((seen) => document.addEventListener('visibilitychange', seen, { once: true }));
      const answer = await fetch('/changed?since=' + since);
      if (answer.status === 403) {
        notes.set('server', ['this page is from before the server was given a new token: run `nch map` again']);
        return say();
      }
      if (!answer.ok) throw new Error('HTTP ' + answer.status);
      const stamp = await answer.text();
      if (stamp !== since && await request(page.data.selection).then((r) => r.json()) !== selection) return location.reload();
      since = stamp;
      failures = 0;
    } catch (e) { await new Promise((later) => setTimeout(later, laterMs(failures++))); }
  }
}
follow();

// --- the keys, and what the mouse does: listed in a box by `?`, until any key or a click closes it (as in the window
// of `nch`). Those with a `run` are the keys of the page
const panels = () => [thingList, ...sectorLists.values()].filter((l) => l);
const keyNames = { ' ': 'space', Escape: 'Esc' };             // (the others are called what they are)
const keys = [
  { part: 'map', key: 'click a route', does: 'compare the activities there (while some of it is faint, on the dark parts)' },
  { part: 'map', key: 'shift-click', does: 'only the attempts on the climb or segment there; again: the next' },
  { part: 'map', key: 'click elsewhere', does: 'from their starts again' },
  { part: 'map', key: 'r', does: 'compare them the other way', run() {
    const { shown: { passes }, others } = comparedIn(state);
    if (passes && others) change({ place: reversed(state.place), sector: null, ...stopped });
  } },
  { part: 'map', key: 'wheel, drag', does: 'zoom, move' },
  { part: 'map', key: 'z', does: 'all of the routes that are ticked', run() { see(true); } },
  { part: 'plots', key: 'x', does: 'along the time, or the distance', run() { if (graphs) turn(); } },
  { part: 'plots', key: 'p', does: 'close them, or open them', run() { if (graphs) graphs.fold(); } },
  { part: 'plots', key: 'space', does: 'play what is in sight, along the time, or pause: all at once on the map', run() { if (graphs) play(); } },
  { part: 'plots', key: 'mouse over', does: 'where each is, on the map; how far apart, at the right' },
  { part: 'plots', key: 'wheel, drag', does: 'zoom, move along' },
  { part: 'plots', key: 'double click', does: 'all of it' },
  { part: 'list', key: 'mouse over', does: 'its whole name, and pick it out (or show it, if not ticked)' },
  { part: 'list', key: 'click a name', does: 'tick it, or not' },
  { part: 'list', key: '/', does: 'search the one that is open, by name or date; Return ticks what is found, and nothing else', run() {
    const all = panels();
    if (all.length) (all.find((l) => l.isOpen()) || all[0]).search();
  } },
  { part: 'list', key: 'Esc', does: 'all of it again, after a search', run() { for (const l of panels()) l.clear(); } },
  { part: 'list', key: 'all', does: 'tick all that are listed, or none (of those found, in a search)' },
  { part: 'list', key: 'visible', does: 'only the activities drawn that are on the map as it is now, under the panels too' },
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
  if (['Shift', 'Control', 'Alt', 'Meta'].includes(e.key) || e.target.type === 'search') return; // (that is typed in it)
  if (!help.hidden) { help.hidden = true; if (e.key === '?' || e.key === 'Escape') return; }
  const key = keyNames[e.key] || e.key, k = keys.find((one) => one.run && one.key === key);
  if (key === 'space' && ['BUTTON', 'INPUT', 'A'].includes(e.target.tagName)) return; // (it presses that)
  if (!k || e.ctrlKey || e.metaKey || e.altKey || (e.target.tagName === 'SELECT' && e.key !== '?')) return; // (a letter chooses in a list)
  e.preventDefault();                                           // (`/` is the browser's own search)
  k.run();
});
