## Roads: the names of the roads and cycle routes, from map tiles, to name what lies along them.
##
## The roads come from the vector tiles of OpenFreeMap (OpenStreetMap, in the OpenMapTiles schema; credited in NOTICE),
## at zoom 14 (a tile is about 2.4 km across at the equator, 2 km at Santiago): the source is one module (`source.nim`),
## and nothing else knows it, so that another source would be another file of the same shape.  A tile is fetched when a
## place in it needs its roads (`download/sources.mapTile`, not kept as it comes, found through the map's TileJSON,
## whose address of the tiles changes with each build of the map), and only its named roads of the kinds a bike rides
## (the roads, motorways included, tracks and cycleways: not footways, cable cars or roads still being built) are kept,
## in a text file of our own in the cache (`data/roads/14/x/y.txt`, `tilefile.nim`, which says what it kept: a file that
## kept otherwise is fetched again), so that a database made again needs no network.  The roads of a tile read are in
## the database (`road`, `road_tile`: the tables this package owns), and SpatiaLite answers what lies along a line and
## what meets it (`roads.nim`).  A tile kept is never fetched again (roads seldom change; delete `data/roads` to fetch
## them afresh).
##
## **Cycle routes** (Mapocho 42k, EuroVelo 3) are route relations of OpenStreetMap, whose ways often have no name of
## their own, and the map's tiles leave them out: they come from Waymarked Trails (`routesource.nim`, the one module
## that knows it), by its tiles of zoom 12 and the names of the routes in them, kept in the same form
## (`data/routes/12/x/y.txt`, the class being the route's network, `LOC` to `INT`) and read into `cycle_route` and
## `route_tile`.
##
## **Parks and reserves** come from the same map, from its tiles of zoom 10 (about 35 km across), so that one some way
## off is in the few tiles round a sector: their outlines, kept in the same form (`data/roads/10/x/y.txt`) and read into
## `park` and `park_tile`; `nearestPark` says which is near a point, to name what has no road ("near Monumento Natural
## Quebrada de La Plata").  Its policy allows
## only open-source, non-commercial use: a commercial use of the program would replace that module.

import ../../../core/manifest

const package* = Package(
  depends: @["atomic", "db", "download", "geo", "vectortile"],
  fragments: @[fragment("001-schema.sql")],
    # road_tile, road, route_tile, cycle_route, park_tile, park
)
