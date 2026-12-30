// How the gates of the sectors are drawn on the map: a frame's drawing (see the map package, `map/frames.nim`), editable here in
// system/templates/ (delete it to have the system standard again).  The numbers and colours are in activities-map-gates.json.
//
// Short lines across the road, in the colour of the end they belong to: for looking at how a climb is matched (a ride shows where
// it crosses a gate; a switchback can make it cross twice).
(features, ctx) => {
  const { L, helpers: h } = ctx, s = ctx.style;
  const gates = features.filter((f) => (f.properties || {}).kind === 'gate');
  const layer = L.geoJSON({ type: 'FeatureCollection', features: gates }, {
    style: (f) => ({ color: f.properties.end === 'start' ? s.start : s.finish, weight: s.weight, opacity: s.opacity }),
    onEachFeature: (f, l) => h.popup(l, h.text(f.properties.name || '') + ' (' + h.text(f.properties.sector || '') + ')<br>' +
                                         f.properties.end + ' gate'),
  });
  ctx.add(layer, 40);
  // (the gates of what is on the map: `on` is whether a climb or a segment is)
  const lines = layer.getLayers();
  const update = (on) => {
    for (const l of lines) if (on(l.feature.properties.id)) layer.addLayer(l); else layer.removeLayer(l);
  };
  return { bounds: layer.getBounds(), rank: 2, update, caption: gates.length ? 'gates' : '' };
}
