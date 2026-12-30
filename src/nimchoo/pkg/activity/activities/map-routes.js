// How the routes of activities are drawn on the map: a frame's drawing (see the map package, `map/frames.nim`), editable here in
// system/templates/ (delete it to have the system standard again).  The numbers and colours are in activities-map-routes.json.
//
// Each route is where it was ridden: those over the same road are one line, and the one picked out in the list is on top.  While
// climbs or segments are drawn (activities-map-ridden.js) they are faint, under the parts on those.
(features, ctx) => {
  const { L, helpers: h } = ctx, s = ctx.style;
  const rounds = ctx.common.smooth_rounds;
  const routes = features.filter((f) => (f.properties || {}).kind === 'route');
  routes.forEach((f) => {
    const g = f.geometry;
    if (g.type === 'LineString') g.coordinates = h.smoothPath(g.coordinates, rounds);
    else if (g.type === 'MultiLineString') g.coordinates = g.coordinates.map((part) => h.smoothPath(part, rounds));
  });
  const layer = L.geoJSON({ type: 'FeatureCollection', features: routes }, {
    style: { color: s.color, weight: s.weight, opacity: s.opacity },
    onEachFeature: (f, l) => {
      const p = f.properties || {};
      l.bindTooltip(h.text(p.name || (p.start || '').slice(0, 10)), { sticky: true });
      h.popup(l, (p.name ? '<b>' + h.text(p.name) + '</b><br>' : '') + h.text(p.start || '') + '<br>' + h.text(p.sport || '') + ' ' +
                  (p.distance_m ? (p.distance_m / 1000).toFixed(1) + 'km' : ''));
    }
  });
  ctx.add(layer, 20);
  const n = routes.length;
  // all in the one colour, or fainter; the one picked out on top, in its colour in the list, and the others faded
  let faint = false, picked = null;
  const draw = () => layer.eachLayer((l) => {
    const me = picked && l.feature.properties.id === picked.id;
    l.setStyle({ color: me ? picked.colour || s.color : faint ? s.faint : s.color, weight: me ? s.picked_weight : s.weight,
                 opacity: !picked || me ? s.opacity : s.others_opacity });
  });
  const pick = (t) => {
    picked = t;
    draw();
    layer.eachLayer((l) => { if (!t || l.feature.properties.id === t.id) l.bringToFront(); });
  };
  const update = (on, ridden) => { if (faint !== !!ridden) { faint = !!ridden; draw(); } };
  return {
    pick, update,
    bounds: layer.getBounds(), rank: 1,
    caption: n ? h.counted(n, 'routes') : ''
  };
}
