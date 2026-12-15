## Vector tiles made by hand for the tests of the reader (library/vectortile): a minimal protobuf writer, enough for
## the format's messages.

import nimchoo/pkg/library/bytes/leb128

type TileFeature* = object
  kind*: int ## 1 point, 2 line, 3 polygon
  tags*: seq[int] ## pairs of indexes into the layer's keys and values
  geometry*: seq[uint64] ## the commands and their zigzagged steps

func field(number, wire: int): string =
  result.putUleb uint64(number shl 3 or wire)

func bytesField*(number: int, body: string): string =
  ## A length-delimited field.
  result = field(number, 2)
  result.putUleb uint64(body.len)
  result.add body

func varintField*(number: int, v: uint64): string =
  result = field(number, 0)
  result.putUleb v

func packedField(number: int, values: seq[uint64]): string =
  var body = ""
  for v in values:
    body.putUleb v
  bytesField(number, body)

func command*(id, count: int): uint64 =
  uint64(id or count shl 3)

func steps*(points: openArray[(int, int)]): seq[uint64] =
  ## The zigzagged steps from one point to the next, from (0, 0).
  var x, y = 0
  for (px, py) in points:
    result.add zigzag(int64(px - x))
    result.add zigzag(int64(py - y))
    (x, y) = (px, py)

func line*(points: openArray[(int, int)]): seq[uint64] =
  ## The commands of a line through the points.
  let s = steps(points)
  @[command(1, 1)] & s[0 .. 1] & @[command(2, points.len - 1)] & s[2 .. ^1]

func ring*(points: openArray[(int, int)]): seq[uint64] =
  ## The commands of a polygon's ring through the points (closed by the format: the first is not given again).
  line(points) & @[command(7, 1)]

func textValue*(t: string): string =
  bytesField(1, t)

func layerBytes*(
    name: string,
    keys: seq[string],
    values: seq[string],
    features: seq[TileFeature],
    extent = 4096,
): string =
  ## A layer; `values` are the encoded Value messages (`textValue`).
  result = varintField(15, 2) & bytesField(1, name)
  for f in features:
    var tags: seq[uint64]
    for t in f.tags:
      tags.add uint64(t)
    result.add bytesField(
      2,
      varintField(1, 7) & packedField(2, tags) & varintField(3, uint64(f.kind)) &
        packedField(4, f.geometry),
    )
  for k in keys:
    result.add bytesField(3, k)
  for v in values:
    result.add bytesField(4, v)
  result.add varintField(5, uint64(extent))

func tileBytes*(layers: seq[string]): string =
  for l in layers:
    result.add bytesField(3, l)

func roadsTile*(): string =
  ## A tile like a map server's: a layer of buildings (not asked for), and one of named roads.
  tileBytes(
    @[
      layerBytes(
        "building",
        @["height"],
        @[varintField(4, 12)],
        @[
          TileFeature(
            kind: 3,
            tags: @[0, 0],
            geometry: line([(10, 10), (20, 10), (20, 20)]) & @[command(7, 1)],
          )
        ],
      ),
      layerBytes(
        "transportation_name",
        @["name", "class"],
        @[
          textValue("Avenida Holanda"),
          textValue("secondary"),
          textValue("Avenida Los Leones"),
        ],
        @[
          TileFeature(
            kind: 2,
            tags: @[0, 0, 1, 1],
            geometry: line([(0, 0), (4096, 0), (4200, 100)]),
          ),
          TileFeature(
            kind: 2, tags: @[0, 2, 1, 1], geometry: line([(100, -50), (100, 4100)])
          ),
        ],
      ),
    ]
  )
