## The offsets of a zone's clock, from TZif files: copies of the system's (in `test_zoneinfo/`) and files made by hand.

import std/[options, os, strutils, times, unittest]
import nimchoo/pkg/library/time/time
import nimchoo/pkg/library/zoneinfo/zoneinfo

let dir = currentSourcePath.parentDir / "test_zoneinfo"

func at(s: string): UnixTime =
  {.cast(noSideEffect).}:
    try:
      UnixTime(parse(s, "yyyy-MM-dd'T'HH:mm:ss", utc()).toTime.toUnix)
    except TimeParseError, ValueError:
      raiseAssert s

func be32(x: int64): string =
  for k in countdown(3, 0):
    result.add char((x shr (8 * k)) and 0xFF)

func v1(changes: seq[(int64, int)], offsets: seq[int]): string =
  ## A version 1 file: the changes (the instant, the kind after it) and the kinds' offsets.
  result = "TZif" & '\0' & repeat('\0', 15)
  for c in [0, 0, 0, changes.len, offsets.len, 4]:
    result.add be32(c)
  for (t, _) in changes:
    result.add be32(t)
  for (_, k) in changes:
    result.add char(k)
  for o in offsets:
    result.add be32(o) & '\0' & '\0'
  result.add "XYZ\0"

suite "zoneinfo: the offset of a zone's clock at an instant":
  test "Santiago: winter, summer, and the spring of 2020; London in summer":
    var z = openZones(dir)
    check z.hasRules
    check z.offsetAt("America/Santiago", at("2020-04-20T09:34:39")) == some(-4 * 3600)
    check z.offsetAt("America/Santiago", at("2020-05-11T09:45:56")) == some(-4 * 3600)
    check z.offsetAt("America/Santiago", at("2026-12-08T10:37:44")) == some(-3 * 3600)
    check z.offsetAt("America/Santiago", at("1890-01-01T00:00:00")) == some(-16965)
      # (before the first change: the local mean time of Santiago)
    check z.offsetAt("Europe/London", at("2025-06-22T09:46:49")) == some(3600)
    check z.offsetAt("Europe/London", at("2025-01-22T09:46:49")) == some(0)
  test "after the last change a file lists: its rule, if it has no summer time":
    var z = openZones(dir)
    check z.offsetAt("America/Lima", at("2026-01-01T00:00:00")) == some(-5 * 3600)
    check z.offsetAt("America/Santiago", at("2040-01-01T00:00:00")).isNone
      # (a rule with summer time is not followed)
  test "a zone that cannot be had is none: missing, a name that leaves the directory, no directory":
    var z = openZones(dir)
    check z.offsetAt("America/Nowhere", at("2020-01-01T00:00:00")).isNone
    check z.offsetAt("../test_zoneinfo/America/Lima", at("2020-01-01T00:00:00")).isNone
    check z.offsetAt("/etc/passwd", at("2020-01-01T00:00:00")).isNone
    check z.offsetAt("", at("2020-01-01T00:00:00")).isNone
    var none = openZones(dir / "nothing here")
    check not none.hasRules
    check none.offsetAt("America/Lima", at("2020-01-01T00:00:00")).isNone
  test "a version 1 file, made by hand: before, between and after its changes":
    let r = parseRules(v1(@[(1000'i64, 1), (2000'i64, 0)], @[-3600, 7200])).get
    check r.offsetAt(UnixTime(999)) == some(-3600)
    check r.offsetAt(UnixTime(1000)) == some(7200)
    check r.offsetAt(UnixTime(1999)) == some(7200)
    check r.offsetAt(UnixTime(2000)).isNone # (no rule after the last change)
  test "what is not a TZif file, or is cut short or inconsistent, is none, never a crash":
    let santiago = readFile(dir / "America/Santiago")
    for n in 0 ..< santiago.len:
      discard parseRules(santiago[0 ..< n])
    check parseRules(santiago[0 ..< 100]).isNone
    check parseRules("").isNone and parseRules("TZif").isNone and
      parseRules("not a zone").isNone
    check parseRules(v1(@[(1000'i64, 5)], @[0])).isNone # (a kind there is not)
    check parseRules(v1(@[(2000'i64, 0), (1000'i64, 0)], @[0])).isNone # (out of order)
    check parseRules(v1(@[], @[30 * 3600])).isNone # (no clock is 30 hours out)
    var flipped = santiago
    for k in 0 ..< flipped.len:
      let was = flipped[k]
      flipped[k] = char(ord(was) xor 0xFF)
      discard parseRules(flipped)
      flipped[k] = was
