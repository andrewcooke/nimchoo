// What the page of the map does, on what the program makes for it (`test_script.nim`, which says what is in the world: three
// rides on one road, the climb Cerro that two rode, from 1000m to 4000m of the first, and the segment Avenida)
const test = require('node:test'), assert = require('node:assert/strict'), { open } = require('./browser.js');
const dir = process.env.DATA;
const at = (m) => [0, (m - 500) / 111195];                       // where the road is, so far from the start of the first ride
const dark = (p) => p.js('parts ? parts.getLayers().filter((l) => l.options.color === look.route).length : 0');
const faint = (p) => p.js("[...routes.values()].every((l) => l.options.color === look['route+ctxt'])");
const caption = (p) => p.ids.caption.textContent;
const asks = (p) => p.asked.map((u) => new URL(u, 'http://x').searchParams.get('data'));

test('it opens with every ride drawn and nothing applied', async () => {
  const p = await open(dir);
  assert.equal(p.js('routes.size'), 3);
  assert.equal(dark(p), 0);
  assert.equal(caption(p), '');
  assert.deepEqual(asks(p).sort(), ['elapsed', 'heartrate', 'path', 'places']);
});
test('climbs applied: the routes are faint but on it, and only there a click is a place; none ticked is no filter', async () => {
  const p = await open(dir), climbs = p.panel('Cerro');
  p.box(climbs, 'apply').click();
  assert.equal(dark(p), 1);
  assert.ok(faint(p));
  p.click(...at(2500));
  assert.match(caption(p), /: 2 of 3 activities, on Cerro .*\(r to reverse\)/);
  p.key('r');
  assert.match(caption(p), /: 1 of 3 activities \(r to reverse\)/);
  p.click(...at(6000));
  assert.equal(caption(p), '');
  p.box(climbs, 'Cerro').click();
  assert.equal(dark(p), 0);
  assert.ok(!faint(p));
});
test('a list of filters says how many are ticked and of what kind, even if there is one', async () => {
  const p = await open(dir), climbs = p.panel('Cerro');
  assert.equal(p.title(climbs), '1 of 1 climb filters');
  p.box(climbs, 'Cerro').click();
  assert.equal(p.title(climbs), '0 of 1 climb filters');
  assert.equal(p.title(p.panel('activities')), '3 of 3 activities');
});
test('a ride not ticked goes, its values are asked for without it, and it comes back while the mouse is on it', async () => {
  const p = await open(dir), rides = p.panel('activities'), asked = p.asked.length;
  p.box(rides, 'Ride 3').click();
  await p.settled(230);
  assert.equal(p.js('routes.size'), 2);
  assert.deepEqual(p.asked.slice(asked).filter((u) => u.includes('heartrate')), ['/map?data=heartrate&things=1.2']);
  const guests = () => p.js('guestRoute.getLayers().length');
  p.row(rides, 'Ride 3').fire('mouseenter');
  assert.equal(guests(), 1);
  p.row(rides, 'Ride 3').fire('mouseleave');
  assert.equal(guests(), 0);
});
test('another selection loads the page again; a change that is not of it does not; what is set is kept', async () => {
  const p = await open(dir);
  p.box(p.panel('Cerro'), 'apply').click();
  p.click(...at(2500));
  p.changed('2');
  await p.settled();
  assert.equal(p.reloads, 0);
  const other = await open(dir, { answers: { selection: '"other"' } });
  other.changed('2');
  await other.settled();
  assert.equal(other.reloads, 1);
  const again = await open(dir, { kept: p.reload() });
  assert.equal(caption(again), caption(p));
  assert.equal(dark(again), 1);
});
test('x turns the plots to the time and back; values that cannot be loaded are said', async () => {
  const p = await open(dir);
  assert.deepEqual(p.plotted(), ['heart rate', 'elapsed time']);
  p.key('x');
  await p.settled();
  assert.deepEqual(p.plotted(), ['heart rate', 'distance']);
  p.key('x');
  await p.settled();
  assert.deepEqual(p.plotted(), ['heart rate', 'elapsed time']);
  p.choose(0, 'speed');
  await p.settled();
  assert.match(p.said(0), /could not load it/);
});
