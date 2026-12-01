## The files outside the database, by kind: what is in the cache directory (see ../cache.nim) and
## what can be deleted from it.  Every kind is made again when it is needed (downloaded, generated or
## unpacked from the program), so deleting one loses nothing but the time.  The server's token is
## not a kind and is never touched.

import std/[os, strutils]
import ./cache
import ../ui/units

{.push raises: [].}

type
  Kind* = enum
    ckDownloads = "downloads"
      ## fetched from the net (the GeoNames country files, terrain tiles): `data/`
    ckSystem = "system" ## unpacked from the program (the profile, templates): `system/`
    ckGeojson = "geojson"
      ## made by commands: `user/*.geojson`, and so on: one for each `UserFile`, in its order
    ckCsv = "csv"
    ckHtml = "html"

  Use* = object
    count*: int
    bytes*: int64

func kindOf(f: UserFile): Kind =
  ## The kind of the files of a `UserFile`.
  Kind(ord(f) + ord(ckGeojson))

static:
  # (the kinds of the user part are the `UserFile`s, in the same order: a new one is added to both, or this fails)
  doAssert Kind.high.ord - ckGeojson.ord == UserFile.high.ord
  for f in UserFile:
    doAssert $kindOf(f) == $f

func kindHelp*(k: Kind): string =
  ## What the kind is.
  case k
  of ckDownloads:
    "files fetched from the net (the GeoNames country files, terrain tiles); fetched again when they are needed"
  of ckSystem:
    "files unpacked from the program (the profile, the licence notice, page templates); unpacked again"
  of ckGeojson, ckCsv, ckHtml:
    userFiles[UserFile(ord(k) - ord(ckGeojson))].help

func kindWords*(): seq[string] =
  ## The names of the kinds, and `all`: what `--delete` takes.
  for k in Kind:
    result.add $k
  result.add "all"

func kindNames*(): string =
  ## "downloads, system, geojson, csv, html"
  for k in Kind:
    if result.len > 0:
      result.add ", "
    result.add $k

func parseKind*(s: string, kind: var Kind): bool =
  ## Whether `s` names a kind (case does not matter).
  for k in Kind:
    if $k == s.toLowerAscii:
      kind = k
      return true

func describe*(use: Use): string =
  ## "12 files (3.4MB)", "1 file (12kB)", "no files".
  if use.count == 0:
    return "no files"
  counted(use.count, "file", "files") & " (" & humanBytes(use.bytes) & ")"

proc walkFiles(dir: string, extension = ""): seq[string] =
  ## The files below `dir` (all levels), or those directly in it with the extension; none if there is no such directory.
  try:
    if extension.len == 0:
      for path in walkDirRec(dir):
        result.add path
    else:
      for kind, path in walkDir(dir):
        if kind == pcFile and path.endsWith("." & extension):
          result.add path
  except OSError:
    discard

proc filesOf(dir: string, kind: Kind): seq[string] =
  case kind
  of ckDownloads:
    walkFiles(dataDir(dir))
  of ckSystem:
    walkFiles(systemDir(dir))
  of ckGeojson, ckCsv, ckHtml:
    walkFiles(userDir(dir), $kind)

proc useOf*(dir: string, kind: Kind): Use =
  ## What there is of the kind (nothing if the directory is missing).
  for path in filesOf(dir, kind):
    try:
      result.bytes += getFileSize(path)
      inc result.count
    except OSError:
      discard

proc deleteKind*(dir: string, kind: Kind): Use =
  ## Delete the files of the kind; returns what was there.  A file that cannot be deleted is left (and not counted).
  ## The directories of `downloads` and `system` go too.
  for path in filesOf(dir, kind):
    try:
      let size = getFileSize(path)
      removeFile path
      inc result.count
      result.bytes += size
    except OSError:
      discard
  try:
    case kind
    of ckDownloads:
      removeDir dataDir(dir)
    of ckSystem:
      removeDir systemDir(dir)
    else:
      discard
  except OSError, Exception:
    discard
