import std/[strutils, unittest]
import zippy
import zippy/crc
import nimchoo/core/errors
import nimchoo/packages/util/zip/[gzipbytes, zipbytes]

func le32(n: uint32): string =
  for i in 0 .. 3:
    result.add char((n shr (8 * i)) and 0xff)

proc gz(text: string, name = ""): string =
  ## The gzip file of `text`, made by hand: with a file name in its header if one is given (as `gzip` writes).
  result = "\x1f\x8b\x08" & (if name.len > 0: "\x08" else: "\x00") & "\0\0\0\0\0\x03"
  if name.len > 0:
    result.add name & "\0"
  result.add compress(text, BestSpeed, dfDeflate)
  result.add le32(crc32(text))
  result.add le32(uint32(text.len))

proc refused(raw: string, limit = 1000): string =
  try:
    discard readGzip(raw, limit)
    ""
  except ZipError as e:
    e.msg

suite "gzip files":
  test "a gzip file is read back, with or without a name in its header":
    let text = "the height of the ground ".repeat(40)
    check readGzip(gz(text), 10_000) == text
    check readGzip(gz(text, "S34W071.hgt"), 10_000) == text
    check readGzip(gz(""), 10) == ""
    check readGzip(compress(text, BestSpeed, dfGzip), 10_000) == text # (zippy's own)
    check isGzip(gz("x")) and not isGzip("x") and not isGzip("")

  test "an inflater given is used":
    var used = false
    let inflate: Inflater = proc(
        raw: string, size, limit: int
    ): string {.closure, raises: [ZipError].} =
      used = true
      inflateHere(raw, size, limit)
    check readGzip(gz("heights"), 100, inflate) == "heights"
    check used

  test "what is not a gzip file, or is damaged, or too large, is a ZipError":
    let good = gz("the height of the ground ".repeat(40))
    check "not a gzip file" in refused("this is not a gzip file at all")
    check "not a gzip file" in refused(good[0 .. 12])
    check "too large" in refused(good, limit = 100)
    var badCrc = good
    badCrc[^5] = char(ord(badCrc[^5]) xor 1)
    check "checksum" in refused(badCrc)
    var badSize = good
    badSize[^4] = char(ord(badSize[^4]) xor 1)
    check refused(badSize).len > 0
    check refused(good[0 .. ^20] & good[^8 .. ^1]).len > 0 # deflated bytes cut short
    var badMethod = good
    badMethod[2] = '\x07'
    check "compression" in refused(badMethod)
    let header = good[0 .. 2] & char(ord(good[3]) or 8) & good[4 .. 9]
    check "truncated" in refused(header & "a name that never ends")
      # (no NUL before the trailer)
