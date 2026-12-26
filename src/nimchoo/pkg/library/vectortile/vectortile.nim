## A vector tile read from its bytes (`readTile`), and the place on the earth of a point in a tile (`lonLat`, `tileOf`).
##
## The format is protobuf: a tile is layers; a layer has a name, an extent (the units across the tile), the keys and
## values its features share, and the features; a feature has a kind of geometry, its values (pairs of indexes into the
## layer's keys and values) and its geometry, a list of commands (move to, line to, close) whose points are given as
## zigzagged steps from the one before, in the units of the extent, y down.  A point may lie outside the tile (the
## buffer round it).  Pure.

import std/[math, options, sequtils]
import ../../../core/errors
import ../bytes/leb128

{.push raises: [].}

type
  ValueKind* = enum
    vkText
    vkNumber
    vkWhole
    vkTruth

  Value* = object ## a feature's value: the format's seven kinds as four
    case kind*: ValueKind
    of vkText:
      text*: string
    of vkNumber:
      number*: float
    of vkWhole:
      whole*: int64
    of vkTruth:
      truth*: bool

  GeomKind* = enum
    gkUnknown
    gkPoint
    gkLine
    gkPolygon

  TilePoint* = tuple[x, y: int32]
    ## in the units of the layer's extent, from the tile's top left corner, y down

  Feature* = object
    kind*: GeomKind
    values*: seq[tuple[key: string, value: Value]]
    parts*: seq[seq[TilePoint]]
      ## the points (each its own part), the lines, or the rings (a polygon's, closed: the last point is the first)

  Layer* = object
    name*: string
    extent*: int ## the units across the tile
    features*: seq[Feature]

const
  defaultExtent = 4096
  maxExtent = 1 shl 24

type
  Wire = enum
    wVarint = 0
    wFixed64 = 1
    wBytes = 2
    wFixed32 = 5

  Field = object
    number: uint64
    case wire: Wire
    of wVarint, wFixed64, wFixed32:
      value: uint64
    of wBytes:
      first, past: int ## the bytes, as positions in the message

proc varint(s: string, pos: var int, past: int): uint64 {.raises: [VectorTileError].} =
  if pos >= past:
    raiseVectorTile("the tile ends inside a number")
  let v = getUleb(s, pos)
  if v.isNone or pos > past:
    raiseVectorTile("a number that cannot be read")
  v.get

proc fixed(
    s: string, pos: var int, past, size: int
): uint64 {.raises: [VectorTileError].} =
  if past - pos < size:
    raiseVectorTile("the tile ends inside a number")
  for i in countdown(size - 1, 0):
    result = (result shl 8) or uint64(ord(s[pos + i]))
  pos += size

proc nextField(
    s: string, pos: var int, past: int
): Field {.raises: [VectorTileError].} =
  ## The field at `pos`, which is moved past it.
  let key = varint(s, pos, past)
  let number = key shr 3
  case key and 7
  of 0:
    Field(number: number, wire: wVarint, value: varint(s, pos, past))
  of 1:
    Field(number: number, wire: wFixed64, value: fixed(s, pos, past, 8))
  of 5:
    Field(number: number, wire: wFixed32, value: fixed(s, pos, past, 4))
  of 2:
    let size = varint(s, pos, past)
    if size > uint64(past - pos):
      raiseVectorTile("a field is longer than what is left of the tile")
    let first = pos
    pos += int(size)
    Field(number: number, wire: wBytes, first: first, past: pos)
  else:
    raiseVectorTile("a field of a kind the format does not have")

proc numeric(f: Field): uint64 {.raises: [VectorTileError].} =
  ## The number a field holds (a varint, or a fixed one).
  case f.wire
  of wVarint, wFixed64, wFixed32:
    f.value
  of wBytes:
    raiseVectorTile("a number that is not a number")

proc packed(s: string, f: Field): seq[uint64] {.raises: [VectorTileError].} =
  ## The numbers of a packed field.
  if f.wire != wBytes:
    raiseVectorTile("a list that is not packed")
  var pos = f.first
  while pos < f.past:
    result.add varint(s, pos, f.past)

proc valueOf(s: string, first, past: int): Value {.raises: [VectorTileError].} =
  var pos = first
  var found = none(Value)
  while pos < past:
    let f = nextField(s, pos, past)
    case f.number
    of 1:
      if f.wire != wBytes:
        raiseVectorTile("a text value that is not text")
      found = some(Value(kind: vkText, text: s[f.first ..< f.past]))
    of 2:
      if f.wire != wFixed32:
        raiseVectorTile("a float value of the wrong size")
      found =
        some(Value(kind: vkNumber, number: float(cast[float32](uint32(f.numeric)))))
    of 3:
      if f.wire != wFixed64:
        raiseVectorTile("a double value of the wrong size")
      found = some(Value(kind: vkNumber, number: cast[float64](f.numeric)))
    of 4:
      found = some(Value(kind: vkWhole, whole: cast[int64](f.numeric)))
    of 5:
      if f.numeric > uint64(high(int64)):
        raiseVectorTile("a whole number too big to hold")
      found = some(Value(kind: vkWhole, whole: int64(f.numeric)))
    of 6:
      found = some(Value(kind: vkWhole, whole: unzigzag(f.numeric)))
    of 7:
      found = some(Value(kind: vkTruth, truth: f.numeric != 0))
    else:
      discard
  if found.isNone:
    raiseVectorTile("a value with nothing in it")
  found.get

proc geometryOf(
    commands: seq[uint64], kind: GeomKind
): seq[seq[TilePoint]] {.raises: [VectorTileError].} =
  ## The parts a feature's commands draw.
  const inside = int64(low(int32)) .. int64(high(int32))
  var x, y = 0'i64
  var i = 0
  while i < commands.len:
    let id = commands[i] and 7
    let count = commands[i] shr 3
    inc i
    case id
    of 1, 2:
      if count > uint64(commands.len - i) div 2:
        raiseVectorTile("a command with more points than the geometry holds")
      if id == 2 and result.len == 0:
        raiseVectorTile("a line drawn before a move")
      for _ in 0 ..< int(count):
        x += unzigzag(commands[i])
        y += unzigzag(commands[i + 1])
        i += 2
        if x notin inside or y notin inside:
          raiseVectorTile("a point far outside the tile")
        let p = (int32(x), int32(y))
        if id == 1:
          result.add @[p]
        else:
          result[^1].add p
    of 7:
      if result.len == 0:
        raiseVectorTile("a ring closed before it began")
      result[^1].add result[^1][0]
    else:
      raiseVectorTile("a command the format does not have")
  if kind == gkLine and result.anyIt(it.len < 2):
    raiseVectorTile("a line of one point")

proc featureOf(
    s: string, first, past: int, keys: seq[string], values: seq[Value]
): Feature {.raises: [VectorTileError].} =
  var pos = first
  var commands: seq[uint64]
  while pos < past:
    let f = nextField(s, pos, past)
    case f.number
    of 2:
      let tags = packed(s, f)
      if tags.len mod 2 != 0:
        raiseVectorTile("a feature's values are not in pairs")
      for k in countup(0, tags.high, 2):
        if tags[k] >= uint64(keys.len) or tags[k + 1] >= uint64(values.len):
          raiseVectorTile("a feature's value that the layer does not have")
        result.values.add (keys[int(tags[k])], values[int(tags[k + 1])])
    of 3:
      if f.wire != wVarint:
        raiseVectorTile("a feature's kind that is not a number")
      result.kind =
        if f.value <= uint64(ord(high(GeomKind))):
          GeomKind(f.value)
        else:
          gkUnknown
    of 4:
      commands = packed(s, f)
    else:
      discard
  result.parts = geometryOf(commands, result.kind)

proc layerOf(
    s: string, first, past: int, wanted: openArray[string]
): Option[Layer] {.raises: [VectorTileError].} =
  ## The layer, if it is one of those wanted (its fields may come in any order: the features are read last).
  var pos = first
  var layer = Layer(extent: defaultExtent)
  var named = false
  var keys: seq[string]
  var values: seq[Value]
  var features: seq[Field]
  while pos < past:
    let f = nextField(s, pos, past)
    case f.number
    of 1:
      if f.wire != wBytes:
        raiseVectorTile("a layer's name that is not text")
      layer.name = s[f.first ..< f.past]
      named = true
    of 2:
      if f.wire != wBytes:
        raiseVectorTile("a feature that is not a message")
      features.add f
    of 3:
      if f.wire != wBytes:
        raiseVectorTile("a key that is not text")
      keys.add s[f.first ..< f.past]
    of 4:
      if f.wire != wBytes:
        raiseVectorTile("a value that is not a message")
      values.add valueOf(s, f.first, f.past)
    of 5:
      if f.wire != wVarint or f.value == 0 or f.value > uint64(maxExtent):
        raiseVectorTile("a layer's extent that is not a size")
      layer.extent = int(f.value)
    else:
      discard
  if not named:
    raiseVectorTile("a layer with no name")
  if layer.name notin wanted:
    return none(Layer)
  for f in features:
    layer.features.add featureOf(s, f.first, f.past, keys, values)
  some(layer)

proc readTile*(
    bytes: string, wanted: openArray[string]
): seq[Layer] {.raises: [VectorTileError].} =
  ## The layers of the tile that are `wanted`, in the tile's order (a layer the tile does not have is not there).
  var pos = 0
  while pos < bytes.len:
    let f = nextField(bytes, pos, bytes.len)
    if f.number == 3:
      if f.wire != wBytes:
        raiseVectorTile("a layer that is not a message")
      let layer = layerOf(bytes, f.first, f.past, wanted)
      if layer.isSome:
        result.add layer.get

func text*(f: Feature, key: string): Option[string] =
  ## The feature's text value of `key`; none if it has none, or it is not text.
  for (k, v) in f.values:
    if k == key and v.kind == vkText:
      return some(v.text)

func lonLat*(z, x, y, extent: int, p: TilePoint): tuple[lon, lat: float] =
  ## Where a point of tile `z/x/y` is, in degrees (Web Mercator, as the tiles are cut).
  let n = float(1 shl z)
  let fx = (float(x) + float(p.x) / float(extent)) / n
  let fy = (float(y) + float(p.y) / float(extent)) / n
  (fx * 360.0 - 180.0, radToDeg(arctan(sinh(PI * (1.0 - 2.0 * fy)))))

func tileOf*(z: int, lon, lat: float): tuple[x, y: int] =
  ## The tile at zoom `z` that holds a place (a latitude beyond the projection's, about 85°, is in the edge row).
  let n = 1 shl z
  let fy = (1.0 - ln(tan(degToRad(lat)) + 1.0 / cos(degToRad(lat))) / PI) / 2.0
  (
    clamp(int(floor((lon + 180.0) / 360.0 * float(n))), 0, n - 1),
    clamp(int(floor(clamp(fy, 0.0, 1.0) * float(n))), 0, n - 1),
  )
