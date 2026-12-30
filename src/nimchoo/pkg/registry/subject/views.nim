## What every view (`map`, `plot`, `calendar`) does with the subjects and their frames, written once: the SUBJECT and
## the options `--frames` and `--frame` (`frameOptions`, `subjectDoc`, what they ask for: `Asked`), choosing the subject
## and the frames (`--frames`, else those shown unless told otherwise: `chooseView`), the usage's table of the subjects
## and their frames, and stopping, with a warning, when the selection a frame is made from is empty.  The frames are
## each view's own type (`MapFrame`, `PlotFrame`): anything with `subject`, `name`, `summary` and `shown`.

import std/[json, options, sequtils, strutils]
import ../../../core/[errors, extension, globals, line, markup, tabular]
import ../../library/args/[args, usage]
import ../../spine/user/session
import ./subjects

{.push raises: [].}

type
  AskedArgs* = object
    ## What the SUBJECT and the options of `frameOptions` fill in: a view's parse state holds one, called `asked`.
    subjects*: seq[string] ## (at most one: the modes say so)
    frames*: seq[string]
    frame*: string

  Asked* = object ## What a view's command line asks for, of its subject and frames.
    subject*: Option[string] ## none: the view's default
    frames*: seq[string]
      ## what `--file` makes, in the order given; none: the frames that are shown unless told otherwise
    frame*: Option[string]
      ## for the page (with `--worker`): make the data of this one frame, not the page (`?frame=heat`)

func askedOf*(a: AskedArgs): Asked =
  ## What the options said, as the view takes it.
  Asked(
    subject: (if a.subjects.len == 1: some(a.subjects[0])
    else: none(string)),
    frames: a.frames,
    frame: (if a.frame.len > 0: some(a.frame) else: none(string)),
  )

func subjectsWith[T](g: Globals, point: ExtensionPoint[T], typed: string): seq[string] =
  ## The subjects that have frames contributed to a view's `point`, whose names start with `typed`: what the shell may
  ## offer for the SUBJECT of that view (each view's spec says so, from the registry in `g`).
  let frames = g.extensions.get(point)
  for s in g.extensions.get(subjectPoint):
    if s.name.startsWith(typed) and frames.anyIt(it.subject == s.name):
      result.add s.name

template subjectDoc*(point: untyped): PositionalDoc =
  ## The SUBJECT of a view whose frames are contributed to `point`: the shell offers the subjects that have some.
  PositionalDoc(
    name: "SUBJECT",
    completion: completesFrom(
      proc(g: Globals, typed: string): seq[string] {.nimcall, raises: [StoreError].} =
        subjectsWith(g, point, typed)
    ),
  )

func framesOf*[T](all: seq[T], subject: string): seq[T] =
  ## The frames of a subject, in the order they were contributed.
  all.filterIt(it.subject == subject)

func frameNames[T](all: seq[T], typed: string): seq[string] =
  ## The names of the frames that start with what is typed (of every subject: the words before it are not known when
  ## completing), each once.
  for f in all:
    if f.name.startsWith(typed) and f.name notin result:
      result.add f.name

template frameOptions*(P: typedesc, point: untyped): seq[Opt[P]] =
  ## `--frames` and `--frame` of a view whose frames are contributed to `point`, for the parse state `P` (which has a
  ## field `asked: AskedArgs`).
  @[
    listOption[P](
      ["--frames"],
      proc(
          p: var P, name: string, values: seq[string]
      ): Problem {.nimcall, raises: [].} =
        p.asked.frames.add values
        fine,
      "FRAME...",
      ~"with `--file`: the frames to make a file of, separated by spaces (see the table below); default: those marked *.  On the page, tick the frames to draw",
      completion = completesFrom(
        proc(g: Globals, typed: string): seq[string] {.nimcall, raises: [].} =
          frameNames(g.extensions.get(point), typed)
      ),
      valid = frameName,
    ),
    custom(
      P,
      ["--frame"],
      "FRAME",
      ~"for the page, with `--worker`: make the data of this one frame (the page fetches each frame it shows)",
      valid = frameName,
      body = (p.asked.frame = value; fine),
    ),
  ]

proc selectedPicks*(g: Globals, s: Subject): seq[Pick] {.raises: [StoreError].} =
  ## The things of the user's selection of the subject, for a page to tick; none if it is not shown one by one.
  if s.pick.isNone:
    return
  let st = openSession(g)
  defer:
    st.close()
  s.pick.get.selection(st)

func picksJson*(picks: seq[Pick]): string =
  ## The things a page is to tick, as its script reads them.
  var things = newJArray()
  for p in picks:
    things.add %*{
      "id": p.id, "start": p.start, "name": p.short.get(p.name), "label": p.label
    }
  $things

proc chooseSubject*(
    all: seq[Subject], asked: Option[string], view, default: string
): Parsed[Subject] =
  ## The subject asked for (the view's `default` if none was), or what is wrong: `view` is "a map", "a plot" ...
  let subject = findSubject(all, asked, default)
  if subject.isNone:
    return problemWith[Subject](noSubject(all, asked, view, default))
  parsedOk(subject.get)

func notAFrame(name, subject: string, frames: seq[string]): Line =
  ## "'heat' is not a frame of climbs (the frames are ...)".
  let names = frames.join(", ")
  ~"'{name}' is not a frame of {subject} (the frames are {names})"

func framesFor*[T](all: seq[T], subject: string, view: string): Parsed[seq[T]] =
  ## The frames of `subject`, or, if it has none, what is wrong: `view` is "a map", "a calendar" ...
  let mine = framesOf(all, subject)
  if mine.len == 0:
    return problemWith[seq[T]](~"no frame of {subject} can be shown on {view}")
  parsedOk(mine)

func chooseFrames*[T](
    all: seq[T], subject: string, wanted: seq[string], view: string
): Parsed[seq[T]] =
  ## The frames of `subject` asked for, in the order asked (each once); with none asked for, those shown unless told
  ## otherwise (all of them if none is); or what is wrong.  `view` is "a map", "a plot" ...
  let found = framesFor(all, subject, view)
  if found.kind != pkOk:
    return found
  let mine = found.params
  if wanted.len == 0:
    let shown = mine.filterIt(it.shown)
    return parsedOk(if shown.len > 0: shown else: mine)
  var chosen: seq[T]
  for want in wanted:
    let there = mine.filterIt(it.name == want)
    if there.len == 0:
      return problemWith[seq[T]](notAFrame(want, subject, mine.mapIt(it.name)))
    if chosen.allIt(it.name != want):
      chosen.add there[0]
  parsedOk(chosen)

type ViewChoice*[T] = object ## The subject a view shows, and its frames.
  subject*: Subject
  listed*: seq[T]
    ## every frame of the subject, in the order contributed (the page lists them)
  frames*: seq[T] ## what `--file` makes, in order

proc chooseView*[T](
    g: Globals, point: ExtensionPoint[T], asked: Asked, view, default: string
): Parsed[ViewChoice[T]] =
  ## The subject and frames the command line asks for, or what is wrong with them (the registry in `g` says what
  ## exists): `view` is "a map", "a plot" ..., `default` its subject when none is asked for.
  let subject =
    chooseSubject(g.extensions.get(subjectPoint), asked.subject, view, default)
  if subject.kind != pkOk:
    return problemWith[ViewChoice[T]](subject.why)
  let all = g.extensions.get(point)
  let frames = chooseFrames(all, subject.params.name, asked.frames, view)
  if frames.kind != pkOk:
    return problemWith[ViewChoice[T]](frames.why)
  parsedOk(
    ViewChoice[T](
      subject: subject.params,
      listed: framesOf(all, subject.params.name),
      frames: frames.params,
    )
  )

func frameTable*[T](
    subjects: seq[Subject], all: seq[T], room: Room, default: string
): seq[Line] =
  ## The subjects and their frames, as a table for a usage (from the registry), what the marks mean, and the view's
  ## `default` subject.  Frames without names (the calendar's: one a subject) have no column of their own.
  const named = compiles(all[0].name)
  var rows: seq[Row]
  for s in subjects:
    for f in framesOf(all, s.name):
      when named:
        rows.add row(
          @[plain(s.name), plain(f.name & (if f.shown: "*" else: "")), f.summary]
        )
      else:
        rows.add row(@[plain(s.name), f.summary])
  if rows.len == 0:
    return
  when named:
    result = tableLines(grid(@["subject", "frame", "what it is"], rows), room)
    result.add ~""
    result.add (
      ~"* drawn when `--frames` is not given; the subject is {default} when none is given."
    ).wrapped(room)
  else:
    result = tableLines(grid(@["subject", "what it is"], rows), room)
    result.add ~""
    result.add (~"the subject is {default} when none is given.").wrapped(room)

proc stopIfEmpty*(
    g: Globals, st: Session, subject: Subject, reads: bool
): Option[int] {.raises: [StoreError].} =
  ## Whether to stop, and with what status, before a view is made: an empty selection (if what is shown reads it) is
  ## said as a warning and stops with success, since nothing to show is no failure; none: go on.
  if reads and subject.selected(st).len == 0:
    g.warn emptyText(subject)
    return some(exitOk)

proc stopIfEmpty*(
    g: Globals, subject: Subject, reads: bool, command: string
): Option[int] =
  ## The same, in a session of its own (for a view that has none open yet); a failure of the database is reported.
  if not reads:
    return
  var st: Session
  try:
    st = openSession(g)
  except StoreError as e:
    return some(failure(g, command, e.msg))
  try:
    stopIfEmpty(g, st, subject, reads)
  except StoreError as e:
    some(failure(g, command, e.msg))
  finally:
    st.close()
