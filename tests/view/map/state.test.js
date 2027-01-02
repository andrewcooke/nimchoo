// The state of the page and what is worked out from it (`state.js`), and the lines had so far (`lineStore`,
// `lines.js`).
const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), vm = require('node:vm'), path = require('node:path');
const names = 'stateOf, keptOf, spanOf, converted, clockOf, onChange, lineStore, playedOn, markedAt';
const source = ['resource/web/changes.js', 'resource/web/axes.js', ...['places.js', 'lines.js', 'state.js'].map((f) => 'view/map/' + f)]
  .map((f) => fs.readFileSync(path.join(__dirname, '../../../src/nimchoo/pkg', f), 'utf8'));
const { stateOf, keptOf, spanOf, converted, clockOf, onChange, lineStore, playedOn, markedAt } = vm.compileFunction(source.join('\n') + '\nreturn { ' + names + ' };')();
const things = [1, 2, 3].map((id) => ({ id })), byId = new Map(things.map((t) => [t.id, t]));
const page = { database: 'd', things, values: [{ name: 'a' }, { name: 'b', shown: true }, { name: 'c' }] };

test('a page begins with all ticked, and the values that are shown at first', () => {
  const s = stateOf({}, page);
  assert.deepEqual([s.off.size, s.applied.size, s.place, s.zoom, s.inTime], [0, 0, null, null, false]);
  assert.deepEqual(s.values, ['b', 'a']);
});
test('what is kept is what was set, but not where the mouse was', () => {
  const at = { lat: 1, lon: 2 }, place = { ...at, before: at, after: at };
  const set = { ...stateOf({}, page), off: new Set([2]), offSectors: new Set(['7']), applied: new Set(['climbs']), speed: 50, place, sector: '7', values: ['c', 'b'], inTime: true, zoom: [1, 2] };
  const again = stateOf(JSON.parse(JSON.stringify(keptOf({ ...set, over: things[0], cursor: 3, played: 7, playing: true }, 'd'))), page);
  assert.deepEqual(again, set);
  const other = stateOf(keptOf(set, 'd'), { ...page, database: 'e' });
  assert.deepEqual([other.off.size, other.offSectors.size, other.sector, other.applied.size, other.zoom], [0, 0, null, 1, [1, 2]]);
});
test('what is kept and means nothing now is dropped', () => {
  const s = stateOf({ database: 'd', off: [1, 2, 3], values: ['gone', 'c'], zoom: [2, 1], place: { lat: 1 }, applied: 'x' }, page);
  assert.deepEqual([s.off.size, s.values, s.zoom, s.place, s.applied.size], [0, ['b', 'c'], null, null, 0]);
});
test('what is played goes from one end of what is in sight to the other, so much faster than it was, and stops', () => {
  assert.deepEqual(playedOn({ played: null, speed: 100 }, 0, [-60, 600]), { played: -60, playing: true });
  assert.deepEqual(playedOn({ played: 0, speed: 100 }, 50, [-60, 600]), { played: 5, playing: true });
  assert.deepEqual(playedOn({ played: 0, speed: 100 }, 50, [100, 600]), { played: 105, playing: true });
  assert.deepEqual(playedOn({ played: 599, speed: 100 }, 50, [-60, 600]), { played: 600, playing: false });
});
test('the mouse is marked on the plots, or what is played, which is alone while it plays', () => {
  assert.equal(markedAt({ cursor: null, played: null, playing: false }), null);
  assert.equal(markedAt({ cursor: 3, played: 0, playing: false }), 3);
  assert.equal(markedAt({ cursor: null, played: 0, playing: false }), 0);
  assert.equal(markedAt({ cursor: 3, played: 0, playing: true }), 0);
});
test('the x in sight is within what there is', () => {
  const full = [-2, 10];
  assert.equal(spanOf(null, full, true), full);
  assert.deepEqual(spanOf([1, 3], full, true), [1, 3]);
  assert.deepEqual(spanOf([-5, 5], full, true), [-2, 8]);
  assert.deepEqual(spanOf([8, 12], full, true), [6, 10]);
  assert.equal(spanOf([-1, 3], full, false), full);              // (it was round a place)
  assert.equal(spanOf([20, 30], full, true), full);
});
test('a view along the distance is one along the time, and back', () => {
  const clock = clockOf({ step: 1, values: [0, 100, 300, 400] });
  assert.deepEqual(converted([-1, 1], null, clock, 1), [-100, 200]);
  assert.deepEqual(converted([-100, 200], clock, null, 1), [-1, 1]);
  assert.deepEqual(converted([-9, 9], null, clock, 1), [-100, 300]);
});
test('a function of what has not changed is not run again', () => {
  let runs = 0;
  const f = onChange((a, b) => { runs++; return a + b; });
  assert.deepEqual([f(1, 2), f(1, 2), f(2, 2), f(1, 2)], [3, 3, 4, 3]);
  assert.equal(runs, 3);
});
test('a line is asked for once, one that is missing is not asked for again, and one that failed is', async () => {
  const asked = [];
  let fail = false;
  const store = lineStore((name, some) => {
    asked.push(name + some.map((t) => t.id));
    return fail ? Promise.reject(new Error('no')) : Promise.resolve('thing,0.00,0.01\n' + some.filter((t) => t.id !== 2).map((t) => t.id + ',1,2\n').join(''));
  }, byId, 'time', 0.01, () => {});
  store.want('a', things);
  assert.ok(store.waiting('a', things));
  await store.want('a', things);
  await store.want('a', things.slice(1));
  assert.deepEqual(asked, ['a1,2,3']);
  assert.ok(!store.waiting('a', things));
  assert.deepEqual(store.lines('a', things).map((l) => l.thing.id), [1, 3]);
  fail = true;
  await store.want('time', things);
  assert.equal(store.failure('time'), 'no');
  assert.equal(store.clock(things[0]), undefined);
  fail = false;
  await store.want('time', things);
  assert.equal(store.failure('time'), undefined);
  assert.deepEqual([...store.clock(things[0]).t], [1, 2]);
});
test('lines with wide steps are asked for again when far fewer are wanted', async () => {
  const asked = [];
  const store = lineStore((name, some) => {
    asked.push(some.length);
    return Promise.resolve('thing,0.00,' + (some.length > 2 ? '0.02' : '0.01') + '\n' + some.map((t) => t.id + ',1,2\n').join(''));
  }, byId, 'time', 0.01, () => {});
  await store.want('a', things);
  await store.want('a', things.slice(1));
  await store.want('a', things.slice(1));
  assert.deepEqual(asked, [3]);                                   // (two of three: they would not be much finer)
  await store.want('a', things.slice(2));
  await store.want('a', things.slice(2));
  assert.deepEqual(asked, [3, 1]);
});
