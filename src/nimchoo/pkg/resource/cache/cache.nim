## The cache directory, where commands that make files (maps, exports) put
## them, and what such files are called.  A file is named by the command and its options, spelt out
## (`map-activities-routes.geojson`), and is made again on every request: a view shows
## the data as they are now, so a name says what the file is for and nothing about the data.
##
## A name is always a plain file name that can be put in a URL.  The cache directory has two parts, `user/` (made by
## commands) and `system/` (unpacked from the program), and keeps the server's token at its top.  Pure functions: no
## files are touched here.

import std/[options, os, sequtils, strutils]
import ../../../core/logfile

{.push raises: [].}

type UserFile* = enum
  ## The kinds of file commands make in the cache's user part: what may be written there, and served.  A kind is added
  ## here, with its media type and help (`userFiles`), and nowhere else.
  ufGeojson = "geojson"
  ufCsv = "csv"
  ufJson = "json"
  ufHtml = "html"

const
  userFiles*: array[UserFile, tuple[mediaType, help: string]] = [
    ("application/geo+json", "maps made by commands"),
    ("text/csv; charset=utf-8", "tables made by commands"),
    ("application/json", "what the pages of commands read"),
    ("text/html; charset=utf-8", "web pages made by commands"),
  ] ## what the server says each is, and what `nch cache` says of it
  maxNameLength = 200

func isNameChar(c: char): bool =
  c in {'a' .. 'z', '0' .. '9'}

func isValueChar(c: char): bool =
  c in {'a' .. 'z', 'A' .. 'Z', '0' .. '9', '.', '_', ',', '-'}

func isCommandName(s: string): bool =
  ## "ff": lower case letters and digits, not empty.
  s.len > 0 and s.allIt(it.isNameChar)

func isOptionValue*(s: string): bool =
  ## "ab12cd", "lines", "5.5": letters, digits and . _ , -, not empty, and no "--": what a value in an address may be
  ## (a name of a model, a day, a number, a hash).
  s.len > 0 and s.allIt(it.isValueChar) and "--" notin s

func isFileStem*(stem: string): bool =
  ## "map-routes-climbs": a command name, a hyphen, and the options spelt out (letters, digits and . _ , -, no "--").
  let dash = stem.find('-')
  dash > 0 and isCommandName(stem[0 ..< dash]) and isOptionValue(stem[dash + 1 .. ^1]) and
    "--" notin stem and not stem.endsWith('-')

func userDir*(dir: string): string =
  ## Where commands put what they make (maps, charts, pages): a part of the cache directory `dir`.
  ## The server serves nothing else.
  dir / "user"

func systemDir*(dir: string): string =
  ## Where what is unpacked from the program goes (the profile, the licence notice, the page
  ## templates): the other part of the cache directory.  Nothing here is made by a command, and all
  ## of it can be deleted: it is unpacked again.
  dir / "system"

func dataDir*(dir: string): string =
  ## Where what is downloaded goes (the country files for names): the third part of the cache directory. Not made by a
  ## command and not unpacked from the program, so `cache --delete geojson` (and csv, json, html) leave it; `cache
  ## --delete downloads` deletes it.
  dir / "data"

func cacheFile*(dir, stem: string, kind: UserFile): string =
  ## The path of a file of the kind in the cache directory.
  dir / (stem & "." & $kind)

func userFileOf*(name: string): Option[UserFile] =
  ## The kind of the file `name` (as it arrives in a URL), if it is the name of a file this module would make: a plain
  ## file name, of one of the kinds.  The server serves nothing else.
  let (dir, base, ext) = splitFile(name)
  if dir.len > 0 or ext.len < 2 or name.len > maxNameLength + 8 or not isFileStem(base):
    return
  for k in UserFile:
    if ext[1 .. ^1] == $k:
      return some(k)

func isCacheFileName*(name: string): bool =
  ## Whether `name` is the name of a file this module would make (`userFileOf`).
  userFileOf(name).isSome

func cachePath*(nchCache, xdgCache, home: Option[string]): Option[string] =
  ## The cache directory, given $NCH_CACHE, $XDG_CACHE_HOME and the home
  ## directory.  $NCH_CACHE wins; a relative $XDG_CACHE_HOME is ignored (as the XDG
  ## spec says); none if nothing is known.
  if nchCache.isSome and nchCache.get.len > 0:
    return nchCache
  if xdgCache.isSome and xdgCache.get.isAbsolute:
    return some(xdgCache.get / "nch")
  if home.isSome and home.get.len > 0:
    return some(home.get / ".cache" / "nch")
  none(string)

const noCacheDir* =
  "there is no cache directory (set NCH_CACHE, XDG_CACHE_HOME or HOME)"
  ## what every command says when `cacheDir` is none: the one message, with every variable that is read

proc cacheDir*(): Option[string] =
  ## `cachePath` for the real environment.
  cachePath(envOpt("NCH_CACHE"), envOpt("XDG_CACHE_HOME"), envOpt("HOME"))
