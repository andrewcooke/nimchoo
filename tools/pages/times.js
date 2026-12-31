// How long the page of the map takes over what is done on it, in Firefox: `node times.js URL FOLDER LIBRARIES` (run by
// tools/pages.nim, with every ride of the database).  Each is timed until the page has drawn and is idle, more than
// once.
const path = require('node:path'), { browser, wait } = require('./firefox.js');
const [url, folder, libraries] = process.argv.slice(2);

const loaded = "![...document.querySelectorAll('.said')].some((s) => s.textContent.startsWith('loading'))";
const idle = 'new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(() => setTimeout(done, 0))))';
const inTurn = (there, back) => (k) => (k % 2 ? back : there);
const zoom = inTurn('map.setZoom(map.getZoom() + 1, { animate: false })', 'map.setZoom(map.getZoom() - 1, { animate: false })');
const move = 'map.panBy([200, 0], { animate: false })';
const wheel = "document.querySelector('.plot canvas').dispatchEvent(new WheelEvent('wheel', { deltaY: -120, clientX: 600, clientY: 700, bubbles: true, cancelable: true }))";
// what is done, and how many times
const doings = [
  ['zoom the map in, out', zoom, 4],
  ['move the map', move, 3],
  ['point at a ride in the list', (k) => `over(things[${k * 10}])`, 3],
  ['  and leave it', 'over(null)', 1],
  ['zoom the plots', wheel, 3],
  ['untick a ride, tick it', inTurn('change({ off: new Set([things[5].id]) })', 'change({ off: new Set() })'), 4],
  ['find the rides in sight', 'things.length && [...routes].filter(([, line]) => isIn(line.pieces, boxOf(map.getBounds()))).length', 3],
  ['click on a route, and off', inTurn('compareAt(clickedOn(comparedIn(state), null, window.busy, 100, false))', 'compareAt({ place: null, sector: null })'), 4],
  ['move the mouse on a plot', (k) => `change({ cursor: ${5 + k} })`, 3],
  ['apply the climbs, and not', inTurn("change({ applied: new Set(['climbs']) })", 'change({ applied: new Set() })'), 4],
  ['go close in', 'map.setView([window.busy.lat, window.busy.lon], 15, { animate: false })', 1],
  ['  zoom in, out', zoom, 4],
  ['  move', move, 3]
];

(async () => {
  const b = await browser({ folder, libraries }), start = performance.now();
  const say = (what, how) => console.log(what.padEnd(30) + how);
  const since = () => ((performance.now() - start) / 1000).toFixed(1) + ' s';
  try {
    await b.open(url);
    await b.until('routes.size > 0', 60000);
    say('the routes drawn', since());
    await b.until(loaded, 60000);
    say('all loaded', since() + ', ' + await b.js('routes.size') + ' routes');
    // (a place that a ride in the middle of the list passes)
    await b.js('((all) => { const p = all[all.length >> 1], i = p.lat.length >> 1; window.busy = { lat: p.lat[i], lon: p.lon[i] }; })([...data.paths.values()])');
    for (const [what, act, times] of doings) {
      const took = [];
      for (let k = 0; k < times; k++) {
        const act1 = typeof act === 'function' ? act(k) : act;
        took.push(await b.js(`(async () => { const from = performance.now(); ${act1}; await ${idle}; return Math.round(performance.now() - from); })()`));
        await wait(150);
      }
      say(what, took.join(' ') + ' ms');
    }
    await b.shot(path.join(folder, 'times.png'));
    if (b.errors.length) throw new Error(b.errors.join('\n'));
  } finally { await b.close(); }
})().catch((e) => { console.log('FAILED ' + e.message); process.exitCode = 1; });
