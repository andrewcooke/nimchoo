// What the page of the map does, on what the program makes for it (`test_script.nim`, which says what is in the world:
// three rides on one road, the climb Cerro that two rode, from 1000m to 4000m of the first, and the segment Avenida)
const test = require('node:test'), assert = require('node:assert/strict'), { open } = require('./browser.js');
const fs = require('node:fs'), path = require('node:path');
const dir = process.env.DATA;
const at = (m) => [0, (m - 500) / 111195];                       // where the road is, so far from the start of the first ride
const dark = (p) => p.js('shownParts ? shownParts.getLayers().filter((l) => l.options.color === look.route).length : 0');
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
test('the plots are not drawn again when climbs are applied and there is no place, but they are when there is one', async () => {
  const p = await open(dir), apply = p.box(p.panel('Cerro'), 'apply'), shown = 'comparedIn(state).shown';
  p.js('(window.was = ' + shown + ', 0)');
  apply.click();
  assert.equal(dark(p), 1);
  assert.ok(p.js('window.was === ' + shown));
  p.click(...at(2500));
  p.js('(window.was = ' + shown + ', 0)');
  apply.click();
  assert.ok(p.js('window.was !== ' + shown));                     // (the ends of the climb were marked on them)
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
test('a search leaves what has it, whatever the capitals and accents, and the box for all is for those', async () => {
  const p = await open(dir), rides = p.panel('activities');
  assert.equal(p.listed(rides).length, 3);
  const field = p.search(rides, ' R\u00cdDE 3');
  assert.match(p.listed(rides).join('; '), /^[^;]*Ride 3$/);
  p.box(rides, 'all').click();
  await p.settled(230);
  assert.equal(p.title(rides), '2 of 3 activities');
  assert.equal(p.js('routes.size'), 2);
  for (const clear of [() => field.fire('keydown', { key: 'Escape' }), () => p.key('Escape')]) {
    p.search(rides, 'ride 3');
    assert.equal(p.listed(rides).length, 1);
    clear();
    assert.equal(p.listed(rides).length, 3);
  }
  assert.equal(p.box(rides, 'all').indeterminate, true);
});
test('Return ticks what a search found, and nothing else; if that is nothing, the boxes stay', async () => {
  const p = await open(dir), rides = p.panel('activities');
  p.search(rides, 'ride 3').fire('keydown', { key: 'Enter' });
  await p.settled(230);
  assert.equal(p.listed(rides).length, 3);
  assert.equal(p.title(rides), '1 of 3 activities');
  assert.equal(p.js('[...routes.keys()][0].id'), 3);
  p.search(rides, 'ride 2').fire('keydown', { key: 'Enter' });
  await p.settled(230);
  assert.equal(p.js('[...routes.keys()].map((t) => t.id).join()'), '2');
  p.search(rides, 'nowhere').fire('keydown', { key: 'Enter' });
  await p.settled(230);
  assert.equal(p.title(rides), '1 of 3 activities');
});
test('visible leaves ticked those drawn that are on the map as it is; if none is, the boxes stay', async () => {
  const p = await open(dir), rides = p.panel('activities'), visible = () => rides.all((e) => e.textContent === 'visible')[0].click();
  const look = (from, to) => p.js('map.getBounds = () => ({ pad() { return this; }, getSouth: () => -1, getNorth: () => 1, getWest: () => ' + at(from)[1] + ', getEast: () => ' + at(to)[1] + ' })');
  look(90000, 91000);
  visible();
  await p.settled(230);
  assert.equal(p.title(rides), '3 of 3 activities');
  p.box(rides, 'Ride 1').click();
  await p.settled(230);
  look(2000, 3000);
  visible();
  await p.settled(230);
  assert.equal(p.title(rides), '2 of 3 activities');            // (Ride 1 is there too, but was not drawn)
});
test('/ goes to the search of the list that is open, or opens the first', async () => {
  const p = await open(dir), rides = p.panel('activities'), field = () => rides.all((e) => e.type === 'search')[0];
  p.key('/');
  assert.ok(field().focused);
  field().blur();
  rides.all((e) => e.className === 'head')[0].click();
  assert.match(rides.className, /folded/);
  p.key('/');
  assert.ok(field().focused);
  assert.doesNotMatch(rides.className, /folded/);
});
test('a ride not ticked goes, and asks for nothing; it comes back while the mouse is on it', async () => {
  const p = await open(dir), rides = p.panel('activities'), asked = p.asked.length;
  p.box(rides, 'Ride 3').click();
  await p.settled(230);
  assert.equal(p.js('routes.size'), 2);
  const guests = () => p.js('guestRoute.getLayers().length');
  p.row(rides, 'Ride 3').fire('mouseenter');
  assert.equal(guests(), 1);
  p.row(rides, 'Ride 3').fire('mouseleave');
  assert.equal(guests(), 0);
  assert.equal(p.asked.length, asked);
});
test('a ride that was not ticked when the page was loaded asks for its own values, a moment after the mouse is on it', async () => {
  const first = await open(dir), rides = (p) => p.panel('activities');
  first.box(rides(first), 'Ride 3').click();
  await first.settled(230);
  const p = await open(dir, { kept: first.reload() }), asked = p.asked.length;
  assert.ok(p.asked.includes('/map?data=heartrate&things=1,2'));
  p.row(rides(p), 'Ride 3').fire('mouseenter');
  p.row(rides(p), 'Ride 3').fire('mouseleave');
  await p.settled(130);
  assert.equal(p.asked.length, asked);
  p.row(rides(p), 'Ride 3').fire('mouseenter');
  await p.settled(130);
  assert.deepEqual(p.asked.slice(asked), ['/map?data=heartrate&things=3', '/map?data=elapsed&things=3']);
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
test('left before it has drawn anything, it does not keep the whole world as the view', async () => {
  const never = () => new Promise(() => {});
  const p = await open(dir, { answers: { path: never } });
  const again = await open(dir, { kept: p.reload() });
  assert.equal(again.js('map').fitted, 1);
  const third = await open(dir, { kept: again.reload() });
  assert.equal(third.js('map').fitted, 0);
});
test('z, or the button under those of the zoom, fits the map to the routes again, though they are in sight', async () => {
  const p = await open(dir), map = p.js('map');
  assert.equal(map.fitted, 1);
  p.key('z');
  assert.equal(map.fitted, 2);
  map.zoomControl.getContainer().children[0].click();
  assert.equal(map.fitted, 3);
});
test('played, the rides go along the time together, to the end; paused they stay, and a place stops them', async () => {
  const p = await open(dir), played = () => p.js('state.played'), discs = () => p.js('discs.getLayers().length');
  p.key(' ');
  await p.settled(60);
  assert.ok(p.js('state.inTime && state.playing'));
  assert.ok(played() > 0);
  assert.equal(discs(), 3);
  p.key(' ');
  const there = played();
  await p.settled(30);
  assert.equal(played(), there);
  assert.equal(discs(), 3);
  p.js('change({ speed: 2000, zoom: [0, 100] })');
  p.key(' ');
  await p.settled(150);
  assert.ok(!p.js('state.playing'));
  assert.equal(played(), 100);
  p.key(' ');
  await p.settled(10);
  assert.ok(played() < 100);                                    // (from the start again)
  p.click(...at(2500));
  await p.settled();
  assert.equal(played(), null);
  assert.equal(discs(), 0);
});
test('the zoom of the plots is kept, whatever comes first of the paths and the values', async () => {
  const p = await open(dir);
  const store = p.reload();
  store['nch-map'] = JSON.stringify({ ...JSON.parse(store['nch-map']), zoom: [2, 3] });
  for (const late of [['heartrate', 'elapsed'], ['path', 'places']]) {
    const file = (name) => fs.readFileSync(path.join(dir, 'map-' + name + (name === 'places' ? '.json' : '.csv')), 'utf8');
    const answers = Object.fromEntries(late.map((name) => [name, async (response) => { await p.settled(30); return response(file(name)); }]));
    const again = await open(dir, { kept: store, answers });
    await again.settled(60);
    assert.deepEqual(again.js('JSON.stringify(graphs.sight())'), '[2,3]');
  }
});
test('a time compared at a place is from there exactly, however wide the steps are', async () => {
  // (one ride at 10m/s, a value each 200m; the place is between two)
  const steps = Array.from({ length: 30 }, (_, i) => i), csv = 'thing,' + steps.map((i) => (i * 0.2).toFixed(2)) + '\n1,' + steps.map((i) => i * 20) + '\n';
  const p = await open(dir, { answers: { elapsed: csv } });
  p.click(...at(2500));
  await p.settled();
  // (along the plot, on the line, to where the distance from the place is 0)
  const line = (share) => { for (let y = 0; y < 200; y += 4) { p.point(1, share, y); if (p.said(1)) return p.said(1); } return ''; };
  let share = 0.2;
  while (share < 0.8 && !line(share).startsWith('0.0km')) share += 0.0005;
  assert.match(line(share), /^0\.0km  -?0:0[01]/);
});
test('the ride the mouse is on, not ticked, is compared the other way too', async () => {
  const p = await open(dir), rides = p.panel('activities');
  p.box(rides, 'Ride 2').click();
  await p.settled(230);
  p.click(...at(2500));
  p.row(rides, 'Ride 2').fire('mouseenter');
  const from = () => p.js('comparedIn(state).shown.starts(state.over).length');
  assert.equal(from(), 1);
  p.key('r');
  assert.equal(from(), 0);
});
test('what the program says of a value is said; if the climbs cannot be had the routes are drawn all the same', async () => {
  const p = await open(dir, { answers: {
    heartrate: (response) => response('thing,0.00,0.01\n', { headers: { 'X-Nch-Warnings': encodeURIComponent('["no terrain"]') } }),
    places: (response) => response('no climbs today', { status: 500 })
  } });
  assert.match(caption(p), /no terrain/);
  assert.match(caption(p), /no climbs today/);
  assert.equal(p.js('routes.size'), 3);
});
test('a page that the server does not know says so and stops asking; a server that is away is asked less and less', async () => {
  const p = await open(dir, { answers: { changed: (response) => response('forbidden', { status: 403 }) } });
  assert.match(caption(p), /run `nch map` again/);
  const waits = p.waits;
  await p.settled(50);
  assert.equal(p.waits, waits);
  assert.deepEqual([0, 1, 2, 9].map((n) => p.js('laterMs(' + n + ')')), [3000, 6000, 12000, 60000]);
});
test('in a database made again what is kept by number is dropped, as the numbers are of other things', async () => {
  const p = await open(dir);
  p.box(p.panel('activities'), 'Ride 3').click();
  p.box(p.panel('Cerro'), 'apply').click();
  p.box(p.panel('Cerro'), 'Cerro').click();
  const store = p.reload(), same = await open(dir, { kept: store });
  assert.equal(same.js('routes.size + state.offSectors.size'), 2 + 1);
  const other = await open(dir, { kept: { ...store, 'nch-map': JSON.stringify({ ...JSON.parse(store['nch-map']), database: '1' }) } });
  assert.equal(other.js('routes.size + state.offSectors.size'), 3 + 0);
  assert.equal(dark(other), 1);
});
