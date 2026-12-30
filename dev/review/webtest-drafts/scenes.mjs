import { browser } from './drive.mjs'; import { execFileSync } from 'node:child_process'; import assert from 'node:assert/strict';
const url = process.argv[2], up = performance.now(), b = await browser({ libs: process.env.LIBS });
const secs = (t) => ((performance.now() - t) / 1000).toFixed(2) + ' s';
console.log('firefox', secs(up)); let failed = 0;
async function scene(name, run) {
  const t = performance.now(); b.errors.length = 0;
  try { await run(); assert.deepEqual(b.errors, []); console.log('ok     ', name, secs(t)); }
  catch (e) { failed++; console.log('FAILED ', name, secs(t), '\n  ', e.message.split('\n').slice(0, 12).join('\n   ')); await b.shot(process.env.OUT + '-' + failed + '.png'); }
}
// where the road is on the screen, so far (m) from the start of ride 1
const road = async (m) => JSON.parse(await b.js(`JSON.stringify(map.latLngToContainerPoint([0, ${(m - 500) / 111195}]))`));
const caption = () => b.js("caption.textContent");
const row = async (name) => JSON.parse(await b.js(`JSON.stringify((r => ({ x: r.x + 10, y: r.y + r.height / 2 }))([...document.querySelectorAll('.controls .item')].find((i) => i.textContent.includes('${name}')).getBoundingClientRect()))`));
const ready = "typeof sectors !== 'undefined' && sectors.size === 2 && all(plots_ready)".replace('all(plots_ready)', "![...document.querySelectorAll('.said')].some((s) => s.textContent.startsWith('loading'))");
const dark = "(parts ? parts.getLayers().filter((l) => l.options.color === look.route).length : 0)";
const apply = (k) => b.js(`placeLists.get('${k}') && [...document.querySelectorAll('.controls')].find((c) => c.querySelector('.head').textContent.includes('${k === 'climbs' ? 'Cerro' : 'Avenida'}')).querySelector('.whole label:last-child input').click()`);
await scene('the page draws the three rides and lists the climb and the segment', async () => { await b.open(url); await b.until(ready); assert.equal(await b.js('routes.size'), 3); assert.equal(await b.js(dark), 0); });
await scene('the climbs applied: the routes are faint but on the climb', async () => {
  await apply('climbs'); await b.until(dark + ' === 1'); assert.equal(await b.js("[...routes.values()].every((l) => l.options.color === look['route+ctxt'])"), true); });
await scene('a click on the dark part compares the rides there, r turns them round; off it, it is no place', async () => {
  let p = await road(2500); await b.click(p.x, p.y); await b.until("caption.textContent.includes('compared at')"); assert.match(await caption(), /: 2 of 3 activities, on Cerro.*\(r to reverse\)/);
  await b.js("document.dispatchEvent(new KeyboardEvent('keydown', { key: 'r' }))"); assert.match(await caption(), /: 1 of 3 activities \(r to reverse\)/);
  p = await road(6000); await new Promise((r) => setTimeout(r, 400)); await b.click(p.x, p.y); await b.until("!caption.textContent.includes('compared at')"); });
await scene('shift-click compares only the attempts on the climb', async () => { const p = await road(2500); await new Promise((r) => setTimeout(r, 400)); await b.click(p.x, p.y, true); await b.until("caption.textContent.includes('on Cerro: 1 attempt by 1 of 3 activities')"); });
await scene('the mouse on a plot puts a disc on the map for each attempt compared', async () => { const r = JSON.parse(await b.js("JSON.stringify(document.querySelector('.plot canvas').getBoundingClientRect())")); await b.move(r.x + r.width / 2, r.y + r.height / 2); await b.until('discs.getLayers().length === 1'); });
await scene('the mouse on a climb in the list: it alone; on a ride not ticked: it is drawn for now', async () => {
  await b.move(700, 200); await b.js("document.querySelectorAll('.controls .head')[2].click()"); let r = await row('Avenida'); await b.move(r.x + 60, r.y); await b.until("pointed && pointed.name === 'Avenida' && " + dark + ' === 2');
  await b.move(700, 200); await b.until('!pointed && ' + dark + ' === 1');
  await b.js("document.querySelectorAll('.controls .head')[0].click()"); r = await row('Ride 3'); await b.click(r.x + 60, r.y); await b.until('routes.size === 2'); await b.until('guestRoute.getLayers().length === 1'); await b.move(700, 200); await b.until('guestRoute.getLayers().length === 0'); });
await scene('another selection: the page loads itself again, and keeps what is ticked and applied', async () => {
  await b.js("window.old = true"); execFileSync('sqlite3', [process.env.DB, 'delete from activity_selection where activity_id = 2']);
  await b.until("!window.old && things.length === 2 && " + ready, 10000); assert.equal(await b.js('routes.size'), 1); assert.equal(await b.js("applied.has('climbs')"), true); });
await b.close(); console.log('all', secs(up)); process.exit(failed ? 1 : 0);
