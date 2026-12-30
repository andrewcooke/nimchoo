// just enough of a browser and of Leaflet for the script of the map's page: elements that hold what is put in them and
// take events, layers that know whether they are on the map.  Nothing is laid out and nothing is drawn
const vm = require('vm'), fs = require('fs'), path = require('path');
class El {
  constructor(tag) { this.tagName = tag.toUpperCase(); this.children = []; this.style = {}; this.on = {}; this.attributes = {}; this.className = ''; this.text = ''; const el = this;
    this.classList = { toggle(c, on) { const s = new Set(el.className.split(' ').filter((x) => x)); if (on === undefined ? !s.has(c) : on) s.add(c); else s.delete(c); el.className = [...s].join(' '); } }; }
  get textContent() { return this.text + this.children.map((c) => c.textContent).join(''); }
  set textContent(t) { this.children = []; this.text = String(t); }
  adopt(c) { if (typeof c === 'string') { const t = new El('#text'); t.text = c; c = t; } c.remove(); c.parent = this; return c; }
  append(...cs) { for (const c of cs) this.children.push(this.adopt(c)); }
  appendChild(c) { this.append(c); return c; }
  after(c) { c = this.adopt(c); this.parent.children.splice(this.parent.children.indexOf(this) + 1, 0, c); }
  remove() { if (this.parent) this.parent.children = this.parent.children.filter((c) => c !== this); this.parent = null; }
  replaceChildren(...cs) { this.textContent = ''; this.append(...cs); }
  setAttribute(k, v) { this.attributes[k] = v; }
  addEventListener(k, f) { (this.on[k] ||= []).push(f); }
  fire(k, e = {}) { for (const f of this.on[k] || []) f({ target: this, preventDefault() {}, ...e }); }
  click() { if (this.type === 'checkbox') { this.checked = !this.checked; this.fire('change'); } else this.fire('click'); }
  getBoundingClientRect() { return { left: 0, top: 0, right: 900, bottom: 200, width: 900, height: 200 }; }
  get clientWidth() { return 900; } get clientHeight() { return 200; } get offsetHeight() { return 20; }
  getContext() { return new Proxy({}, { get: (t, k) => (k in t ? t[k] : () => {}), set: (t, k, v) => { t[k] = v; return true; } }); }
  setPointerCapture() {}
  all(test) { return this.children.flatMap((c) => [...(test(c) ? [c] : []), ...c.all(test)]); }
}
function leaflet() {
  const layer = (o) => ({ on: false, layers: [], addTo(m) { m.addLayer ? m.addLayer(this) : 0; this.on = true; return this; }, remove() { this.on = false; }, addLayer(l) { this.layers.push(l); return this; }, clearLayers() { this.layers = []; }, getLayers() { return this.layers; },
    setStyle(s) { this.options = { ...this.options, ...s }; }, bringToFront() {}, bindTooltip() { return this; }, getBounds: () => null, options: {}, ...o });
  const map = { listeners: {}, panes: {}, size: { x: 900, y: 600 }, at: [0, 0], zoom: 2, on(k, f) { this.listeners[k] = f; }, invalidateSize() {}, getZoom: () => map.zoom, getCenter: () => ({ lat: map.at[0], lng: map.at[1] }), setView(c, z) { map.at = c; map.zoom = z; },
    createPane(n) { return (map.panes[n] = { style: {} }); }, getPane: (n) => map.panes[n], getSize: () => map.size, fitBounds() { map.zoom = 13; }, containerPointToLatLng: (p) => p };
  return { map: () => map, canvas: () => ({}), tileLayer: () => layer(), polyline: (points, options) => layer({ points, options }), marker: (at, options) => layer({ at, options }), circleMarker: (at, options) => layer({ at, options }),
    divIcon: (o) => o, layerGroup: (l = []) => layer({ layers: l }), featureGroup: (l) => layer({ layers: l }), latLngBounds: (a) => ({ extend() { this.some = true; }, isValid() { return !!this.some; }, intersects: () => true }) };
}
// the page that a worker made (map-page.html), run; `data(name, things)` answers what it asks for.  `page.js(expression)` is
// evaluated in its script
exports.open = async function (dir, { kept = {}, answers = {} } = {}) {
  const html = fs.readFileSync(path.join(dir, 'map-page.html'), 'utf8');
  const script = [...html.matchAll(/<script>\n([\s\S]*?)<\/script>/g)].map((m) => m[1]).join('\n');
  const body = new El('body'), ids = {}, doc = new El('document'), win = new El('window'), store = { ...kept }, asked = [], errors = [];
  for (const [, id] of html.slice(0, html.indexOf('<script')).matchAll(/ id="(\w+)"/g)) body.append((ids[id] = new El('div')));
  Object.assign(doc, { body, documentElement: body, hidden: false, createElement: (t) => new El(t), createTextNode: (t) => t, getElementById: (i) => ids[i], querySelectorAll: () => [] });
  const storage = { getItem: (k) => store[k] ?? null, setItem: (k, v) => { store[k] = v; } };
  const fetch = async (url) => {
    const q = new URL(url, 'http://localhost').searchParams, name = q.get('data');
    if (url.startsWith('/changed')) return new Promise((r) => { fetch.changed = (stamp) => r({ ok: true, text: async () => stamp }); });
    asked.push(url);
    let text = answers[name] ?? fs.readFileSync(path.join(dir, name === 'path' || name in lines ? 'map-' + name + '.csv' : 'map-' + name + '.json'), 'utf8');
    if (q.get('things') && name in lines) { const some = new Set(['thing', ...q.get('things').split('.')]); text = text.split('\n').filter((l) => some.has(l.split(',')[0])).join('\n') + '\n'; }
    return { ok: true, status: 200, headers: { get: () => null }, text: async () => text, json: async () => JSON.parse(text) };
  };
  const lines = { heartrate: 1, elapsed: 1 };
  let reloads = 0;
  const world = vm.createContext({ document: doc, window: win, L: leaflet(), localStorage: storage, sessionStorage: storage, fetch, URLSearchParams, console, setTimeout, clearTimeout, innerHeight: 800,
    location: { pathname: '/map', reload() { reloads++; } }, ResizeObserver: class { observe() {} }, requestAnimationFrame: (f) => setTimeout(f, 0), DOMParser: class {} });
  vm.runInContext(script, world, { filename: 'map-page.js' });
  const page = { js: (e) => vm.runInContext(e, world), body, ids, doc, win, asked, store, fetch, reloads: () => reloads,
    settled: (ms = 10) => new Promise((r) => setTimeout(r, ms)), key: (key) => doc.fire('keydown', { key, target: body }),
    click: (lat, lng, shiftKey = false) => page.js('map').listeners.click({ latlng: { lat, lng }, originalEvent: { shiftKey } }),
    panel: (title) => body.all((e) => e.className.split(' ')[0] === 'controls').find((c) => c.children[0].textContent.includes(title)),
    box: (inside, label) => { const row = inside.all((e) => e.tagName === 'LABEL' || e.className === 'item').find((e) => e.textContent.includes(label)); return row.all((e) => e.type === 'checkbox')[0]; } };
  await page.settled();
  return page;
};
