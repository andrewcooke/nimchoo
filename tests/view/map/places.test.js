// Where the things of the map are along their paths, and where they pass a place (`places.js`), on roads made of
// points.
const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), vm = require('node:vm'), path = require('node:path');
const file = path.join(__dirname, '../../../src/nimchoo/pkg/view/map/places.js');
const names = 'pathsOf, pointAt, passesOf, sameWay, reversed, placeNear, passing, sectorsOf, sectorsAt, stretchAt, partsOn, endNear, piecesOf, seenOf, isIn';
const { pathsOf, pointAt, passesOf, sameWay, reversed, placeNear, passing, sectorsOf, sectorsAt, stretchAt, partsOn, endNear, piecesOf, seenOf, isIn } =
  vm.compileFunction(fs.readFileSync(file, 'utf8') + '\nreturn { ' + names + ' };', [], { filename: file })();
const near = (a, b, by = 1e-3) => assert.ok(Math.abs(a - b) <= by, a + ' is not ' + b);

// a path through points [east, north] in metres, at the equator, a corner every 10 m
const deg = 1 / 111195;
function road(...at) {
  const km = [], lat = [], lon = [];
  let far = 0;
  at.forEach(([e, n], i) => {
    if (!i) { km.push(0); lat.push(n * deg); lon.push(e * deg); return; }
    const [e0, n0] = at[i - 1], long = Math.hypot(e - e0, n - n0), steps = Math.ceil(long / 10);
    for (let k = 1; k <= steps; k++) { km.push(far + long * k / steps / 1000); lat.push((n0 + (n - n0) * k / steps) * deg); lon.push((e0 + (e - e0) * k / steps) * deg); }
    far += long / 1000;
  });
  return { km: Float64Array.from(km), lat: Float64Array.from(lat), lon: Float64Array.from(lon) };
}
const a = { id: 1, name: 'a' }, b = { id: 2, name: 'b' }, c = { id: 3, name: 'c' };
const byId = new Map([a, b, c].map((t) => [t.id, t]));

test('the paths of a file: threes of numbers, NaN at a break; one of no thing here is left out', () => {
  const p = pathsOf('1,0.000,1.0,2.0,,,,0.500,1.1,2.1\n9,0.000,1.0,2.0\n', byId);
  assert.deepEqual([...p.keys()], [a]);
  assert.deepEqual([...p.get(a).km], [0, NaN, 0.5]);
  assert.deepEqual([...p.get(a).lon], [2, NaN, 2.1]);
});
test('a point between two corners, and at each side of a break; none outside or in a break', () => {
  const p = pathsOf('1,0,0,0,1,0,1,,,,2,0,2,3,0,3', byId).get(a);
  near(pointAt(p, 0.5).lon, 0.5);
  near(pointAt(p, 2.25).lon, 2.25);
  for (const km of [0, 1, 2, 3]) assert.equal(pointAt(p, km)?.lon, km);
  for (const km of [-0.1, 1.5, 3.1]) assert.equal(pointAt(p, km), null);
});
test('there and back is two passes, one each way', () => {
  const p = road([0, 0], [2000, 0], [0, 0]), q = passesOf(p, 0, 1000 * deg, 50);
  assert.equal(q.length, 2);
  near(q[0].km, 1);
  near(q[1].km, 3);
  near(q[0].east, 1);
  near(q[1].east, -1);
  assert.ok(!sameWay(q[0], q[1]));
  assert.ok(sameWay(q[0], reversed(q[1])));
});
test('at a hairpin only the nearest leg passes, and up is not down', () => {
  const up = road([0, 0], [600, 0], [600, 30], [0, 30]), down = road([0, 30], [600, 30], [600, 0], [0, 0]);
  for (const n of [0, 30]) {
    const [q, ...more] = passesOf(up, n * deg, 590 * deg, 50), [r] = passesOf(down, n * deg, 590 * deg, 50);
    assert.equal(more.length, 0);
    near(q.lat / deg, n, 0.1);
    assert.ok(!sameWay(q, r));
    assert.ok(sameWay(q, reversed(r)));
  }
});
test('a hairpin recorded 20 m beside itself: near its tip the way down is not the way up, though both go east there', () => {
  const up = road([0, -150], [600, 0], [0, 150]), down = road([0, 130], [600, -20], [0, -170]);
  const [q] = passesOf(up, -10 * deg, 560 * deg, 50), [r] = passesOf(down, -10 * deg, 560 * deg, 50);
  near(q.east, 1, 0.3);
  near(r.east, 1, 0.3);
  assert.ok(!sameWay(q, r));
});
test('a click is on the nearest route that counts, the way that most go there', () => {
  const east = road([0, 0], [2000, 0]), west = road([2000, 10], [0, 10]);
  const paths = new Map([[a, west], [b, east], [c, east]]);
  const at = placeNear(paths, 9 * deg, 1000 * deg, 50, () => true);
  near(at.lat / deg, 10, 0.1);
  near(at.east, 1);
  near(placeNear(paths, 9 * deg, 1000 * deg, 50, (t) => t !== a).lat, 0);
  assert.equal(placeNear(paths, 500 * deg, 1000 * deg, 50, () => true), null);
  assert.equal(passing(west, at).length, 0);
  assert.equal(passing(west, reversed(at)).length, 1);
});
const said = [{ id: '7', kind: 'climbs', name: 'Up', gates: [[[1, 2], [3, 4]]], on: [[1, 0.5, 1.5], [1, 3, 3.5], [2, 0.5, 1.5]] },
              { id: '8', kind: 'segments', name: 'Flat', gates: [], on: [[1, 1, 2]] }, { id: '9', kind: 'climbs', name: 'none', gates: [], on: [[99, 0, 1]] }];
test('the sectors that things were on, each with its stretches; gates turned to [lat, lon]', () => {
  const s = sectorsOf(said, byId);
  assert.deepEqual([...s.keys()], ['7', '8']);
  assert.deepEqual(s.get('7').gates, [[[2, 1], [4, 3]]]);
  assert.deepEqual(s.get('7').of.get(a), [[0.5, 1.5], [3, 3.5]]);
  assert.match(s.get('7').label, /ridden by 2 of them/);
  assert.deepEqual(stretchAt(s.get('7'), a, 1.52), [0.5, 1.5]);
  assert.equal(stretchAt(s.get('7'), a, 1.6), undefined);
});
test('the parts of the paths on sectors: those that overlap are one, from end to end', () => {
  const s = sectorsOf(said, byId), paths = new Map([[a, road([0, 0], [5000, 0])]]);
  const ends = partsOn(paths, [...s.values()]).map(({ points }) => [points[0], points[points.length - 1]].map(([, lon]) => Math.round(lon / deg)));
  assert.deepEqual(ends, [[500, 2000], [3000, 3500]]);
});
test('the sectors at a place, that asked for first, then the most ridden; and the end near a click', () => {
  const s = sectorsOf(said, byId), p = road([0, 0], [5000, 0]), paths = new Map([[a, p], [b, p]]), at = { lat: 0, lon: 1200 * deg };
  assert.deepEqual(sectorsAt(s, paths, at).map((h) => h.sector.name), ['Up', 'Flat']);
  assert.deepEqual(sectorsAt(s, paths, at, s.get('8')).map((h) => h.sector.name), ['Flat', 'Up']);
  assert.equal(endNear(s, paths, { lat: 0, lon: 1005 * deg }, 50).sector.name, 'Flat');
  assert.equal(endNear(s, paths, { lat: 0, lon: 1200 * deg }, 50), null);
});
test('a part of a path stops at a break in it, and goes on after', () => {
  const p = pathsOf('1,0,0,0,1,0,1,,,,2,0,2,3,0,3', byId), on = sectorsOf([{ ...said[0], on: [[1, 0.5, 2.5]] }], byId);
  assert.deepEqual(partsOn(p, [...on.values()]).map((piece) => piece.points.map(([, lon]) => lon)), [[0.5, 1], [2, 2.5]]);
});
test('a place that a thousand rides pass, there and back, is found at once', () => {
  const p = road([0, 0], [2000, 0], [0, 0]), paths = new Map(Array.from({ length: 1000 }, (_, id) => [{ id }, p]));
  const start = performance.now(), at = placeNear(paths, 0, 1000 * deg, 50, () => true), ms = performance.now() - start;
  near(at.east, 1);
  assert.ok(ms < 500, ms + ' ms');
});
test('what is seen of a path: the corners that show at a scale, and none that is out of sight', () => {
  // (a road east with a bend 5 m to the side at 300 m and one of 40 m at 700 m)
  const p = road([0, 0], [300, 5], [600, 0], [700, 40], [800, 0], [1000, 0]), pieces = piecesOf(p), all = { south: -1, west: -1, north: 1, east: 1 };
  const east = (lines) => lines.map((l) => l.map(([, lon]) => Math.round(lon / deg)));
  assert.equal(seenOf(pieces, 0, all)[0].length, p.km.length);
  assert.deepEqual(east(seenOf(pieces, 1, all)), [[0, 300, 600, 700, 800, 1000]]);
  assert.deepEqual(east(seenOf(pieces, 10, all)), [[0, 600, 700, 800, 1000]]);
  assert.deepEqual(east(seenOf(pieces, 100, all)), [[0, 1000]]);
  const box = (west, east) => ({ ...all, west: west * deg, east: east * deg });
  assert.deepEqual(east(seenOf(pieces, 10, box(100, 200))), [[0, 600]]); // (both ends of it are out of sight)
  assert.deepEqual(east(seenOf(pieces, 10, box(650, 660))), [[600, 700]]);
  assert.deepEqual(seenOf(pieces, 10, box(1100, 1200)), []);
});
test('a path is in a box if any of it goes through, though no corner is there; not if it goes round a corner of it', () => {
  const pieces = piecesOf({ km: [0, 1], lat: [0, 10], lon: [0, 10] }), box = (south, west, north, east) => ({ south, west, north, east });
  assert.ok(isIn(pieces, box(4, 4, 6, 6)));
  assert.ok(isIn(pieces, box(-1, -1, 11, 11)));
  assert.ok(!isIn(pieces, box(6, 1, 9, 4)));                    // (within its bounds, but the line is not there)
  assert.ok(!isIn(pieces, box(11, 11, 12, 12)));
  assert.ok(isIn(piecesOf({ km: [0, 1], lat: [5, 5], lon: [0, 10] }), box(4, 4, 6, 6)));
});
