// How sectors (the climbs, the segments) are drawn on the map: a frame's drawing (see the map package, `map/frames.nim`),
// editable here in system/templates/ (delete it to have the system standard again).  The numbers and colours are each kind's
// (activities-map-climbs.json, activities-map-segments.json); a feature has an id, a name, its length_m and the facts its popup
// shows under the name.
//
// Transparent bands beside the road, marking sections of it, under the routes.  A band is a fixed width on the ground and a
// fixed distance from the routes, in metres, so it is a band beside the road when zoomed in and all but
// disappears when zoomed out (its width in pixels is worked out again when the zoom changes).  Sectors on the same stretch of
// road go in different lanes so that they do not overlap: a sector takes the lowest lane that no sector on the same road (a
// longer one, placed first) has, and sectors that share no road share a lane.
(features, ctx) => {
  const { L, map, helpers: h } = ctx, s = ctx.style;
  const sameRoadM = 15;           // two sectors are on the same road if their points are this close
  const sameRoadLengthM = 60;     // ... along at least this length (so roads that merely cross are not the same road)
  const reach = 5;                // a band is worked out from the road at so many points in its distance from it
  const cleanM = 1;               // how far the points kept of it may stray from the curve (the rest are dropped)
  const pickedPx = 5;             // the one picked out in the list is at least this wide, in pixels, however far out

  // how far from the road (in metres, negative: to the right of the direction of travel) the middle of a lane is.  The lanes
  // alternate sides of the road: 0 to the right, 1 to the left, 2 further right, 3 further left ...
  const offsetM = (lane) =>
    (lane % 2 === 0 ? -1 : 1) * (s.gap_m + s.width_m / 2 + s.lane_m * Math.floor(lane / 2));

  // the points of a path every `stepM` metres along it, in metres from `origin` ([lon, lat]), with a grid to find the ones near
  // a point
  function roadOf(coordinates, origin, stepM) {
    const kx = h.metresPerDegree * Math.cos(origin[1] * Math.PI / 180), ky = h.metresPerDegree;
    const xy = coordinates.map((p) => [(p[0] - origin[0]) * kx, (p[1] - origin[1]) * ky]);
    const points = [xy[0]];
    let carried = 0;                                              // the distance along the path since the last point
    for (let i = 1; i < xy.length; i++) {
      const dx = xy[i][0] - xy[i - 1][0], dy = xy[i][1] - xy[i - 1][1], d = Math.hypot(dx, dy);
      let at = stepM - carried;
      for (; at <= d; at += stepM) points.push([xy[i - 1][0] + dx * at / d, xy[i - 1][1] + dy * at / d]);
      carried = d - (at - stepM);
    }
    const cells = new Map();
    const cellOf = (x, y) => Math.floor(x / sameRoadM) + ',' + Math.floor(y / sameRoadM);
    points.forEach((p) => { const k = cellOf(p[0], p[1]); if (!cells.has(k)) cells.set(k, []); cells.get(k).push(p); });
    const near = (p) => {
      const cx = Math.floor(p[0] / sameRoadM), cy = Math.floor(p[1] / sameRoadM);
      for (let dx = -1; dx <= 1; dx++) for (let dy = -1; dy <= 1; dy++)
        for (const q of cells.get((cx + dx) + ',' + (cy + dy)) || []) if (Math.hypot(p[0] - q[0], p[1] - q[1]) <= sameRoadM) return true;
      return false;
    };
    const xs = points.map((p) => p[0]), ys = points.map((p) => p[1]);
    const box = [Math.min(...xs) - sameRoadM, Math.min(...ys) - sameRoadM, Math.max(...xs) + sameRoadM, Math.max(...ys) + sameRoadM];
    return { points, near, box };
  }

  // the lane (0, 1, 2 ...) of each sector, by its id: one that no other on the same road has, of those that another frame has drawn
  // too (`shared`: the climbs and the segments)
  function lanesOf(sectors) {
    const sorted = sectors.slice().sort((a, b) => b.properties.length_m - a.properties.length_m || a.properties.id - b.properties.id);
    if (sorted.length === 0) return new Map();
    const all = ctx.shared.lanes ??= { origin: sorted[0].geometry.coordinates[0], taken: [] };
    const boxesMeet = (a, b) => a[0] <= b[2] && b[0] <= a[2] && a[1] <= b[3] && b[1] <= a[3];
    const shares = (a, b) => {                                    // whether a runs along b for long enough
      let along = 0;
      for (const p of a.points) if (b.near(p) && (along += sameRoadM) >= sameRoadLengthM) return true;
      return false;
    };
    const lanes = new Map();
    for (const f of sorted) {
      const road = roadOf(f.geometry.coordinates, all.origin, sameRoadM);
      const taken = new Set(all.taken.filter((o) => boxesMeet(road.box, o.road.box) && (shares(road, o.road) || shares(o.road, road))).map((o) => o.lane));
      let lane = 0;
      while (taken.has(lane)) lane++;
      lanes.set(f.properties.id, lane);
      all.taken.push({ road, lane });
    }
    return lanes;
  }

  // a smooth curve beside a road, `off` metres from it: the road is evened out over about half that length, and what would be
  // nearer to it than that (on the inside of a tight turn, where there is no such curve but a loop) is left out
  function beside(road, off) {
    const [lon0, lat0] = road[0], ky = h.metresPerDegree, kx = ky * Math.cos(lat0 * Math.PI / 180);
    const p = h.densifyPath(road, Math.abs(off) / reach).map((q) => [(q[0] - lon0) * kx, (q[1] - lat0) * ky]), n = p.length;
    const weights = Array.from({ length: reach + 1 }, (_, j) => Math.exp(-0.5 * (j / (reach / 2)) ** 2));
    const even = p.map((_, i) => {
      const w = Math.min(reach, i, n - 1 - i);                    // (less near the ends, which stay where they are)
      let x = 0, y = 0, all = 0;
      for (let j = -w; j <= w; j++) { const k = weights[Math.abs(j)]; x += k * p[i + j][0]; y += k * p[i + j][1]; all += k; }
      return [x / all, y / all];
    });
    const line = [], nearest = (off * 0.95) ** 2;
    for (let i = 0; i < n; i++) {
      const a = even[Math.max(0, i - 1)], b = even[Math.min(n - 1, i + 1)], d = Math.hypot(b[0] - a[0], b[1] - a[1]);
      if (d === 0) continue;
      const x = even[i][0] - off * (b[1] - a[1]) / d, y = even[i][1] + off * (b[0] - a[0]) / d;
      let clear = true;
      for (let j = Math.max(0, i - 6 * reach); clear && j <= Math.min(n - 1, i + 6 * reach); j++)
        clear = (even[j][0] - x) ** 2 + (even[j][1] - y) ** 2 > nearest;
      if (clear) line.push([x / kx + lon0, y / ky + lat0]);
    }
    return h.simplifyPath(h.smoothPath(line, ctx.common.smooth_rounds), cleanM);
  }

  const lanes = lanesOf(features);
  const placed = [];
  const layer = L.geoJSON({ type: 'FeatureCollection', features }, {
    style: { color: s.color, weight: 1, opacity: s.opacity },
    onEachFeature: (f, l) => {
      const p = f.properties || {};
      l.bindTooltip(h.text(p.name || ''), { sticky: true });
      h.popup(l, '<b>' + h.text(p.name || '') + '</b><br>' + h.text(p.facts || ''));
      h.placed(l, p.id);
      placed.push([f, f.geometry.coordinates, l]);
    }
  });
  ctx.add(layer, 10);
  // each in its lane, and as wide in pixels as its width in metres whenever the zoom changes
  placed.forEach(([f, original, l]) => {
    const off = offsetM(lanes.get(f.properties.id));
    const drawn = beside(original, off);
    l.setLatLngs(L.GeoJSON.coordsToLatLngs(drawn, 0));
  });
  // those that are ticked (`on`), the one the mouse is on in the list in its colour and the others faded
  let on = () => true, at = null;
  const update = (ticked = on) => {
    on = ticked;
    const weight = s.width_m / h.metresPerPixel(map.getZoom(), map.getCenter().lat);
    for (const [f, , l] of placed) {
      const id = String(f.properties.id), me = id === at;
      if (on(id) !== layer.hasLayer(l)) { if (on(id)) layer.addLayer(l); else layer.removeLayer(l); }
      l.setStyle({ weight: me ? Math.max(weight, pickedPx) : weight, color: me ? s.cursor : s.color, opacity: me ? 1 : at === null ? s.opacity : s.others_opacity });
    }
  };
  // (the one picked out is over the routes while it is)
  const point = (id) => {
    at = id;
    update();
    for (const [f, , l] of placed) if (layer.hasLayer(l)) { if (String(f.properties.id) === at) l.bringToFront(); else l.bringToBack(); }
  };
  const caption = features.length ? h.counted(features.length, ctx.name) : '';
  return { bounds: layer.getBounds(), rank: 2, update, point, caption };
}
