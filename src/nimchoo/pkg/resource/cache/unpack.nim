## The files built into the program that are also kept as files in the cache directory's `system/`
## part (the FIT profile, the licence notice, the page templates, the themes), and which one
## to use.
##
## The program carries each file (`Bundle`).  The first time it is wanted it is unpacked, and the
## hash of what was unpacked is written in the *manifest* (a file at the top of the cache directory).
## After that:
##
##   * a file that is missing is unpacked again (so `system/` can always be deleted);
##   * a file that is still as it was unpacked is untouched by the author, so a newer version in the
##     program replaces it;
##   * a file that is different was put there (or changed) by the author, say a newer FIT SDK profile:
##     it is used as it is and never overwritten.
##
## The decision (`decide`) and the manifest are pure; `resolve` does the files.  A cache directory that
## cannot be used is never an error: the program's own copy is used.

import std/[algorithm, options, os, strutils, tables]
import ../../library/atomic/atomic
import ../../library/hashing/hashing
import ./cache

{.push raises: [].}

type
  Bundle* = object
    name*: string ## the file's name in `system/`
    data*: string ## what the program carries

  FileAction* = enum
    faUnpack ## the file is missing: unpack it
    faRefresh
      ## the file is as unpacked before, and the program has a newer one: replace it
    faCurrent ## the file is what the program carries
    faCustom ## the file is not what was unpacked: use it, never overwrite it

  Source* = enum
    soBundled ## the program's copy (the cache could not be used)
    soUnpacked ## the file in `system/` (the program's, just unpacked or replaced)
    soCustom ## the author's file in `system/`

  Resolved* = object
    data*: string
    source*: Source
    path*: Option[string] ## the file in `system/` (none if there is none)
    hash*: string ## the SHA-256 of `data` (already worked out, so a caller need not)

const
  manifestName* = "manifest"
  noticeBundle* = Bundle(name: "NOTICE", data: staticRead("../../../../../NOTICE"))
    ## The licence notice (the data and libraries the program carries and their licences): kept as a
    ## file in `system/` so that it can be read, and unpacked whenever anything else is.  Nothing
    ## reads it back.

func decide*(fileHash, recorded: Option[string], bundled: string): FileAction =
  ## What to do about a bundled file, given the hash of the file in `system/` (none if it is not
  ## there), the hash recorded when it was unpacked (none if nothing is recorded) and the hash of
  ## the program's copy.
  if fileHash.isNone:
    return faUnpack
  if fileHash.get == bundled:
    return faCurrent
  if recorded.isSome and recorded.get == fileHash.get:
    return faRefresh
  faCustom

func isAuthors*(fileHash: string, recorded: Option[string]): bool =
  ## Whether a file in `system/` is the author's, given its hash and the hash recorded when it was unpacked (none if
  ## nothing is): it is unless it is still what was unpacked.  A file the program never wrote has nothing recorded, so
  ## it is the author's; one it wrote whose record was lost counts as the author's too, which only keeps it.
  recorded != some(fileHash)

func parseManifest*(text: string): Table[string, string] =
  ## `hash  name` lines (lines that are not that are ignored).
  for line in text.splitLines:
    let sep = line.find("  ")
    if sep == 64 and line.len > 66:
      result[line[66 .. ^1]] = line[0 ..< 64]

func formatManifest*(entries: Table[string, string]): string =
  ## The manifest text, sorted by name so that it does not change for nothing.
  var lines: seq[(string, string)] # (name, hash)
  for k, v in entries:
    lines.add (k, v)
  lines.sort()
  for (k, v) in lines:
    result.add v & "  " & k & "\n"

proc readManifest*(top: string): Table[string, string] =
  ## The manifest of the cache directory `top`: the hash of each file unpacked, by its name in `system/`; empty if there
  ## is none.
  try:
    result = parseManifest(readFile(top / manifestName))
  except IOError:
    discard

proc record(top, name, hash: string) =
  ## Write the hash of what was unpacked.  (A failure only means the file counts as the author's
  ## next time, which is why a file equal to the program's own is always `faCurrent` first.)  An entry
  ## whose file is no longer there is left out: one the program still carries is unpacked and recorded
  ## again when it is wanted, so what goes is what the program no longer carries (a renamed theme).
  var entries: Table[string, string]
  for k, v in readManifest(top):
    if fileExists(systemDir(top) / k):
      entries[k] = v
  entries[name] = hash
  try:
    writeAtomic(top / manifestName, formatManifest(entries))
  except IOError, OSError:
    discard

proc resolve*(cache: Option[string], b: Bundle): Resolved {.gcsafe.} =
  ## The data to use for a bundled file, unpacking it into the cache directory's `system/` if need be.  `cache` is
  ## the cache directory; none means there is none (use the program's copy).
  let bundled = sha256Hex(b.data)
  let program = Resolved(data: b.data, source: soBundled, hash: bundled)
    # (the program's copy)
  if cache.isNone:
    return program
  let top = cache.get
  let path = systemDir(top) / b.name
  var current: Option[string]
  var onDisk = ""
  try:
    if fileExists(path):
      onDisk = readFile(path)
      current = some(sha256Hex(onDisk))
  except IOError, OSError:
    return program # unreadable: the program's copy will do
  var recorded = none(string)
  for k, v in readManifest(top):
    if k == b.name:
      recorded = some(v)
  case decide(current, recorded, bundled)
  of faCustom:
    return Resolved(data: onDisk, source: soCustom, path: some(path), hash: current.get)
  of faCurrent:
    if recorded != some(bundled):
      record(top, b.name, bundled)
    return Resolved(data: b.data, source: soUnpacked, path: some(path), hash: bundled)
  of faUnpack, faRefresh:
    if b.name != noticeBundle.name:
      discard resolve(cache, noticeBundle) # (the notice goes with them)
    try:
      writeAtomic(path, b.data)
    except IOError, OSError:
      return program # cannot write: the program's copy will do
    record(top, b.name, bundled)
    return Resolved(data: b.data, source: soUnpacked, path: some(path), hash: bundled)

proc unpackNotice*(top: string) =
  ## Put NOTICE in `top`'s `system/` part, if it is not already there.
  discard resolve(some(top), noticeBundle)

proc resolve*(b: Bundle): Resolved =
  ## ... in the cache directory the environment points to (see cache.nim).
  resolve(cacheDir(), b)
