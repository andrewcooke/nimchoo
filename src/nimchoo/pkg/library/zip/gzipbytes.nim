## Reading a gzip file (RFC 1952) from bytes in memory: one member, deflated, checked against the size and the CRC-32 in
## its trailer.  As for a zip entry (`zipbytes.nim`), zippy cannot stop at a size, so the caller gives the most it will
## take, and may give an `Inflater` that inflates where a runaway is contained (`zipchild.nim`).

import zippy/crc
import ../bytes/bytes
import ./zipbytes

{.push raises: [].}

const
  ftext = 1'u8
  fhcrc = 2'u8
  fextra = 4'u8
  fname = 8'u8
  fcomment = 16'u8
  fixedHeader = 10
  trailer = 8

func isGzip*(raw: string): bool =
  ## Whether the bytes start as a gzip file does.
  raw.len >= 2 and raw[0] == '\x1f' and raw[1] == '\x8b'

func payload(raw: string): Slice[int] {.raises: [ZipError].} =
  ## Where the deflated bytes are: after the header (and its optional parts), before the trailer.
  if raw.len < fixedHeader + trailer or not isGzip(raw):
    raiseZip("not a gzip file")
  if raw[2] != '\x08':
    raiseZip("unsupported gzip compression " & $ord(raw[2]))
  let flags = uint8(ord(raw[3]))
  if (flags and not (ftext or fhcrc or fextra or fname or fcomment)) != 0:
    raiseZip("unknown gzip flags")
  var p = fixedHeader
  template need(n: int) =
    if p + n > raw.len - trailer:
      raiseZip("truncated gzip file")

  if (flags and fextra) != 0:
    need(2)
    let n = int(raw.getUint(p, 2))
    p += 2
    need(n)
    p += n
  for flag in [fname, fcomment]:
    if (flags and flag) != 0:
      while true:
        need(1)
        inc p
        if raw[p - 1] == '\0':
          break
  if (flags and fhcrc) != 0:
    need(2)
    p += 2
  p ..< raw.len - trailer

proc readGzip*(
    raw: string, limit: int, inflate: Inflater = nil
): string {.raises: [ZipError].} =
  ## The contents of the gzip file `raw` (inflated with `inflate` if given), at most `limit` bytes.  A ZipError if it is
  ## not a gzip file, is damaged, or comes to more.
  let span = payload(raw)
  let size = int(raw.getUint(raw.len - 4, 4))
    # (the size modulo 2^32: the files read here are far smaller)
  if size > limit:
    raiseZip("gzip file too large")
  let deflated = raw[span]
  result =
    if inflate.isNil:
      inflateHere(deflated, size, limit)
    else:
      inflate(deflated, size, limit)
  if result.len != size:
    raiseZip("gzip file has the wrong size")
  if crc32(result) != uint32(raw.getUint(raw.len - 8, 4)):
    raiseZip("gzip file is damaged (its checksum is wrong)")
