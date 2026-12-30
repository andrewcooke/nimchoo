const test = require('node:test'), assert = require('node:assert/strict'), { open } = require('./fake.js');
const dir = process.env.DATA, deg = 1 / 111195, at = (m) => [0, (m - 500) * deg];
const dark = (p) => p.js('parts ? parts.getLayers().filter((l) => l.options.color === look.route).length : 0');
const caption = (p) => p.ids.caption.textContent;
test('it opens with every ride drawn and nothing applied', async () => {
  const p = await open(dir); assert.equal(p.js('routes.size'), 3); assert.equal(dark(p), 0); assert.equal(caption(p), '');
  assert.deepEqual(p.asked.map((u) => new URL(u, 'http://x').searchParams.get('data')).sort(), ['elapsed', 'heartrate', 'path', 'places']);
});
test('climbs applied: the routes are faint but on it, and only there a click is a place; none ticked is no filter', async () => {
  const p = await open(dir), climbs = p.panel('Cerro');
  p.box(climbs, 'apply').click(); assert.equal(dark(p), 1); assert.ok(p.js("[...routes.values()].every((l) => l.options.color === look['route+ctxt'])"));
  p.click(...at(2500)); assert.match(caption(p), /: 2 of 3 activities, on Cerro .*\(r to reverse\)/);
  p.key('r'); assert.match(caption(p), /: 1 of 3 activities \(r to reverse\)/);
  p.click(...at(6000)); assert.equal(caption(p), '');
  p.box(climbs, 'Cerro').click(); assert.equal(dark(p), 0); assert.ok(p.js('[...routes.values()].every((l) => l.options.color === look.route)'));
});
test('a ride not ticked goes, its values are asked for without it, and it comes back while the mouse is on it', async () => {
  const p = await open(dir), rides = p.panel('activities'), asked = p.asked.length;
  p.box(rides, 'Ride 3').click(); await p.settled(230); assert.equal(p.js('routes.size'), 2);
  assert.deepEqual(p.asked.slice(asked).filter((u) => u.includes('heartrate')), ['/map?data=heartrate&things=1.2']);
  const row = rides.all((e) => e.className === 'item').find((e) => e.textContent.includes('Ride 3'));
  row.fire('mouseenter'); assert.equal(p.js('guestRoute.getLayers().length'), 1); row.fire('mouseleave'); assert.equal(p.js('guestRoute.getLayers().length'), 0);
});
test('another selection loads the page again; a change that is not of it does not; what is set is kept', async () => {
  const p = await open(dir); p.box(p.panel('Cerro'), 'apply').click(); p.click(...at(2500));
  p.fetch.changed('2'); await p.settled(); assert.equal(p.reloads(), 0);
  const q = await open(dir, { answers: { selection: '"other"' } }); q.fetch.changed('2'); await q.settled(); assert.equal(q.reloads(), 1);
  p.win.fire('pagehide'); const again = await open(dir, { kept: p.store }); assert.equal(caption(again), caption(p)); assert.equal(dark(again), 1);
});
test('x turns the plots to the time and back; values that cannot be loaded are said, and what was drawn goes', async () => {
  const p = await open(dir), plots = p.ids.plots, heads = () => plots.all((e) => e.className === 'head').map((e) => e.textContent.slice(2));
  assert.deepEqual(heads(), ['heart rate', 'elapsed time']); p.key('x'); await p.settled(); assert.deepEqual(heads(), ['heart rate', 'distance']);
  p.key('x'); await p.settled(); assert.deepEqual(heads(), ['heart rate', 'elapsed time']);
  const choice = plots.all((e) => e.tagName === 'SELECT')[0]; choice.value = 'speed'; choice.fire('change'); await p.settled();
  assert.match(plots.all((e) => e.className === 'said')[0].textContent, /could not load it/);
});
