## Reading the vector tiles map servers give: the layers asked for, and where their points are.
##
## The format is the Mapbox Vector Tile format, version 2 (protobuf): a tile's layers, their features' values and lines;
## and where a point of a tile is on the earth (Web Mercator).
##
## Only what the program asks of a tile is kept (the layers named); a tile from outside is not trusted, so every length
## and count is checked against the bytes, and a tile that cannot be read is a `VectorTileError`, never a Defect (it is
## fuzzed).

import ../../../core/manifest

const package* = Package(depends: @["bytes"], fragments: @[])
