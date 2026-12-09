// How the gates of the segments are drawn on the map: a frame's drawing (see the map package, `map/frames.nim`), editable here in
// system/templates/ (delete it to have the system standard again).  The numbers and colours are in activities-map-gates.json.
//
// Short lines across the road, in the colour of the end they belong to: for looking at how a climb is matched (a ride shows where
// it crosses a gate; a switchback can make it cross twice).
(features, ctx) => {
  const { L, helpers: h } = ctx, s = ctx.style;
  const gates = features.filter((f) => (f.properties || {}).kind === 'gate');
  const layer = L.geoJSON({ type: 'FeatureCollection', features: gates }, {
    style: (f) => ({ color: f.properties.end === 'start' ? s.start : s.finish, weight: s.weight, opacity: s.opacity }),
    onEachFeature: (f, l) => l.bindPopup(h.text(f.properties.name || '') + ' (' + h.text(f.properties.segment || '') + ')<br>' +
                                         f.properties.end + ' gate'),
  });
  ctx.add(layer, 40);
  // (two gates a segment; the count of each kind, in the order they come)
  const kinds = new Map();
  for (const g of gates) if (g.properties.end === 'start') {
    const p = g.properties, k = kinds.get(p.segments) || { n: 0, one: p.segment };
    k.n += 1; kinds.set(p.segments, k);
  }
  const counts = [...kinds].map(([many, k]) => k.n + ' ' + h.text(k.n === 1 ? k.one : many)).join(', ');
  return { bounds: layer.getBounds(), rank: 2, caption: counts ? counts + ' with their gates (green: start, red: finish)' : '' };
}
