## The formats `nch import` reads, and their readers: the one place in the importer that names a format.  A file's format
## is its extension (`formatOf`); each format's reader gives a ride's recording (`ride/recording.nim`).  What a reader needs
## before it can read (FIT's profile, a spreadsheet that takes a moment to load) is made when a file of its format is
## first read, on the thread that reads it: a worker makes its own from `Shared`, plain data.  A `case` over the formats
## rather than an extension point, while there are two or fewer (dev/review-6/plan.md, 2e).

import std/[options, os, strutils]
import ../../../core/errors
import ../../library/ride/recording
import ../../library/warnings/warnings
import ../../format/fit/[activity, default, load, model]

{.push raises: [].}

type
  Format* = enum ## A format a file can be in, by its extension (lower case).
    fmFit = ".fit"

  ProfileSource* = proc(): Profile {.closure, raises: [ProfileError, XlsxError].}
    ## a FIT profile that is not the default (a test's)

  Shared* = object
    ## What a worker makes its own readers from: plain data, the same for every thread.
    fitProfile*: string ## the FIT profile's spreadsheet

  Readers* = ref object
    ## The readers of one thread, each made when a file of its format is first read.
    fitSource: Option[ProfileSource] ## none: the default profile, or `fitBytes`
    fitBytes: Option[string] ## a worker's: the spreadsheet `Shared` gave it
    fit: Option[Profile]
    shared: Shared ## once the default is loaded: what the workers load
    problems*: seq[string]
      ## what is said at the end: a profile of the author's that could not be used (the standard one was)

func formatOf*(path: string): Option[Format] =
  ## The format of a file, by its extension (any case); none if it is no format of ours.
  let ext = path.splitFile.ext.toLowerAscii
  for f in Format:
    if $f == ext:
      return some(f)

func formatNamed*(path: string): Format =
  ## The format of a file named by hand: by its extension, else FIT's (such a file is tried whatever it is called, and
  ## the reader says if it is not one).
  formatOf(path).get(fmFit)

func patterns*(): string =
  ## The files `nch import` reads, as the shell would match them: `*.fit`.
  var all: seq[string]
  for f in Format:
    all.add "*" & $f
  all.join(" or ")

proc newReaders*(fitProfile = none(ProfileSource)): Readers =
  ## Readers for this thread, with the default profile, or the one given.
  Readers(fitSource: fitProfile)

proc newReaders*(s: Shared): Readers =
  ## A worker's readers: its own copy of what the main thread's are made from.
  Readers(fitBytes: some(s.fitProfile))

func canShare*(r: Readers): bool =
  ## Whether workers can make readers like these (not with a profile that is not the default's).
  r.fitSource.isNone and r.fitBytes.isNone

proc profile(r: Readers): Profile {.raises: [ProfileError, XlsxError].} =
  ## The FIT profile, loaded the first time (one that cannot be loaded raises each time: `fkProfile`, not the file's
  ## fault, and not remembered).
  if r.fit.isNone:
    if r.fitSource.isSome:
      r.fit = some(r.fitSource.get()())
    elif r.fitBytes.isSome:
      r.fit = some(loadProfileFromBytes(r.fitBytes.get))
    else:
      let d = defaultProfile()
      if d.problem.isSome:
        r.problems.add d.problem.get
      r.shared = Shared(fitProfile: d.bytes)
      r.fit = some(d.profile)
  r.fit.get

proc shared*(r: Readers): Shared {.raises: [ProfileError, XlsxError].} =
  ## What workers make their readers from: everything loaded now, so that each worker loads the same.
  doAssert r.canShare, "only the default readers are shared"
  discard r.profile()
  r.shared

proc read*(
    r: Readers, f: Format, data: sink seq[byte], ws: var seq[Warning]
): Recording {.raises: [FitError, ImportError, ProfileError, XlsxError].} =
  ## The recording in a file of the format.  Warnings are added to `ws`.  Raises the reader's error if the file cannot be
  ## read (`FitError`), ImportError if it holds no activity, and ProfileError or XlsxError if the reader cannot be made.
  case f
  of fmFit:
    readRecording(r.profile(), data, ws)
