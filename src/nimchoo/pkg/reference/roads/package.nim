## Roads: the names of the roads, from a map's vector tiles, to name what lies along them.
##
## The roads come from the vector tiles of OpenFreeMap (OpenStreetMap, in the OpenMapTiles schema; credited in NOTICE),
## at zoom 14 (a tile is about 2.4 km across at the equator, 2 km at Santiago): the source is one module (`source.nim`),
## and nothing else knows it, so that another source would be another file of the same shape.  A tile is fetched when a
## place in it needs its roads (`download/sources.mapTile`, not kept as it comes, found through the map's TileJSON, whose
## address of the tiles changes with each build of the map), and only its named roads of the kinds a bike rides (the
## roads, tracks and cycleways: not motorways, footways, cable cars or roads still being built) are kept, in a text file
## of our own in the cache (`data/roads/14/x/y.txt`, `tilefile.nim`), so that a database made again needs no network.
## The roads of a tile read are in the database (`road`, `road_tile`: the tables this package owns), and SpatiaLite
## answers what lies along a line and what crosses it (`roads.nim`).  A tile kept is never fetched again (roads seldom
## change; delete `data/roads` to fetch them afresh).

import ../../../core/manifest

const package* = Package(
  depends: @["atomic", "db", "download", "geo", "vectortile"],
  fragments: @[fragment("001-schema.sql")], # road_tile, road
)
