  // where the things of the map are along their paths, and where they pass a place (view/map/lines.nim, `corners`).  A path is
  // the corners of a thing's route in time order, each with its distance in km: { km, lat, lon }, NaN where it breaks
  const metresADegree = 111195;                                   // (of latitude, and of longitude at the equator)
  const passM = 50;                                               // a thing passes a place if it comes this near, in metres
  const sameWay = 0.5;                                            // headings go the same way within 60 degrees (its cosine)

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
      if (p.km[k] <= km) a = m; else b = k;
    }
    if (Number.isNaN(p.km[a])) return p.km[b] === km ? { lat: p.lat[b], lon: p.lon[b] } : null;
    if (Number.isNaN(p.km[b])) return p.km[a] === km ? { lat: p.lat[a], lon: p.lon[a] } : null;
    const f = p.km[b] > p.km[a] ? (km - p.km[a]) / (p.km[b] - p.km[a]) : 0;
    return { lat: p.lat[a] + f * (p.lat[b] - p.lat[a]), lon: p.lon[a] + f * (p.lon[b] - p.lon[a]) };
  }

  // the times a path comes within `reachM` metres of a place: the nearest point of each, { km, lat, lon, off (metres), east,
  // north (the direction it goes there, of length 1; 0, 0 if it goes nowhere) }.  Going out of reach for less than 100m of the
  // path is not another time
  function passesOf(p, lat, lon, reachM) {
    const kx = metresADegree * Math.cos(lat * Math.PI / 180), ky = metresADegree;
    const found = [];
    let best = null, last = -Infinity;
    const end = () => { if (best) found.push(best); best = null; };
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
    }
    return found;
  }

  const along = (a, b) => a.east * b.east + a.north * b.north;    // the cosine of the angle between two directions

  // the place on a path nearest to where the map was clicked (within `reachM`), and the direction most go there (the first's, if
  // as many go another): { lat, lon, east, north }, or null
  function placeNear(paths, lat, lon, reachM) {
    const nearest = (at, m) => paths.flatMap((p) => passesOf(p, at.lat, at.lon, m));
    const near = nearest({ lat, lon }, reachM).reduce((a, b) => (a && a.off <= b.off ? a : b), null);
    if (!near) return null;
    const all = nearest(near, passM);
    let most = null, votes = 0;
    for (const q of all) {
      const n = all.filter((o) => along(o, q) > sameWay).length;
      if (n > votes) { most = q; votes = n; }
    }
    return most ? { lat: near.lat, lon: near.lon, east: most.east, north: most.north } : null;
  }

  // the distances at which a path passes a place in its direction
  const passing = (p, place) => passesOf(p, place.lat, place.lon, passM).filter((q) => along(q, place) > sameWay).map((q) => q.km);
