// The lines of the plots as they are worked out (`lines.js`).
const test = require('node:test'), assert = require('node:assert/strict'), fs = require('node:fs'), vm = require('node:vm'), path = require('node:path');
const files = ['resource/web/axes.js', 'view/map/lines.js'].map((f) => path.join(__dirname, '../../../src/nimchoo/pkg', f));
const names = 'linesIn, clockOf, between, alongAt, kmAt, pathOf, heightAt, seconds, written, ticks';
const { linesIn, clockOf, between, alongAt, kmAt, pathOf, heightAt, seconds, written, ticks } =
  vm.compileFunction(files.map((f) => fs.readFileSync(f, 'utf8')).join('\n') + '\nreturn { ' + names + ' };', [], { filename: 'lines.js' })();
const a = { id: 1 }, line = (values, step = 0.1) => ({ thing: a, step, values: Float64Array.from(values) });

test('the lines of a file: a step, and a value or none at each; one of no thing here is left out', () => {
  const [l, ...more] = linesIn('thing,0.00,0.02,0.04\n1,5,,7.5\n9,1\n', new Map([[1, a]]));
  assert.equal(more.length, 0);
  assert.equal(l.thing, a);
  assert.equal(l.step, 0.02);
  assert.deepEqual([...l.values], [5, NaN, 7.5]);
});
test('a value between two steps, or the one there is', () => {
  const v = [1, 3, NaN, 5];
  assert.deepEqual([-1, 0, 0.5, 1.5, 2.5, 3, 9].map((i) => between(v, i)), [1, 1, 2, 3, 5, 5, 5]);
});
test('a clock goes evenly through a gap and never back, and says the distance at a time as it does the time at a distance', () => {
  const c = clockOf(line([0, 10, NaN, NaN, 40, 30, 60, NaN]));
  assert.deepEqual([...c.t], [0, 10, 20, 30, 40, 40, 60]);
  assert.ok(Math.abs(alongAt(c, 0.15) - 15) < 1e-9);
  assert.ok(Math.abs(kmAt(c, 15) - 0.15) < 1e-9);
  assert.ok(Math.abs(kmAt(c, 40) - 0.5) < 1e-9);                 // (stopped: the last of where it was)
  for (const x of [-1, 61, NaN]) assert.ok(Number.isNaN(kmAt(c, x)));
  assert.equal(alongAt(c, 99), 60);
});
test('with no clock x is the distance; with one not known, there is no x', () => {
  assert.equal(alongAt(null, 3), 3);
  assert.equal(kmAt(null, 3), 3);
  assert.ok(Number.isNaN(alongAt(undefined, 3)) && Number.isNaN(kmAt(undefined, 3)));
});
test('a line is drawn from a place, less what it was there, and only as far as is in sight', () => {
  const l = line([0, 10, 20, 30, 40, 50], 1);
  assert.deepEqual(pathOf(l, null, 2, [-9, 9], 100, { fromPlace: true }), [[-2, -20], [-1, -10], [0, 0], [1, 10], [2, 20], [3, 30]]);
  assert.deepEqual(pathOf(l, null, 2, [-9, 9], 100, { asDistance: true })[0], [-2, -2]);
  assert.deepEqual(pathOf(l, null, 0, [2, 3], 100).map(([x]) => x), [1, 2, 3, 4]);
  assert.deepEqual(pathOf(l, undefined, 0, [0, 5], 100), []);
});
test('with more values than pixels a point is the mean of several', () => {
  const path = pathOf(line(Array.from({ length: 1001 }, (_, i) => i % 2), 1), null, 0, [0, 1000], 100);
  assert.ok(path.length >= 100 && path.length <= 102);
  assert.ok(path.slice(0, 100).every(([, v]) => v === 0.5));
});
test('the height of a line between two of its points; none outside, or in a gap', () => {
  const path = [[0, 1], [2, 5], [3, NaN], [4, 0]];
  assert.equal(heightAt(path, 1), 3);
  for (const x of [-1, 2.5, 5]) assert.ok(Number.isNaN(heightAt(path, x)));
});
test('numbers as they are written', () => {
  assert.deepEqual([0, 61, -61, 3600, 36061].map(seconds), ['0:00', '1:01', '-1:01', '1:00:00', '10:01:01']);
  assert.deepEqual([written(61, 's'), written(1.234, 'km'), written(140.04, 'bpm')], ['1:01', '1.23km', '140.0bpm']);
  assert.deepEqual(ticks(0, 1, 5, 'km').map((t) => t.text), ['0.0', '0.2', '0.4', '0.6', '0.8', '1.0']);
  assert.deepEqual(ticks(-60, 300, 4, 's').map((t) => t.text), ['0:00', '2:00', '4:00']);
});
