import std/[algorithm, options, os, sequtils, strutils, tables, unittest]
import nimchoo/pkg/library/bytes/bytes
import nimchoo/pkg/library/warnings/warnings
import nimchoo/pkg/format/fit/[load, reader, records, time, tokens]
import ../../support/[choochoo, fitbuilder, fuzzsamples]

const
  profilePath = sdkProfile
  sdkDir = testSource / "sdk/"
  dataDirs = [sdkDir, testSource / "personal/"]

let p = loadProfile(profilePath)

proc decodeAll(body: seq[byte]): (Reader, seq[Record]) =
  var r = initReader(p, fitFile(body))
  var recs: seq[Record]
  for rec in r.records(p):
    recs.add rec
  (r, recs)

func fv(r: Record, name: string): FieldValue =
  let f = r.field(name)
  doAssert f.isSome, "no field " & name & " in " & r.fields.mapIt(it.name).join(",")
  f.get

func allSome[T](xs: seq[T]): seq[Option[T]] =
  ## The elements of a field whose every element has a value.
  xs.mapIt(some(it))

func names(r: Record): seq[string] =
  r.fields.mapIt(it.name)

func str(s: string, n: int): seq[byte] =
  ## `s` NUL-padded to `n` bytes.
  result = newSeq[byte](n)
  for i, c in s:
    result[i] = byte(c)

func csd(speed, dist: int): seq[byte] =
  ## compressed_speed_distance: 12 bits speed, 12 bits distance
  le32(speed or (dist shl 12))[0 .. 2]

suite "decode: a bool is checked for the bad-value marker like every other type":
  # sdm_profile.enabled: a bool (profile base type uint8)
  proc enabled(values: seq[byte], base = 0x02): Record =
    let (_, recs) = decodeAll(defn(0, 5, @[(0, values.len, base)]) & b(0) & values)
    check recs.len == 1
    recs[0]

  test "0 and 1 are false and true":
    check enabled(b(0)).fv("enabled").ints == allSome(@[0'i64])
    check enabled(b(1)).fv("enabled").ints == allSome(@[1'i64])
    check enabled(b(7)).fv("enabled").ints == allSome(@[1'i64])
      # (anything else that is not the marker)

  test "the marker (255) leaves the field out; it is not true":
    check enabled(b(0xff)).field("enabled").isNone
    check enabled(b(0xff, 0xff)).field("enabled").isNone

  test "an isolated marker in an array is an element with no value, as for numbers":
    check enabled(b(1, 0xff, 0)).fv("enabled").ints ==
      @[some(1'i64), none(int64), some(0'i64)]

suite "decode: floats that are not finite":
  # hrv.time: a float32 (base type 0x88), scale 1000
  proc hrv(values: seq[byte]): (Reader, Record) =
    let (r, recs) = decodeAll(defn(0, 78, @[(0, values.len, 0x88)]) & b(0) & values)
    check recs.len == 1
    (r, recs[0])

  test "a finite value is scaled":
    let (r, rec) = hrv(b(0, 0, 0xc0, 0x3f)) # 1.5
    check rec.fv("time").floats == allSome(@[0.0015])
    check r.warnings.len == 0

  test "the bad-value marker leaves the field out, without a warning":
    let (r, rec) = hrv(b(0xff, 0xff, 0xff, 0xff))
    check rec.field("time").isNone
    check r.warnings.len == 0

  test "a NaN (quiet or signalling) or an infinity leaves the field out, with a warning":
    for bytes in [
      b(0, 0, 0xc0, 0x7f), b(1, 0, 0x80, 0x7f), b(0, 0, 0x80, 0x7f), b(0, 0, 0x80, 0xff)
    ]:
      let (r, rec) = hrv(bytes)
      check rec.field("time").isNone
      check r.warnings.mapIt(it.kind) == @[wkNonFiniteFloat]

  test "an element that is not finite has no value; the others are kept":
    let (r, rec) = hrv(b(0, 0, 0xc0, 0x3f, 0, 0, 0x80, 0x7f))
    check rec.fv("time").floats == @[some(0.0015), none(float)]
    check r.warnings.mapIt(it.kind) == @[wkNonFiniteFloat]

  test "an isolated marker in an array has no value, without a warning":
    let (r, rec) = hrv(b(0xff, 0xff, 0xff, 0xff, 0, 0, 0xc0, 0x3f))
    check rec.fv("time").floats == @[none(float), some(0.0015)]
    check r.warnings.len == 0

suite "decode: the unused slots of an array":
  # hrv.time as a device writes it: uint16 (base type 0x84), scale 1000, the unused slots the marker
  test "an isolated marker has no value, and is not scaled into one":
    let (_, recs) = decodeAll(
      defn(0, 78, @[(0, 6, 0x84)]) & b(0) & le16(977) & le16(0xffff) & le16(960)
    )
    check recs[0].fv("time").floats == @[some(0.977), none(float), some(0.96)]

  test "an array of markers leaves the field out":
    let (_, recs) =
      decodeAll(defn(0, 78, @[(0, 4, 0x84)]) & b(0) & le16(0xffff) & le16(0xffff))
    check recs[0].field("time").isNone

  test "the first element of a field with no value is not a reading":
    # record.heart_rate (uint8) declared with two slots, the first unused
    let (_, recs) = decodeAll(defn(0, 20, @[(3, 2, 0x02)]) & b(0, 0xff, 150))
    check recs[0].fv("heart_rate").ints == @[none(int64), some(150'i64)]
    check recs[0].firstInt("heart_rate").isNone

suite "decode: integers made infinite by a profile's scale":
  test "a tiny scale in a profile leaves out the integer fields it makes infinite, with a warning":
    let small = loadProfileFromBytes(smallProfile(scale = "1e-307"))
    var r = initReader(small, smallProfileFile())
    var recs: seq[Record]
    for rec in r.records(small):
      recs.add rec
    let rides = recs.filterIt(it.name == "record")
    check rides.len == 3
    for rec in rides:
      check rec.field("heart_rate").isNone and rec.field("distance").isNone
      check rec.field("timestamp").isSome
    check r.warnings.len == 6 and r.warnings.allIt(it.kind == wkNonFiniteFloat)

  test "the same profile with its own scales decodes them":
    let small = loadProfileFromBytes(smallProfile())
    var r = initReader(small, smallProfileFile())
    var rides: seq[Record]
    for rec in r.records(small):
      if rec.name == "record":
        rides.add rec
    check rides.len == 3 and rides.allIt(it.field("distance").isSome)
    check r.warnings.len == 0

suite "decode: plain fields":
  test "ints, scaled floats, signed":
    let body =
      defn(
        0,
        20,
        @[
          (253, 4, uint32T),
          (3, 1, uint8T),
          (5, 4, uint32T),
          (78, 4, uint32T),
          (0, 4, sint32T),
        ],
      ) & b(0) & le32(1000) & b(150) & le32(12345) & le32(3000) & le32(-5)
    let (r, recs) = decodeAll(body)
    check recs.len == 1
    check r.warnings.len == 0
    let rec = recs[0]
    check rec.name == "record"
    check rec.number == 20
    check rec.timestamp == some(FitTime(1000))
    check rec.fv("timestamp").ints == allSome(@[1000'i64])
    check rec.fv("timestamp").typeName == "date_time"
    check rec.fv("timestamp").units == "s"
    check rec.fv("heart_rate").kind == vkInt
    check rec.fv("heart_rate").ints == allSome(@[150'i64])
    check rec.fv("heart_rate").units == "bpm"
    check rec.fv("heart_rate").number == some(3)
    check rec.fv("distance").floats == allSome(@[123.45]) # 12345 / 100
    check rec.fv("enhanced_altitude").floats == allSome(@[100.0]) # 3000 / 5 - 500
    check rec.fv("position_lat").ints == allSome(@[-5'i64])
    check rec.names ==
      @["timestamp", "heart_rate", "distance", "enhanced_altitude", "position_lat"]

  test "enumerations stay numeric; valueName gives the profile name":
    let body = defn(0, 21, @[(0, 1, enumT), (1, 1, enumT)]) & b(0, 0, 0)
    let (_, recs) = decodeAll(body)
    let ev = recs[0].fv("event")
    check ev.kind == vkInt
    check ev.ints == allSome(@[0'i64])
    check ev.typeName == "event"
    check valueName(p, ev) == "timer"
    check valueName(p, recs[0].fv("event_type")) == "start"

  test "bad values are left out":
    let body = defn(0, 20, @[(3, 1, uint8T), (4, 1, uint8T)]) & b(0, 0xff, 88)
    let (_, recs) = decodeAll(body)
    check recs[0].names == @["cadence"]

  test "strings":
    let body = defn(0, 206, @[(3, 8, stringT)]) & b(0) & str("power", 8)
    let (_, recs) = decodeAll(body)
    check recs[0].fv("field_name").kind == vkString
    check recs[0].fv("field_name").strings == @["power"]

suite "decode: composite fields":
  test "component is decoded as its target field":
    let body =
      defn(0, 20, @[(2, 2, uint16T), (6, 2, uint16T)]) & b(0) & le16(3000) & le16(2500)
    let (_, recs) = decodeAll(body)
    check recs[0].names == @["enhanced_altitude", "enhanced_speed"]
    check recs[0].fv("enhanced_altitude").floats == allSome(@[100.0])
    check recs[0].fv("enhanced_speed").floats == allSome(@[2.5])
    check recs[0].fv("enhanced_altitude").number == some(78)

  test "nested: outermost scale wins":
    # speed 1000 -> speed -> enhanced_speed, scaled by 100 (not 1000)
    let body = defn(0, 20, @[(8, 3, byteT)]) & b(0) & csd(1000, 160)
    let (_, recs) = decodeAll(body)
    check recs[0].names == @["enhanced_speed", "distance"]
    check recs[0].fv("enhanced_speed").floats == allSome(@[10.0])
    check recs[0].fv("enhanced_speed").units == "m/s"
    check recs[0].fv("distance").floats == allSome(@[10.0]) # 160 / 16
    check recs[0].fv("distance").units == "m"

  test "composite larger than 8 bytes (hr.event_timestamp_12)":
    # 8 x 12 bits: 1, 2, ... 8 packed low bits first, giving one array; the
    # profile lists 10 components, the extra two do not fit and are ignored
    var big: seq[byte] = newSeq[byte](12)
    for i in 0 ..< 8:
      for k in 0 ..< 12:
        if (((i + 1) shr k) and 1) == 1:
          let bit = i * 12 + k
          big[bit div 8] = big[bit div 8] or byte(1 shl (bit mod 8))
    let msg = p.messages["hr"]
    let body = defn(0, msg.number, @[(10, 12, byteT)]) & b(0) & big
    let (r, recs) = decodeAll(body)
    check r.warnings.len == 0
    check recs[0].fields.len == 1
    check recs[0].fields[0].name == "event_timestamp"
    check recs[0].fields[0].floats ==
      allSome(
        @[
          1.0 / 1024,
          2.0 / 1024,
          3.0 / 1024,
          4.0 / 1024,
          5.0 / 1024,
          6.0 / 1024,
          7.0 / 1024,
          8.0 / 1024,
        ]
      )

  test "big-endian composite":
    let body = defn(0, 20, @[(6, 2, uint16T)], big = true) & b(0) & be16(2500)
    let (_, recs) = decodeAll(body)
    check recs[0].fv("enhanced_speed").floats == allSome(@[2.5])

  test "bad composite is dropped":
    let body = defn(0, 20, @[(6, 2, uint16T)]) & b(0) & le16(0xffff)
    let (_, recs) = decodeAll(body)
    check recs[0].fields.len == 0

  test "one entry per name: the widest source wins (data over data16)":
    # event.data16 (16 bits, via a component) and event.data (32 bits) both
    # give timer_trigger; use different values to see which one is kept
    let body =
      defn(0, 21, @[(0, 1, enumT), (2, 2, uint16T), (3, 4, uint32T)]) & b(0, 0) & le16(
        4
      ) & le32(9)
    let (_, recs) = decodeAll(body)
    check recs[0].names == @["event", "timer_trigger"]
    check recs[0].fv("timer_trigger").ints == allSome(@[9'i64])
    check recs[0].fv("timer_trigger").bits == 32

  test "one entry per name: enhanced_altitude over altitude":
    let body =
      defn(0, 20, @[(2, 2, uint16T), (78, 4, uint32T)]) & b(0) & le16(3000) & le32(3500)
    let (_, recs) = decodeAll(body)
    check recs[0].names == @["enhanced_altitude"]
    check recs[0].fv("enhanced_altitude").floats == allSome(@[200.0]) # 3500 / 5 - 500

  test "one entry per name: the narrow value is kept if the wide one is bad":
    let body =
      defn(0, 20, @[(2, 2, uint16T), (78, 4, uint32T)]) & b(0) & le16(3000) &
      le32(0xffffffff'i64)
    let (_, recs) = decodeAll(body)
    check recs[0].names == @["enhanced_altitude"]
    check recs[0].fv("enhanced_altitude").floats == allSome(@[100.0])

  test "accumulated component rolls over":
    let body =
      defn(0, 20, @[(8, 3, byteT)]) & b(0) & csd(0, 160) & b(0) & csd(0, 100) & b(0) &
      csd(0, 200)
    let (_, recs) = decodeAll(body)
    check recs.mapIt(it.fv("distance").floats[0].get) ==
      @[10.0, 4196.0 / 16, 4296.0 / 16]

  test "accumulators are per message":
    let body =
      defn(0, 20, @[(8, 3, byteT)]) & defn(1, 18, @[(3, 1, uint8T)]) & b(0) & csd(
        0, 160
      ) & b(0) & csd(0, 100)
    let (_, recs) = decodeAll(body)
    check recs[1].fv("distance").floats == allSome(@[4196.0 / 16])

suite "decode: dynamic fields":
  test "subfield chosen by the referenced field":
    let body =
      defn(0, 23, @[(2, 2, uint16T), (4, 2, uint16T)]) & b(0) & le16(1) & le16(1000) &
        # garmin
      b(0) & le16(263) & le16(1000) & # favero
      b(0) & le16(9999) & le16(1000) # unknown manufacturer
    let (_, recs) = decodeAll(body)
    check recs[0].names == @["manufacturer", "garmin_product"]
    check recs[0].fv("garmin_product").ints == allSome(@[1000'i64])
    check recs[1].names == @["manufacturer", "favero_product"]
    check recs[2].names == @["manufacturer", "product"]

  test "reference may come later in the definition":
    let body =
      defn(0, 23, @[(4, 2, uint16T), (2, 2, uint16T)]) & b(0) & le16(1000) & le16(1)
    let (_, recs) = decodeAll(body)
    check recs[0].names == @["garmin_product", "manufacturer"]

  test "session.total_cycles by sport":
    let body =
      defn(0, 18, @[(5, 1, enumT), (10, 4, uint32T)]) & b(0, 1) & le32(500) & # running
      b(0, 2) & le32(500) & # cycling
      b(0, 0) & le32(500) # generic
    let (_, recs) = decodeAll(body)
    check recs[0].names == @["sport", "total_strides"]
    check recs[1].names == @["sport", "total_strokes"]
    check recs[2].names == @["sport", "total_cycles"]
    check recs[2].fv("total_cycles").units == "cycles"

  test "composite whose target is dynamic (event.data16 -> data)":
    let body =
      defn(0, 21, @[(0, 1, enumT), (2, 2, uint16T)]) & b(0, 0) & le16(4) &
        # timer: data is timer_trigger
      b(0, 3) & le16(4) # no subfield for this event
    let (_, recs) = decodeAll(body)
    check recs[0].names == @["event", "timer_trigger"]
    check recs[0].fv("timer_trigger").ints == allSome(@[4'i64])
    check recs[1].names == @["event", "data"]

suite "decode: timestamps":
  test "compressed timestamp header adds a timestamp field":
    let body =
      defn(0, 20, @[(253, 4, uint32T), (3, 1, uint8T)]) & b(0) & le32(1000) & b(150) &
      defn(1, 20, @[(3, 1, uint8T)]) & @[byte(0x80 or (1 shl 5) or 12)] & b(99)
    let (_, recs) = decodeAll(body)
    check recs[1].names == @["timestamp", "heart_rate"]
    check recs[1].fv("timestamp").ints == allSome(@[1004'i64])
    check recs[1].timestamp == some(FitTime(1004))

  test "timestamp_16 stays raw; the record gets the expanded time":
    let msg = p.messages["monitoring"]
    let n16 = msg.fields["timestamp_16"].number.get
    let body =
      defn(0, msg.number, @[(253, 4, uint32T)]) & b(0) & le32(0x15c5c) &
      defn(1, msg.number, @[(n16, 2, uint16T)]) & b(1) & le16(0x5e5e)
    let (r, recs) = decodeAll(body)
    check r.warnings.len == 0
    check recs[1].fv("timestamp_16").ints == allSome(@[0x5e5e'i64])
    check recs[1].fv("timestamp_16").typeName == "timestamp_16"
    check recs[1].timestamp == some(FitTime(0x15c5c + 0x202))

suite "decode: unknown parts":
  test "unknown field number":
    let body = defn(0, 20, @[(3, 1, uint8T), (200, 1, uint8T)]) & b(0, 99, 7)
    let (_, recs) = decodeAll(body)
    check recs[0].names == @["heart_rate", ""]
    check recs[0].fields[1].number == some(200)
    check recs[0].fields[1].ints == allSome(@[7'i64])
    check recs[0].fields[1].typeName == "uint8"

  test "unknown message":
    let body = defn(0, 65000, @[(1, 1, uint8T)]) & b(0, 5)
    let (_, recs) = decodeAll(body)
    check recs[0].name == ""
    check recs[0].number == 65000
    check recs[0].fields.len == 1

suite "decode: developer fields":
  let described =
    defn(
      0,
      206,
      @[
        (0, 1, uint8T), (1, 1, uint8T), (2, 1, uint8T), (3, 8, stringT), (8, 4, stringT)
      ],
    ) & b(0, 0, 1, 132) & str("power", 8) & str("W", 4)

  test "described developer field":
    let body =
      described & defn(1, 20, @[(3, 1, uint8T)], dev = @[(1, 2, 0)]) & b(1, 99) &
      le16(321)
    let (r, recs) = decodeAll(body)
    check r.warnings.len == 0
    check recs.len == 2
    check recs[1].names == @["heart_rate", "power"]
    let f = recs[1].fv("power")
    check f.dev
    check f.ints == allSome(@[321'i64])
    check f.units == "W"
    check f.typeName == "uint16"
    check f.number == some(1)

  test "undescribed developer field is skipped with a warning":
    let body =
      described & defn(1, 20, @[(3, 1, uint8T)], dev = @[(1, 2, 0), (2, 1, 0)]) &
      b(1, 99) & le16(321) & b(5)
    let (r, recs) = decodeAll(body)
    check recs[1].names == @["heart_rate", "power"]
    check r.warnings.len == 1
    check r.warnings[0].kind == wkUndescribedDevField
    check "developer field 2" in r.warnings[0].msg

suite "decode: real files":
  test "Activity.fit: first record matches the SDK CSV":
    var r = initReader(p, readBytes(sdkDir & "Activity.fit"))
    var first: Option[Record]
    for rec in r.records(p):
      if rec.name == "record":
        first = some(rec)
        break
    check first.isSome
    let rec = first.get
    check rec.fv("timestamp").ints == allSome(@[702940946'i64])
    check rec.fv("position_lat").ints == allSome(@[495280430'i64])
    check rec.fv("position_long").ints == allSome(@[-872696681'i64])
    check rec.fv("distance").floats == allSome(@[0.02])
    check abs(rec.fv("enhanced_altitude").floats[0].get - 278.2) < 1e-9
    check rec.fv("enhanced_speed").floats == allSome(@[0.0])

  test "DeveloperData.fit: developer field matches the SDK CSV":
    var r = initReader(p, readBytes(sdkDir & "DeveloperData.fit"))
    var first: Option[Record]
    for rec in r.records(p):
      if rec.name == "record":
        first = some(rec)
        break
    check first.isSome
    let rec = first.get
    check rec.fv("heart_rate").ints == allSome(@[140'i64])
    check rec.fv("distance").floats == allSome(@[510.0])
    check abs(rec.fv("enhanced_speed").floats[0].get - 47.488) < 1e-9
    let dough = rec.fv("doughnuts_earned")
    check dough.dev
    check dough.ints == allSome(@[1'i64])
    check dough.units == "doughnuts"

  test "sdk and personal files decode":
    var files, records = 0
    for dir in dataDirs:
      for path in walkFiles(dir / "*.fit"):
        inc files
        var r = initReader(p, readBytes(path))
        for rec in r.records(p):
          inc records
        if r.warnings.len > 0:
          checkpoint path & ": " & $r.warnings[0 ..< min(3, r.warnings.len)]
          fail()
    check files > 20
    check records > 1000

suite "decode: warnings":
  test "the reader merges tokenizer and decoder warnings in file order":
    # message 1: an undescribed developer field (a decoder warning); message 2
    # has the reserved bit set (a tokenizer warning, at a later offset)
    let body =
      defn(0, 20, @[(3, 1, uint8T)], dev = @[(1, 2, 0)]) & b(0, 99) & le16(7) &
      b(0x10, 98) & le16(8)
    let (r, _) = decodeAll(body)
    check r.warnings.mapIt(it.kind) ==
      @[wkUndescribedDevField, wkReservedBit, wkUndescribedDevField]
    var offsets = r.warnings.mapIt(it.offset)
    check offsets == offsets.sorted
