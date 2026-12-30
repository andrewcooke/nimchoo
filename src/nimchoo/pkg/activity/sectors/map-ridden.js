// How the climbs, and the segments, are drawn on the map of the activities: a frame's drawing (see the map package,
// `map/frames.nim`), editable here in system/templates/ (delete it to have the system standard again).  The numbers are those of
// the routes (activities-map-routes.json).
//
// The parts of the rides on them, over the routes, which are faint meanwhile.  The page works them out (`ridden`), as they change
// with what is ticked in the lists and with what is compared.
(features, ctx) => {
  const { L, helpers: h } = ctx, s = ctx.style;
  const group = L.featureGroup();
  ctx.add(group, 21);
  const none = [];                                                // (a page that has no plots has no parts to give)
  let parts = none, picked = false;
  const opacity = () => (picked ? s.others_opacity : s.opacity);
  return {
    places: true,
    update: (on, ridden) => {
      const mine = ridden?.get(ctx.name) ?? none;
      if (mine === parts) return;                                 // (only the zoom has changed)
      parts = mine;
      group.clearLayers();
      for (const p of parts)
        group.addLayer(L.polyline(h.smoothPath(p, ctx.common.smooth_rounds), { color: s.color, weight: s.weight, opacity: opacity(), interactive: false }));
    },
    // (a ride picked out is over them)
    pick: (t) => { picked = !!t; group.setStyle({ opacity: opacity() }); if (!t) group.bringToFront(); },
    bounds: L.geoJSON({ type: 'FeatureCollection', features }).getBounds(), rank: 2,
    caption: features.length ? h.counted(features.length, ctx.name) : ''
  };
}
