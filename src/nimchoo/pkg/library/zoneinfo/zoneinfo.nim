## Reading a zone's TZif file (RFC 8536) into the offsets its clock has had, and finding the one at an instant
## (package.nim says what cannot be known).

import std/[algorithm, options, os, sequtils, strutils, tables]
import ../bytes/bytes
import ../time/time

{.push raises: [].}

type
  Rules* = object
    ## The offsets of one zone's clock (seconds east of UTC): `before` until the first change, then `offsets[i]` from
    ## `changes[i]`; after the last, `after` (none: a rule with summer time, not followed here).
    changes: seq[int64]
    offsets: seq[int]
    before: int
    after: Option[int]

  Zones* = object
    ## the rules read so far (none: a zone that could not be read), and where they are read from
    dir*: string
    read: Table[string, Option[Rules]]

const
  systemZones* = "/usr/share/zoneinfo"
    ## the directory of the rules, if `$TZDIR` does not say
  headerSize = 44 ## "TZif", the version, 15 reserved bytes, six counts
  maxOffsetS = 26 * 3600 ## RFC 8536: an offset is within -25:59:59 .. 25:59:59

proc openZones*(dir = ""): Zones =
  ## The zones of `dir`, else of `$TZDIR`, else of the system's directory.
  let d =
    if dir.len > 0:
      dir
    else:
      getEnv("TZDIR", systemZones)
  Zones(dir: d)

proc hasRules*(z: Zones): bool =
  ## Whether the directory of rules is there at all.
  dirExists(z.dir)

func be(data: string, at, size: int): int64 =
  getInt(data, at, size, bigEndian)

func footerOffset(footer: string): Option[int] =
  ## The offset of a POSIX TZ string with no summer time (`<-03>3`, `UTC0`, `EST5`); none for one with summer time, or
  ## one that cannot be read.  (POSIX counts west: `<-03>3` is three hours behind UTC.)
  var i = 0
  if i < footer.len and footer[i] == '<':
    let close = footer.find('>')
    if close < 0:
      return none(int)
    i = close + 1
  else:
    while i < footer.len and footer[i] in Letters:
      inc i
    if i < 3:
      return none(int)
  var sign = 1
  if i < footer.len and footer[i] in {'+', '-'}:
    if footer[i] == '-':
      sign = -1
    inc i
  var parts: seq[int]
  for p in footer[i .. ^1].split(':'):
    if p.len == 0 or p.len > 3 or not p.allCharsInSet(Digits):
      return none(int)
    try:
      parts.add parseInt(p)
    except ValueError:
      return none(int)
  if parts.len == 0 or parts.len > 3:
    return none(int)
  let west =
    parts[0] * 3600 + (if parts.len > 1: parts[1] * 60 else: 0) +
    (if parts.len > 2: parts[2] else: 0)
  if west >= maxOffsetS:
    return none(int)
  some(-sign * west)

func parseRules*(data: string): Option[Rules] =
  ## The rules of a TZif file (version 2 or later: its 64-bit part and its footer; version 1: its 32-bit part, and no
  ## rule after its last change); none if it is not one, or is cut short or inconsistent.
  if data.len < headerSize or not data.startsWith("TZif"):
    return none(Rules)
  func counts(at: int): array[6, int] =
    for k in 0 .. 5:
      result[k] = int(be(data, at + 20 + 4 * k, 4))

  func sizeOf(c: array[6, int], timeSize: int): int =
    let (isut, isstd, leap, times, types, chars) = (c[0], c[1], c[2], c[3], c[4], c[5])
    times * timeSize + times + types * 6 + chars + leap * (timeSize + 4) + isstd + isut

  var c = counts(0)
  if c.anyIt(it < 0 or it > 100_000) or c[4] == 0:
    return none(Rules)
  var at = headerSize
  var timeSize = 4
  let version = data[4]
  if version != '\0':
    let second = headerSize + sizeOf(c, 4)
    if second + headerSize > data.len or data[second ..< second + 4] != "TZif":
      return none(Rules)
    c = counts(second)
    if c.anyIt(it < 0 or it > 100_000) or c[4] == 0:
      return none(Rules)
    at = second + headerSize
    timeSize = 8
  let ends = at + sizeOf(c, timeSize)
  if ends > data.len:
    return none(Rules)
  let (times, types) = (c[3], c[4])
  var offsetOf = newSeq[int](types)
  let typesAt = at + times * timeSize + times
  for k in 0 ..< types:
    let o = int(be(data, typesAt + 6 * k, 4))
    if abs(o) >= maxOffsetS:
      return none(Rules)
    offsetOf[k] = o
  var r = Rules(before: offsetOf[0])
  for k in 0 ..< times:
    let t = be(data, at + k * timeSize, timeSize)
    let kind = int(data[at + times * timeSize + k])
    if kind >= types or (r.changes.len > 0 and t <= r.changes[^1]):
      return none(Rules)
    r.changes.add t
    r.offsets.add offsetOf[kind]
  if timeSize == 8 and ends < data.len and data[ends] == '\n':
    let close = data.find('\n', ends + 1)
    if close > ends:
      let footer = data[ends + 1 ..< close]
      r.after =
        if footer.len == 0: # (an empty footer: the last offset stands)
          some(
            if r.offsets.len > 0:
              r.offsets[^1]
            else:
              r.before
          )
        else:
          footerOffset(footer)
  some(r)

func offsetAt*(r: Rules, t: UnixTime): Option[int] =
  ## The offset of the zone's clock at `t` (none: after the last change listed, under a rule with summer time).
  let s = int64(t)
  if r.changes.len == 0 or s < r.changes[0]:
    return (if r.changes.len == 0: r.after else: some(r.before))
  let k = r.changes.upperBound(s) - 1
  if k == r.changes.high:
    if r.after.isSome:
      return r.after
    return none(int)
  some(r.offsets[k])

func isZoneName(name: string): bool =
  ## Whether the name can be a zone's (`America/Argentina/Mendoza`): no path that leaves the directory.
  name.len > 0 and name.len < 100 and name[0] != '/' and ".." notin name and
    name.allCharsInSet(Letters + Digits + {'/', '_', '-', '+'})

proc offsetAt*(z: var Zones, zone: string, t: UnixTime): Option[int] =
  ## The offset of the zone's clock at `t`; none if its rules cannot be had (package.nim).
  if zone notin z.read:
    var rules = none(Rules)
    if isZoneName(zone):
      try:
        rules = parseRules(readFile(z.dir / zone))
      except IOError, OSError:
        discard
    z.read[zone] = rules
  let rules = z.read.getOrDefault(zone)
  if rules.isNone:
    return none(int)
  rules.get.offsetAt(t)
