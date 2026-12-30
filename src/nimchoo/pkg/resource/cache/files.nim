## The files outside the database, by kind: what is in the cache directory (`cache.nim`) and what can be deleted
## from it.  What the program put there is made again when it is needed (downloaded, generated or unpacked from the
## program), so deleting it loses nothing but the time.  The author's own files in `system/` (changed or added: told
## by the manifest, `unpack.nim`) are not, and are kept unless asked.  The server's token is not a kind and is never
## touched.

import std/[algorithm, options, os, sequtils, strutils, tables]
import ../../library/hashing/hashing
import ../../library/ui/units
import ./[cache, unpack]

{.push raises: [].}

type
  Kind* = enum
    ckDownloads = "downloads"
      ## fetched from the net (the GeoNames country files, terrain tiles): `data/`
    ckSystem = "system" ## unpacked from the program (the profile, templates): `system/`
    ckGeojson = "geojson"
      ## made by commands: `user/*.geojson`, and so on: one for each `UserFile`, in its order
    ckCsv = "csv"
    ckJson = "json"
    ckHtml = "html"

  Use* = object
    count*: int
    bytes*: int64
    authors*: int ## how many of them are the author's (in `system/`: changed or added)

  CachedFile* = object
    path*: string ## from the top of the cache directory: "system/themes/dark.theme"
    bytes*: int64
    authors*: bool
      ## the author's (changed or added), not the program's: only in a `tracked` kind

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
    "files unpacked from the program (the profile, the licence notice, page templates, themes); unpacked again.  Your own (changed or added) are kept"
  of ckGeojson, ckCsv, ckJson, ckHtml:
    userFiles[UserFile(ord(k) - ord(ckGeojson))].help

func kindWords*(): seq[string] =
  ## The names of the kinds, and `all`: what `--delete` takes.
  for k in Kind:
    result.add $k
  result.add "all"

func kindNames*(): string =
  ## "downloads, system, geojson, csv, json, html"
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
  counted(use.count, "file", "files") & " (" & $humanBytes(use.bytes) & ")"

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
  of ckGeojson, ckCsv, ckJson, ckHtml:
    walkFiles(userDir(dir), $kind)

func tracked*(kind: Kind): bool =
  ## Whether the author's files of the kind are told from the program's (by the manifest of what was unpacked); in the
  ## other kinds every file counts as the program's.
  kind == ckSystem

func below(path, top: string): string =
  ## `path` from `top`, which holds it (as the walks give them), with `/` between its parts.
  let p =
    if path.startsWith(top & DirSep):
      path[top.len + 1 .. ^1]
    else:
      path
  p.replace(DirSep, '/')

proc cachedFiles*(dir: string, kind: Kind): seq[CachedFile] =
  ## The files of the kind in the cache directory `dir`, by path; a file that cannot be read counts as the author's.
  let manifest =
    if kind.tracked:
      readManifest(dir)
    else:
      initTable[string, string]()
  for path in filesOf(dir, kind):
    var f = CachedFile(path: path.below(dir))
    try:
      f.bytes = getFileSize(path)
      if kind.tracked:
        let name = path.below(systemDir(dir))
        let recorded =
          if name in manifest:
            some(manifest.getOrDefault(name))
          else:
            none(string)
        f.authors = isAuthors(sha256Hex(readFile(path)), recorded)
    except IOError, OSError:
      f.authors = kind.tracked
    result.add f
  result.sort(
    proc(a, b: CachedFile): int =
      cmp(a.path, b.path)
  )

func useOf*(files: seq[CachedFile]): Use =
  ## How many files, how big, and how many of them are the author's.
  for f in files:
    inc result.count
    result.bytes += f.bytes
    if f.authors:
      inc result.authors

proc useOf*(dir: string, kind: Kind): Use =
  ## What there is of the kind (nothing if the directory is missing).
  useOf(cachedFiles(dir, kind))

proc removeEmptyDirs(dir: string) =
  ## Remove the directories below `dir` that hold no file, and `dir` itself if it holds none.
  try:
    var dirs: seq[string]
    for path in walkDirRec(dir, yieldFilter = {pcDir}):
      dirs.add path
    for d in dirs.sortedByIt(-it.len):
      if walkDirRec(d).toSeq.len == 0:
        removeDir d
    if walkDirRec(dir).toSeq.len == 0:
      removeDir dir
  except OSError:
    discard

proc deleteKind*(dir: string, kind: Kind, everything: bool): Use =
  ## Delete the files of the kind, but the author's unless `everything`; returns what was deleted.  A file that cannot
  ## be deleted is left (and not counted).  The directories of `downloads` and `system` go too, if nothing is left in
  ## them.
  for f in cachedFiles(dir, kind):
    if f.authors and not everything:
      continue
    try:
      removeFile dir / f.path
      inc result.count
      result.bytes += f.bytes
      if f.authors:
        inc result.authors
    except OSError:
      discard
  case kind
  of ckDownloads:
    removeEmptyDirs dataDir(dir)
  of ckSystem:
    removeEmptyDirs systemDir(dir)
  of ckGeojson, ckCsv, ckJson, ckHtml:
    discard
