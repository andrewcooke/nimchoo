// What is set on the page, and what is shown because of it.  All that the person has set is in one object, the
// **state**, which only `change` (map.js) replaces; whatever else there is, is worked out from it and from the data.
// The state is:
//
// - off, offSectors: the numbers of the activities, and of the climbs and segments, not ticked;
//   applied: the kinds of those whose list is applied (Sets, never changed: another takes their place)
// - place: where the things are compared (`placeNear`), or null; sector: the one whose attempts are, by its number, or
//   null
// - values: the names of those plotted; inTime: whether they are along the time; zoom: the x in sight, or null for all
// - over, overSector: what the mouse is on in the lists, or null; visited: the same as over, after a moment, if it is
//   not ticked; cursor: the x that the mouse is at on a plot, or null
// - played: how far they have been played, an x along the time, or null; playing: whether they are; speed: one of
//   `speeds`, how much faster than it was
const speeds = [10, 20, 50, 100, 200, 500, 1000, 2000], usualSpeed = 200;

// (what is played is from the start, or the place, along the time: it stops when one of these is another)
const stopped = { played: null, playing: false };

// the state that a page starts with: what was `kept` of the page before (`keptOf`) that still means something.  Of the
// numbers, those in the same `database` only, as in another they are of other things; new things are ticked, and all if
// none would be
function stateOf(kept, { database, things, values }) {
  const list = (v) => (Array.isArray(v) ? v : []), isAt = (p) => !!p && Number.isFinite(p.lat) && Number.isFinite(p.lon);
  const numbered = kept.database === database ? kept : {};
  const off = new Set(list(numbered.off)), named = (name) => values.some((v) => v.name === name);
  const usual = values.filter((v) => v.shown).concat(values).map((v) => v.name), asked = list(kept.values);
  const zoom = list(kept.zoom);
  return {
    off: things.some((t) => !off.has(t.id)) ? off : new Set(),
    offSectors: new Set(list(numbered.offSectors)),
    applied: new Set(list(kept.applied)),
    place: isAt(kept.place) && isAt(kept.place.before) && isAt(kept.place.after) ? kept.place : null,
    sector: typeof numbered.sector === 'string' ? numbered.sector : null,
    values: [0, 1].map((k) => (named(asked[k]) ? asked[k] : usual[k] || usual[0])),
    inTime: kept.inTime === true,
    zoom: zoom.length === 2 && zoom.every(Number.isFinite) && zoom[1] > zoom[0] ? zoom : null,
    speed: speeds.includes(kept.speed) ? kept.speed : usualSpeed,
    over: null, overSector: null, visited: null, cursor: null, ...stopped
  };
}
// what is kept of a state when the page is left: all but where the mouse is, and what is played
function keptOf({ over, overSector, visited, cursor, played, playing, ...set }, database) {
  return { ...set, database, off: [...set.off], offSectors: [...set.offSectors], applied: [...set.applied] };
}

// the x that is marked on the plots, and where the things are then on the map: the mouse's, or else what is played,
// which while it plays is alone
const markedAt = ({ cursor, played, playing }) => (playing || cursor === null ? played : cursor);
// what is played, some milliseconds later, from one end of the x in sight to the other, where it stops
function playedOn({ played, speed }, ms, [from, to]) {
  const at = Math.max(from, played === null ? from : played) + speed * ms / 1000;
  return at < to ? { played: at, playing: true } : { played: to, playing: false };
}

// the things ticked and where they pass the place, whatever climbs and segments are picked out: { ticked (the things),
// paths (of those that have one, in their order), sectors (those that any of them was on), others (whether any goes the
// other way), shown (what the plots show, below), from(passes, parts) (that for others) }
function passingOf({ off, place }, { things, paths: all, places }) {
  const ticked = things.filter((t) => !off.has(t.id));
  const paths = new Map(ticked.filter((t) => all.has(t)).map((t) => [t, all.get(t)]));
  const sectors = sectorsOf(places, new Map([...paths.keys()].map((t) => [t.id, t])));
  const passed = new Map(), unticked = new Map();                 // (of one not ticked it is found when it is first shown)
  if (place) for (const [t, path] of paths) { const kms = passing(path, place); if (kms.length) passed.set(t, kms); }
  function visiting(thing) {
    if (!unticked.has(thing)) unticked.set(thing, passing(all.get(thing), place));
    return unticked.get(thing);
  }
  // what the plots show: { ticked, passes (where each passes the place, a Map to distances; null: it is no place, or
  // none does), parts (the sectors there: { name, on: [{ thing, at (the place), from, to }] }, in km), starts(thing)
  // (the distances a thing is compared from, ticked or not) }
  const from = (passes, parts) => ({ ticked, passes, parts, starts(thing) {
    if (!passes) return [0];
    return passes.has(thing) || paths.has(thing) || !all.has(thing) ? passes.get(thing) || [] : visiting(thing);
  } });
  return { ticked, paths, sectors, from, shown: from(passed.size ? passed : null, []),
           others: !!place && [...paths.values()].some((path) => passing(path, reversed(place)).length) };
}
// what is compared: that, with { applied (the sectors that pick out parts of the routes, by number), dark (those whose
// parts are picked out: the one compared, or those applied), sector (the one whose attempts these are, if any) }.  What
// the plots show is the same object while it is the same, as they take long to draw
function comparedOf({ offSectors, applied: kinds, sector: wanted }, passing) {
  const { sectors, shown, from } = passing, passed = shown.passes || new Map(), on = sectors.get(wanted);
  const applied = new Map([...sectors].filter(([id, s]) => kinds.has(s.kind) && !offSectors.has(id)));
  const attempts = new Map(!on ? [] : [...passed].map(([t, kms]) => [t, kms.filter((km) => stretchAt(on, t, km))]).filter(([, kms]) => kms.length));
  const sector = attempts.size ? on : null, found = sector ? attempts : passed;
  const dark = sector ? [sector] : [...applied.values()];
  const parts = dark.map((s) => ({ name: s.name, on: [...found].flatMap(([thing, kms]) => kms.flatMap((at) => {
    const stretch = stretchAt(s, thing, at);
    return stretch ? [{ thing, at, from: stretch[0], to: stretch[1] }] : [];
  })) })).filter((s) => s.on.length);
  return { ...passing, applied, dark, sector, shown: parts.length ? from(found, parts) : shown };
}

// what a click on the map is, `onM` metres being on a road: the state's { place, sector }.  Where the routes are faint
// but on some climbs and segments, it is on one of those: the rest is as the bare map, no place.  With shift it is the
// climb or the segment there, the way it is ridden (again at the same place: the next one there)
function clickedOn({ paths, applied, dark, sector }, before, at, onM, shift) {
  const end = endNear(applied, paths, at, onM), reach = Math.max(passM, onM);
  const counts = (thing, km) => !dark.length || dark.some((s) => stretchAt(s, thing, km));
  const placeAt = (p) => placeNear(paths, p.lat, p.lon, reach, counts);
  const near = (end && placeAt(end)) || placeAt(at);              // (near where a sector starts or finishes: there exactly)
  const here = near && shift ? sectorsAt(applied, paths, near, end && end.sector) : [];
  if (!here.length) return { place: near, sector: null };
  const last = sector && metresApart(before, near) <= reach ? here.findIndex((h) => h.sector === sector) : -1;
  const { sector: next, pass } = here[(last + 1) % here.length];
  return { place: { lat: near.lat, lon: near.lon, east: pass.east, north: pass.north, before: pass.before, after: pass.after }, sector: next.id };
}

// the x there are, from the start or the place, of some lines
function fullOf(rows, starts, clockFor) {
  let low = 0, high = 0.1;
  for (const r of rows) for (const from of starts(r.thing)) {
    const clock = clockFor(r.thing), x0 = alongAt(clock, from);
    if (Number.isNaN(x0)) continue;
    low = Math.min(low, -x0);
    high = Math.max(high, alongAt(clock, (r.values.length - 1) * r.step) - x0);
  }
  return [low, high];
}
// the x in sight: the zoom, moved to be within what there is, or all there is (nothing of the zoom is there; or it is
// round a place, and there is none now)
function spanOf(zoom, full, placed) {
  if (!zoom || zoom[0] >= full[1] || zoom[1] <= full[0] || (!placed && zoom[0] < 0)) return full;
  const wide = Math.min(zoom[1] - zoom[0], full[1] - full[0]), from = Math.max(full[0], Math.min(zoom[0], full[1] - wide));
  return [from, from + wide];
}
// the ends of a view along one clock of a thing as they are along another, both from where it was at the distance
// `from`
function converted(ends, was, is, from) {
  if (was === is) return ends;
  const both = ends.map((x) => {
    const at = Math.max(alongAt(was, 0), Math.min(alongAt(was, Infinity), alongAt(was, from) + x));
    return alongAt(is, kmAt(was, at)) - alongAt(is, from);
  });
  return both.every(Number.isFinite) && both[1] > both[0] ? both : ends;
}
// where a sector starts and where it finishes along x, for each time it was ridden: [starts, finishes]
const endsOf = (part, clockFor) => ['from', 'to'].map((end) => part.on.map((o) => {
  const clock = clockFor(o.thing);
  return alongAt(clock, o[end]) - alongAt(clock, o.at);
}).filter((v) => !Number.isNaN(v)));

// a function that is not run again until it is called with something else: it gives what it gave the last time
function onChange(f) {
  let last = null, result;
  return (...args) => {
    if (!last || args.length !== last.length || args.some((a, i) => a !== last[i])) { last = args; result = f(...args); }
    return result;
  };
}
