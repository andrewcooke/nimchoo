// Just enough of a browser, and of Leaflet, to run the script of the map's page in node (`page.test.js`): elements that
// hold what is put in them and take events, layers that know whether they are on the map.  Nothing is laid out and
// nothing is drawn.
const vm = require('node:vm'), fs = require('node:fs'), path = require('node:path');

const width = 900, height = 200;                                  // of every element

class Element {
  constructor(tag) {
    Object.assign(this, { tagName: tag.toUpperCase(), children: [], style: {}, listeners: {}, attributes: {}, className: '', text: '', value: '' });
    this.classList = {
      toggle: (name, on) => {
        const names = new Set(this.className.split(' ').filter((n) => n));
        if (on === undefined ? !names.has(name) : on) names.add(name); else names.delete(name);
        this.className = [...names].join(' ');
      }
    };
  }
  get textContent() { return this.text + this.children.map((c) => c.textContent).join(''); }
  set textContent(t) { this.children = []; this.text = String(t); }
  taken(c) {
    if (typeof c === 'string') c = Object.assign(new Element('#text'), { text: c });
    c.remove();
    c.parent = this;
    return c;
  }
  append(...all) { for (const c of all) this.children.push(this.taken(c)); }
  appendChild(c) { this.append(c); return c; }
  after(c) { c = this.taken(c); this.parent.children.splice(this.parent.children.indexOf(this) + 1, 0, c); }
  remove() { if (this.parent) this.parent.children = this.parent.children.filter((c) => c !== this); this.parent = null; }
  replaceChildren(...all) { this.textContent = ''; this.append(...all); }
  setAttribute(k, v) { this.attributes[k] = v; }
  addEventListener(k, f) { (this.listeners[k] ||= []).push(f); }
  fire(k, event = {}) { for (const f of this.listeners[k] || []) f({ target: this, preventDefault() {}, ...event }); }
  click() { if (this.type === 'checkbox') { this.checked = !this.checked; this.fire('change'); } else this.fire('click'); }
  getBoundingClientRect() { return { left: 0, top: 0, right: width, bottom: height, width, height }; }
  get clientWidth() { return width; }
  get clientHeight() { return height; }
  get offsetHeight() { return 20; }
  getContext() { return new Proxy({}, { get: (t, k) => (k in t ? t[k] : () => {}), set: (t, k, v) => { t[k] = v; return true; } }); }
  setPointerCapture() {}
  focus() { this.focused = true; }
  blur() { this.focused = false; }
  select() {}
  // those within it that pass a test
  all(test) { return this.children.flatMap((c) => [...(test(c) ? [c] : []), ...c.all(test)]); }
}

function leaflet() {
  const layer = (own) => ({
    layers: [], options: {},
    addTo() { return this; }, remove() {}, bringToFront() {}, bindTooltip() { return this; },
    addLayer(l) { this.layers.push(l); return this; }, clearLayers() { this.layers = []; }, getLayers() { return this.layers; },
    setStyle(s) { this.options = { ...this.options, ...s }; },
    getBounds: () => null,
    ...own
  });
  const at = (where, options) => layer({ at: where, options });
  const box = { pad: () => box, getSouth: () => -90, getNorth: () => 90, getWest: () => -180, getEast: () => 180 }; // (all is in sight)
  const zoomBox = new Element('div');
  const map = {
    zoomControl: { getContainer: () => zoomBox },
    listeners: {}, panes: {}, centre: [0, 0], zoom: 2, fitted: 0,
    on(k, f) { this.listeners[k] = f; }, invalidateSize() {},
    getBounds: () => box, getZoom: () => map.zoom, getCenter: () => ({ lat: map.centre[0], lng: map.centre[1] }), getSize: () => ({ x: 900, y: 600 }),
    setView(centre, zoom) { Object.assign(map, { centre, zoom }); }, fitBounds() { map.zoom = 13; map.fitted++; map.listeners.moveend(); },
    createPane: (n) => (map.panes[n] = { style: {} }), getPane: (n) => map.panes[n], containerPointToLatLng: (p) => p
  };
  return {
    map: () => map, DomEvent: { disableClickPropagation() {} }, canvas: () => ({}), tileLayer: () => layer(), divIcon: (o) => o,
    polyline: (points, options) => layer({ points, options, setLatLngs(p) { this.points = p; return this; } }), marker: at, circleMarker: at,
    layerGroup: () => layer(), featureGroup: (layers) => layer({ layers }),
    latLngBounds: () => ({ extend() { this.some = true; }, isValid() { return !!this.some; }, intersects: () => true })
  };
}

// The page that the worker made (`map-page.html` in `dir`), run, with the data it made beside it.  `kept` is what the
// tab keeps from the page before (`store` of one); `answers` are of requests by name: a text in place of the file, or a
// function giving a response (a promise, for one that is late).  Of the page: `js(expression)` is worked out in its
// script, `asked` are the addresses it fetched, `changed(stamp)` answers its waiting for a change
exports.open = async function (dir, { kept = {}, answers = {} } = {}) {
  const html = fs.readFileSync(path.join(dir, 'map-page.html'), 'utf8');
  const script = [...html.matchAll(/<script>\n([\s\S]*?)<\/script>/g)].map((m) => m[1]).join('\n');
  const body = new Element('body'), document = new Element('document'), window = new Element('window');
  const ids = {}, store = { ...kept }, asked = [];
  for (const [, id, hidden] of html.slice(0, html.indexOf('<script')).matchAll(/ id="(\w+)"( hidden)?/g))
    body.append((ids[id] = Object.assign(new Element('div'), { hidden: !!hidden })));
  Object.assign(document, {
    body, documentElement: body, hidden: false, createElement: (t) => new Element(t), createTextNode: (t) => t,
    getElementById: (i) => ids[i], querySelectorAll: () => []
  });
  const storage = { getItem: (k) => store[k] ?? null, setItem: (k, v) => { store[k] = v; } };
  const response = (text, { status = 200, headers = {} } = {}) => (
    { ok: status === 200, status, headers: { get: (k) => headers[k] ?? null }, text: async () => text, json: async () => JSON.parse(text) });
  const page = { reloads: 0, waits: 0 };
  async function fetch(url) {
    const query = new URL(url, 'http://localhost').searchParams, name = query.get('data');
    if (url.startsWith('/changed')) {
      page.waits++;
      if (answers.changed) return answers.changed(response);
      return new Promise((r) => { page.changed = (stamp) => r(response(stamp)); });
    }
    asked.push(url);
    if (typeof answers[name] === 'function') return answers[name](response);
    if (name in answers) return response(answers[name]);
    const file = ['csv', 'json'].map((kind) => path.join(dir, 'map-' + name + '.' + kind)).find((f) => fs.existsSync(f));
    if (!file) return response('nch map: the map has no data called ' + name, { status: 500 });
    let text = fs.readFileSync(file, 'utf8');
    if (query.get('things')) {
      const some = new Set(['thing', ...query.get('things').split('.')]);
      text = text.split('\n').filter((l) => some.has(l.split(',')[0])).join('\n') + '\n';
    }
    return response(text);
  }
  const world = vm.createContext({
    document, window, fetch, L: leaflet(), localStorage: storage, sessionStorage: storage, URLSearchParams, console, clearTimeout,
    setTimeout: (f, ms) => setTimeout(f, ms).unref(), // (what the page still waits for does not keep the tests from ending)
   
    innerHeight: 800, location: { pathname: '/map', reload() { page.reloads++; } }, ResizeObserver: class { observe() {} },
    requestAnimationFrame: (f) => setTimeout(() => f(performance.now()), 1),
    DOMParser: class { parseFromString(text) { return { body: { textContent: text } }; } }
  });
  vm.runInContext(script, world, { filename: 'map-page.js' });
  const panels = () => body.all((e) => e.className.split(' ')[0] === 'controls');
  const canvases = () => ids.plots.all((e) => e.tagName === 'CANVAS');
  Object.assign(page, {
    ids, asked, store, js: (e) => vm.runInContext(e, world), reload: () => { window.fire('pagehide'); return store; },
    settled: (ms = 10) => new Promise((r) => setTimeout(r, ms)),
    key: (key) => document.fire('keydown', { key, target: body }),
    // what is typed in the search of a panel; and the names it then lists
    search: (panel, text) => { const s = panel.all((e) => e.type === 'search')[0]; s.value = text; s.fire('input'); return s; },
    listed: (panel) => panel.all((e) => e.className === 'item').map((e) => e.textContent),
    click: (lat, lng, shiftKey = false) => page.js('map').listeners.click({ latlng: { lat, lng }, originalEvent: { shiftKey } }),
    // the panel whose title, or anything in it, has a text; and in one the box of a row, or of its title, with a text
    panel: (text) => panels().find((p) => p.textContent.includes(text)),
    title: (panel) => panel.children[0].children[0].textContent.slice(2),
    row: (panel, text) => panel.all((e) => e.className === 'item').find((e) => e.textContent.includes(text)),
    box: (panel, text) => panel.all((e) => e.tagName === 'LABEL' || e.className === 'item').find((e) => e.textContent.includes(text)).all((e) => e.type === 'checkbox')[0],
    // the mouse at a share of the width of a plot between its axes, and what is said there of the line it is on
    point: (plot, share, y) => canvases()[plot].fire('pointermove', { clientX: 52 + share * (width - 104), clientY: y }),
    said: (plot) => ids.plots.all((e) => e.className === 'said')[plot].textContent,
    plotted: () => ids.plots.all((e) => e.className === 'head').map((e) => e.textContent.slice(2)),
    choose: (plot, value) => { const s = ids.plots.all((e) => e.tagName === 'SELECT')[plot]; s.value = value; s.fire('change'); }
  });
  await page.settled();
  return page;
};
