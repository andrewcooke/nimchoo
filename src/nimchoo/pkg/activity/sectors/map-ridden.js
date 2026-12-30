// The climbs, and the segments, on the map of the activities: a frame's drawing (see the map package, `map/frames.nim`), editable
// here in system/templates/ (delete it to have the system standard again).
//
// The page draws them (`places`): the parts of the rides on them, with their gates, over the routes, which are faint meanwhile, as
// which of them it draws changes with the lists, with what is compared and with the mouse.
(features, ctx) => ({
  places: true,
  bounds: ctx.L.geoJSON({ type: 'FeatureCollection', features }).getBounds(), rank: 2,
  caption: features.length ? ctx.helpers.counted(features.length, ctx.name) : ''
})
