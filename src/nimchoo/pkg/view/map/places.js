// where the things of the map are along their paths, and where they pass a place (view/map/lines.nim, `corners`).  A
// path is the corners of a thing's route in time order, each with its distance in km: { km, lat, lon }, NaN where it
// breaks
const metresADegree = 111195;                                   // (of latitude, and of longitude at the equator)
const passM = 50;                                               // a thing passes a place if it comes this near, in metres
const legsKm = 0.5, legsM = 15;                                 // two passes within so much of the path, but so far apart, are legs of a hairpin
const roundKm = 0.2;                                            // which way a pass goes is told from where it is this far before and after

// the paths in a file of them: a row a thing, its number and then distance, latitude, longitude, again and again
function pathsOf(csv, byId) {
  const paths = new Map();
  for (const row of csv.trimEnd().split('\n')) {
    const cells = row.split(','), thing = byId.get(Number(cells[0])), n = (cells.length - 1) / 3;
    if (!thing) continue;
    const part = (k) => Float64Array.from({ length: n }, (_, i) => (cells[1 + 3 * i + k] === '' ? NaN : Number(cells[1 + 3 * i + k])));
    paths.set(thing, { km: part(0), lat: part(1), lon: part(2) });
  }
  return paths;
}

// where a path is at a distance: { lat, lon }, or null before it starts, after it ends and in a break
function pointAt(p, km) {
  let a = 0, b = p.km.length - 1;
  while (b >= 0 && Number.isNaN(p.km[b])) b--;
  if (b < 0 || !(km >= p.km[0] && km <= p.km[b])) return null;
  while (b - a > 1) {                                           // (a break is taken for the corner before it)
    const m = (a + b) >> 1;
    let k = m;
    while (k > a && Number.isNaN(p.km[k])) k--;
    if (p.km[k] < km) a = m; else b = k;
  }
  if (Number.isNaN(p.km[a])) return p.km[b] === km ? { lat: p.lat[b], lon: p.lon[b] } : null;
  if (Number.isNaN(p.km[b])) return p.km[a] === km ? { lat: p.lat[a], lon: p.lon[a] } : null;
  const f = p.km[b] > p.km[a] ? (km - p.km[a]) / (p.km[b] - p.km[a]) : 0;
  return { lat: p.lat[a] + f * (p.lat[b] - p.lat[a]), lon: p.lon[a] + f * (p.lon[b] - p.lon[a]) };
}

// the times a path comes within `reachM` metres of a place: the nearest point of each, { km, lat, lon, off (metres),
// east, north (the direction it goes there, of length 1; 0, 0 if it goes nowhere), before, after (where it is `roundKm`
// before and after, or as far as it goes) }.  Going out of reach for less than 100m of the path is not another time;
// and of the legs of a hairpin (not of a ride there and back, which are one road) only the nearest passes the place
function passesOf(p, lat, lon, reachM) {
  const kx = metresADegree * Math.cos(lat * Math.PI / 180), ky = metresADegree;
  const found = [];
  let best = null, last = -Infinity;
  const end = () => {
    const other = found[found.length - 1];
    const legs = best && other && best.km - other.km < legsKm && Math.hypot((best.lon - other.lon) * kx, (best.lat - other.lat) * ky) > legsM;
    if (legs && best.off < other.off) found.pop();
    if (best && !(legs && best.off >= other.off)) found.push(best);
    best = null;
  };
  for (let i = 0; i + 1 < p.km.length; i++) {
    const ax = (p.lon[i] - lon) * kx, ay = (p.lat[i] - lat) * ky, bx = (p.lon[i + 1] - lon) * kx, by = (p.lat[i + 1] - lat) * ky;
    if (Number.isNaN(ax) || Number.isNaN(bx)) continue;
    if (Math.min(ax, bx) > reachM || Math.max(ax, bx) < -reachM || Math.min(ay, by) > reachM || Math.max(ay, by) < -reachM) continue;
    const dx = bx - ax, dy = by - ay, long = dx * dx + dy * dy;
    const f = long > 0 ? Math.max(0, Math.min(1, -(ax * dx + ay * dy) / long)) : 0;
    const off = Math.hypot(ax + f * dx, ay + f * dy);
    if (off > reachM) continue;
    const km = p.km[i] + f * (p.km[i + 1] - p.km[i]);
    if (km - last > 0.1) end();
    last = km;
    if (!best || off < best.off) best = { km, off, lat: p.lat[i] + f * (p.lat[i + 1] - p.lat[i]), lon: p.lon[i] + f * (p.lon[i + 1] - p.lon[i]) };
  }
  end();
  for (const q of found) {
    const a = pointAt(p, q.km - 0.02) || q, b = pointAt(p, q.km + 0.02) || q;
    const x = (b.lon - a.lon) * kx, y = (b.lat - a.lat) * ky, d = Math.hypot(x, y);
    q.east = d > 0 ? x / d : 0;
    q.north = d > 0 ? y / d : 0;
    const reached = (step) => { for (let n = 20; n > 0; n--) { const at = pointAt(p, q.km + step * n / 20); if (at) return at; } return q; };
    q.before = reached(-roundKm);
    q.after = reached(roundKm);
  }
  return found;
}

// whether two passes of a place go the same way: they come from places nearer each other than each is to where the
// other goes, by far (as two straight roads within 60 degrees do; a road that crosses goes neither way).  Not by their
// direction at the place: at the tip of a hairpin those going up and those going down have the same
function sameWay(a, b) {
  const kx = metresADegree * Math.cos(a.before.lat * Math.PI / 180), ky = metresADegree;
  const far = (p, q) => Math.hypot((p.lon - q.lon) * kx, (p.lat - q.lat) * ky);
  return far(a.before, b.before) + far(a.after, b.after) < 0.577 * (far(a.before, b.after) + far(a.after, b.before));
}
const reversed = (p) => ({ ...p, east: -p.east, north: -p.north, before: p.after, after: p.before });

// the place on a path nearest to where the map was clicked (within `reachM`), of the parts of the paths that count
// (`counts`, of a thing and a distance), and the direction most go there (the first's, if as many go another): { lat,
// lon, east, north, before, after }, or null
function placeNear(paths, lat, lon, reachM, counts) {
  const nearest = (at, m) => [...paths].flatMap(([thing, p]) => passesOf(p, at.lat, at.lon, m).map((q) => ({ ...q, thing })));
  const near = nearest({ lat, lon }, reachM).filter((q) => counts(q.thing, q.km)).reduce((a, b) => (a && a.off <= b.off ? a : b), null);
  if (!near) return null;
  const all = nearest(near, passM);
  const ways = [];                                              // the passes, those that go the same way together
  for (const q of all) {
    const way = ways.find((w) => sameWay(w[0], q));
    if (way) way.push(q); else ways.push([q]);
  }
  const [most] = ways.reduce((a, b) => (b.length > a.length ? b : a), []);
  return most ? { lat: near.lat, lon: near.lon, east: most.east, north: most.north, before: most.before, after: most.after } : null;
}

// the distances at which a path passes a place in its direction
const passing = (p, place) => passesOf(p, place.lat, place.lon, passM).filter((q) => sameWay(q, place)).map((q) => q.km);

// the places selected (climbs, segments) that things were on, in their order, by number: { id, kind ("climbs"), name,
// label (its name, and all that is said of it), gates (its start and its finish, each two points [lat, lon]), of (a Map
// from things to the stretches of each, [from, to] in km) }, from what the program says of them
function sectorsOf(places, byId) {
  const sectors = new Map();
  for (const { id, kind, name, gates, on } of places) {
    const of = new Map();
    for (const [thing, from, to] of on) {
      const t = byId.get(thing);
      if (t) of.set(t, (of.get(t) || []).concat([[from, to]]));
    }
    if (of.size) sectors.set(id, { id, kind, name, of, label: name + ' (ridden by ' + of.size + ' of them)',
                                   gates: gates.map((g) => g.map(([lon, lat]) => [lat, lon])) });
  }
  return sectors;
}
// the stretch of a thing on a sector that a distance is in (a little outside too, as a gate is crossed beside its
// middle)
const stretchAt = (sector, thing, km) => (sector.of.get(thing) || []).find(([from, to]) => km > from - 0.03 && km < to + 0.03);

// the sectors at a place, each with a pass of it that is on the sector (so, the way it is ridden): `first`, if it is
// there, then those that the most things were on
function sectorsAt(sectors, paths, place, first) {
  const all = [...paths].flatMap(([thing, p]) => passesOf(p, place.lat, place.lon, passM).map((pass) => ({ thing, pass })));
  return [...sectors.values()].flatMap((sector) => {
    const on = all.find((q) => stretchAt(sector, q.thing, q.pass.km));
    return on ? [{ sector, pass: on.pass }] : [];
  }).sort((a, b) => (b.sector === first) - (a.sector === first) || b.sector.of.size - a.sector.of.size);
}
const metresApart = (a, b) => Math.hypot((a.lat - b.lat) * metresADegree, (a.lon - b.lon) * metresADegree * Math.cos(a.lat * Math.PI / 180));
// the start or the finish of a sector nearest to where the map was clicked, within `reachM`: { sector, lat, lon }, or
// null; of those as near, that of the sector most things were on
function endNear(sectors, paths, at, reachM) {
  let best = null, off = reachM;
  const byMost = [...sectors.values()].sort((a, b) => b.of.size - a.of.size);
  for (const sector of byMost) for (const [thing, stretches] of sector.of) for (const km of stretches.flat()) {
    const p = paths.has(thing) && pointAt(paths.get(thing), km);
    if (p && metresApart(p, at) < off) { best = { sector, ...p }; off = metresApart(p, at); }
  }
  return best;
}
// how much each corner of a path matters: how far, in metres, the line would be from it without it, and without all
// that matter less (Infinity for the ends of a piece, NaN at a break); worked out once
const weights = new WeakMap();
function weightsOf(p) {
  if (weights.has(p)) return weights.get(p);
  const n = p.km.length, all = new Float64Array(n).fill(NaN);
  for (let from = 0, to = 0; from < n; from = to + 1) {
    for (to = from; to < n && !Number.isNaN(p.km[to]);) to++;
    if (to === from) continue;
    const kx = metresADegree * Math.cos(p.lat[from] * Math.PI / 180), ky = metresADegree;
    all[from] = all[to - 1] = Infinity;
    const between = [[from, to - 1, Infinity]];                 // (two corners, and the most that one between them may matter)
    while (between.length) {
      const [a, b, most] = between.pop();
      if (b - a < 2) continue;
      const dx = (p.lon[b] - p.lon[a]) * kx, dy = (p.lat[b] - p.lat[a]) * ky, long = dx * dx + dy * dy;
      let k = a + 1, far = -1;
      for (let i = a + 1; i < b; i++) {
        const x = (p.lon[i] - p.lon[a]) * kx, y = (p.lat[i] - p.lat[a]) * ky, f = long > 0 ? Math.max(0, Math.min(1, (x * dx + y * dy) / long)) : 0;
        const ex = x - f * dx, ey = y - f * dy, off = ex * ex + ey * ey;
        if (off > far) { far = off; k = i; }
      }
      all[k] = Math.min(most, Math.sqrt(far));
      between.push([a, k, all[k]], [k, b, all[k]]);
    }
  }
  weights.set(p, all);
  return all;
}
// a path from a distance to another (all of it, if not given), in as many pieces as its breaks leave: { points (of each
// its latitude, its longitude and how much it matters), south, west, north, east }
function piecesOf(p, from = -Infinity, to = Infinity) {
  const weight = weightsOf(p), pieces = [[]], end = (q) => { if (q) pieces[pieces.length - 1].push([q.lat, q.lon, Infinity]); };
  end(pointAt(p, from));
  let inside = false;                                           // (whether the corner before was past `from`)
  for (let i = 0; i < p.km.length && !(p.km[i] >= to); i++) {
    if (Number.isNaN(p.km[i])) { if (inside) pieces.push([]); } else if (p.km[i] > from) { inside = true; pieces[pieces.length - 1].push([p.lat[i], p.lon[i], weight[i]]); }
  }
  end(pointAt(p, to));
  return pieces.filter((points) => points.length > 1).map((points) => {
    let south = Infinity, west = Infinity, north = -Infinity, east = -Infinity;
    for (const [lat, lon] of points) { south = Math.min(south, lat); north = Math.max(north, lat); west = Math.min(west, lon); east = Math.max(east, lon); }
    return { points, south, west, north, east };
  });
}
// what is seen of some pieces where only `box` ({ south, west, north, east }) is in sight, and what is off by less than
// `metres` is not: lines of points [lat, lon]
function seenOf(pieces, metres, box) {
  const lines = [];
  for (const piece of pieces) {
    if (piece.south > box.north || piece.north < box.south || piece.west > box.east || piece.east < box.west) continue;
    let line = null, last = null;
    for (const q of piece.points) {
      if (q[2] < metres) continue;
      const out = !last || Math.min(last[0], q[0]) > box.north || Math.max(last[0], q[0]) < box.south || Math.min(last[1], q[1]) > box.east || Math.max(last[1], q[1]) < box.west;
      if (out) line = null; else if (line) line.push([q[0], q[1]]); else lines.push(line = [[last[0], last[1]], [q[0], q[1]]]);
      last = q;
    }
  }
  return lines;
}
// whether any of some pieces goes through a box (exactly: the straight line between two corners may be long)
function isIn(pieces, box) {
  const sides = [[box.south, box.north], [box.west, box.east]];
  function crosses(p, q) {
    let from = 0, to = 1;                                       // (the part of the line that is between the sides)
    for (const [k, [low, high]] of sides.entries()) {
      const by = q[k] - p[k];
      if (by === 0) { if (p[k] < low || p[k] > high) return false; continue; }
      const [a, b] = [(low - p[k]) / by, (high - p[k]) / by];
      from = Math.max(from, Math.min(a, b));
      to = Math.min(to, Math.max(a, b));
    }
    return from <= to;
  }
  return pieces.some((piece) => !(piece.south > box.north || piece.north < box.south || piece.west > box.east || piece.east < box.west)
    && piece.points.some((q, i) => i > 0 && crosses(piece.points[i - 1], q)));
}
// the parts of the paths that are on any of the sectors, those that overlap as one (`piecesOf`)
function partsOn(paths, sectors) {
  return [...paths].flatMap(([thing, path]) => {
    const joined = [];
    for (const [from, to] of sectors.flatMap((s) => s.of.get(thing) || []).sort((a, b) => a[0] - b[0])) {
      const last = joined[joined.length - 1];
      if (last && from <= last[1]) last[1] = Math.max(last[1], to); else joined.push([from, to]);
    }
    return joined.flatMap(([from, to]) => piecesOf(path, from, to));
  });
}
