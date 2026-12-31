// What the plots draw, worked out: the lines of the values (view/map/lines.nim, `linesCsv`), what they are along, and
// numbers as they are written.  A line is a row of the file: { thing, step (the km from a value to the next), values
// (NaN: none) }.
//
// Along x is the distance of a thing, in km, or its time, in seconds.  A **clock** says which: null for the distance,
// or for the time { step, t }, the seconds since it started at each step of its distance; undefined if that is not
// known.

function linesIn(csv, byId) {
  const rows = csv.trimEnd().split('\n').map((r) => r.split(','));
  const head = rows.shift(), step = head.length > 2 ? Number(head[2]) - Number(head[1]) : 1;
  return rows.map((r) => ({
    thing: byId.get(Number(r[0])), step, values: Float64Array.from(r.slice(1), (v) => (v === '' ? NaN : Number(v)))
  })).filter((r) => r.thing);
}

// the clock of a thing, of its line of the time: with no value missing (in a gap it goes evenly), and never less than
// before
function clockOf({ step, values }) {
  const t = values.slice();
  let last = -1;
  for (let i = 0; i < t.length; i++) {
    if (Number.isNaN(t[i])) continue;
    if (last >= 0) t[i] = Math.max(t[i], t[last]);
    for (let j = last + 1; j < i; j++) t[j] = last < 0 ? t[i] : t[last] + (t[i] - t[last]) * (j - last) / (i - last);
    last = i;
  }
  return { step, t: t.slice(0, last + 1) };
}

// the value at a step that need not be whole: between those either side, or the one there is (its first or last,
// outside them)
function between(values, step) {
  const i = Math.max(0, Math.min(values.length - 1, step)), k = Math.floor(i);
  const a = values[k], b = k + 1 < values.length ? values[k + 1] : NaN;
  return Number.isNaN(b) ? a : Number.isNaN(a) ? b : a + (b - a) * (i - k);
}

// what a distance is along x (along the time one past the end is its end), and the distance that an x is (NaN: none)
function alongAt(clock, km) {
  if (clock === null) return km;
  return clock && clock.t.length ? between(clock.t, km / clock.step) : NaN;
}
function kmAt(clock, x) {
  if (clock === null) return x;
  if (!clock || !clock.t.length) return NaN;
  const { t, step } = clock;
  if (!(x >= t[0] && x <= t[t.length - 1])) return NaN;
  let a = 0, b = t.length - 1;                                    // (the last step at or before x)
  while (a < b) { const m = Math.ceil((a + b) / 2); if (t[m] <= x) a = m; else b = m - 1; }
  return (a + 1 < t.length ? a + (x - t[a]) / (t[a + 1] - t[a]) : a) * step;
}

// a line as it is drawn: points [x, value], x from where the thing was at distance `from`, for the x from a to b and
// one more each side, as many values to a point as there are to a pixel (`pixels` wide), their mean; the groups stay
// the same as the view moves.  `fromPlace`: the values are less what it was there; `asDistance`: they are the distance
// ridden, whatever the line has
function pathOf({ step, values }, clock, from, [a, b], pixels, { fromPlace = false, asDistance = false } = {}) {
  const path = [], end = values.length - 1, x0 = alongAt(clock, from), whole = alongAt(clock, end * step);
  if (Number.isNaN(x0)) return path;
  const base = fromPlace ? between(values, from / step) : 0;
  const valueAt = asDistance ? (i) => i * step - from : (i) => values[i] - base;
  const group = whole > 0 ? Math.max(1, Math.floor((b - a) * end / whole / pixels)) : 1;
  const stepAt = (x, outside) => { const km = kmAt(clock, x + x0); return Number.isNaN(km) ? outside : km / step / group; };
  const lastGroup = Math.ceil(end / group);
  const first = Math.max(0, Math.floor(stepAt(a, a + x0 > whole ? lastGroup : 0)) - 1);
  const last = Math.min(lastGroup, Math.ceil(stepAt(b, b + x0 < 0 ? 0 : lastGroup)) + 1);
  for (let g = first; g <= last; g++) {
    let sum = 0, n = 0;
    for (let i = g * group; i < (g + 1) * group && i <= end; i++) { const v = valueAt(i); if (!Number.isNaN(v)) { sum += v; n++; } }
    path.push([alongAt(clock, (g * group + (group - 1) / 2) * step) - x0, n ? sum / n : NaN]);
  }
  return path;
}
// what a line is at x, as it is drawn (NaN: it is not there)
function heightAt(path, x) {
  let a = 0, b = path.length - 1;
  if (b < 0 || !(x >= path[0][0] && x <= path[b][0])) return NaN;
  while (b - a > 1) { const m = (a + b) >> 1; if (path[m][0] <= x) a = m; else b = m; }
  const [x0, v0] = path[a], [x1, v1] = path[b];
  return x1 > x0 ? v0 + (v1 - v0) * (x - x0) / (x1 - x0) : v0;
}

function seconds(v) {
  const s = Math.round(Math.abs(v)), two = (n) => String(n).padStart(2, '0');
  return (v < 0 ? '-' : '') + (s >= 3600 ? Math.floor(s / 3600) + ':' + two(Math.floor(s / 60) % 60) : Math.floor(s / 60)) + ':' + two(s % 60);
}
const written = (v, unit) => (unit === 's' ? seconds(v) : v.toFixed(unit === 'km' ? 2 : 1) + unit);
// the round numbers from a to b, about `n` of them (times: round in minutes and hours)
function ticks(a, b, n, unit) {
  const least = (b - a) / Math.max(1, n);
  const power = Math.pow(10, Math.floor(Math.log10(least)));
  let step = [1, 2, 5, 10].map((m) => m * power).find((s) => s >= least * 0.999);
  if (unit === 's') step = [1, 2, 5, 10, 30, 60, 120, 300, 600, 1800, 3600, 7200, 18000, 36000].find((s) => s >= least) || 86400;
  const digits = Math.max(0, -Math.floor(Math.log10(step) + 1e-9));
  const all = [];
  for (let k = Math.ceil(a / step - 1e-9); k * step <= b + step * 1e-9; k++)
    all.push({ at: k * step, text: unit === 's' ? seconds(k * step) : (k * step).toFixed(digits) });
  return all;
}

// the lines had so far, each asked for once: `request(name, things)` gives a file of them, and `arrived()` is told when
// there are more, or there will not be.  With very many together their steps are wide (view/map/lines.nim, `stepsFor`),
// wider than `finest`: those are asked for again when far fewer are wanted
function lineStore(request, byId, timeName, finest, arrived) {
  const had = new Map(), failures = new Map(), clocks = new WeakMap(); // by the name of the value; the clocks, by their line
  const of = (name) => { if (!had.has(name)) had.set(name, { rows: new Map(), asked: new Set(), waiting: Promise.resolve() }); return had.get(name); };
  const store = {
    version: 0,                                                   // another when there are other lines
    // ask for the lines of some things that there are not yet; resolves when all asked for are there, or cannot be had
    want(name, things) {
      const { rows, asked } = of(name);
      const coarse = (row) => row && row.step > finest * 1.5 && row.among > things.length * 1.5;
      const some = things.filter((t) => !asked.has(t) && (!rows.has(t) || coarse(rows.get(t))));
      if (!some.length) return of(name).waiting;
      for (const t of some) asked.add(t);
      failures.delete(name);
      const got = request(name, some).then((csv) => {
        for (const t of some) rows.set(t, null);
        for (const line of linesIn(csv, byId)) rows.set(line.thing, { ...line, among: some.length });
      }, (e) => { failures.set(name, e.message); }).then(() => {
        for (const t of some) asked.delete(t);
        store.version++;
        arrived();
      });
      return (of(name).waiting = Promise.all([of(name).waiting, got]));
    },
    // the lines there are, of some things, in their order
    lines: (name, things) => things.map((t) => of(name).rows.get(t)).filter((row) => row),
    waiting: (name, things) => things.some((t) => of(name).asked.has(t)),
    failure: (name) => failures.get(name),
    // the clock of a thing along the time, if its line of it is there
    clock(thing) {
      const row = of(timeName).rows.get(thing);
      if (row && !clocks.has(row)) clocks.set(row, clockOf(row));
      return row ? clocks.get(row) : undefined;
    }
  };
  return store;
}
