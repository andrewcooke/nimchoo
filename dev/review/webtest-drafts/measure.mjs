// how long the page takes with every ride: node measure.mjs URL NAME
import { browser } from './drive.mjs';
const b = await browser({ libs: process.env.LIBS }), t0 = performance.now();
const since = (t) => ((performance.now() - t) / 1000).toFixed(2);
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
// from an action until the page has drawn and is idle: two frames, and a task after
const idle = `new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(() => setTimeout(r, 0))))`;
const timed = async (name, act, n = 3) => { const all = []; for (let k = 0; k < n; k++) { all.push(await b.js(`(async () => { const t = performance.now(); ${typeof act === 'function' ? act(k) : act}; await ${idle}; return Math.round(performance.now() - t); })()`)); await wait(150); } console.log(name.padEnd(44), all.join(' '), 'ms'); };
try {
await b.open(process.argv[2]);
await b.until("routes.size > 0", 60000); console.log('routes drawn', since(t0), 's');
await b.until("![...document.querySelectorAll('.said')].some((s) => s.textContent.startsWith('loading'))", 90000); console.log('all loaded', since(t0), 's', await b.js('routes.size'), 'routes');
await wait(500); await b.shot(process.env.OUT + '-wide.png');
await timed('zoom the map in, out', (k) => `map.setZoom(map.getZoom() + ${k % 2 ? -1 : 1}, { animate: false })`, 4);
await timed('move the map', `map.panBy([200, 0], { animate: false })`);
await timed('point at a ride in the list', (k) => `over(things[${k * 10}])`);
await timed('  and leave it', `over(null)`, 1);
await timed('zoom the plots', `document.querySelector('.plot canvas').dispatchEvent(new WheelEvent('wheel', { deltaY: -120, clientX: 600, clientY: 700, bubbles: true, cancelable: true }))`);
await timed('tick or untick one', (k) => `const off = new Set(state.off); if (!off.delete(things[5].id)) off.add(things[5].id); change({ off }); see()`, 2);
await b.js(`void map.setView([map.getCenter().lat, map.getCenter().lng], map.getZoom(), { animate: false })`);
const busy = await b.js(`JSON.stringify((() => { const all = [...comparedIn(state).paths.values()], p = all[all.length >> 1]; return [p.lat[p.lat.length >> 1], p.lon[p.lon.length >> 1]]; })())`);
await timed('click a route, and away', (k) => k % 2 ? "compareAt({ place: null, sector: null })" : "compareAt(clickedOn(comparedIn(state), state.place, { lat: " + JSON.parse(busy)[0] + ", lon: " + JSON.parse(busy)[1] + " }, 100, false))", 4);
await timed('mouse over a plot', (k) => "change({ cursor: " + (5 + k) + " })"); await b.js("void change({ cursor: null })");
await timed('close in (zoom 15)', `map.setView(${busy}, 15, { animate: false })`, 1);
await timed('  zoom in, out', (k) => `map.setZoom(map.getZoom() + ${k % 2 ? -1 : 1}, { animate: false })`, 4);
await timed('  move', `map.panBy([200, 0], { animate: false })`);
await wait(300); await b.shot(process.env.OUT + '-near.png');
console.log(b.errors.slice(0, 5).join('\n'));
} finally { await b.close(); }
