## What the views (`map`, `calendar`) do with the subjects, written once: the SUBJECT of a command line (`subjectDoc`)
## and choosing it, the frames a subject has on a view, the usage's table of them, the things of a selection for a page
## to tick, and stopping, with a warning, when the selection a view is made from is empty.

import std/[json, options, sequtils, strutils]
import ../../../core/[errors, extension, globals, line, markup, tabular]
import ../../library/args/[args, usage]
import ../../spine/user/session
import ./subjects

{.push raises: [].}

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
  ## The subject asked for (the view's `default` if none was), or what is wrong: `view` is "a calendar", "a map" ...
  let subject = findSubject(all, asked, default)
  if subject.isNone:
    return problemWith[Subject](noSubject(all, asked, view, default))
  parsedOk(subject.get)

func framesFor*[T](all: seq[T], subject: string, view: string): Parsed[seq[T]] =
  ## The frames of `subject`, or, if it has none, what is wrong: `view` is "a map", "a calendar" ...
  let mine = framesOf(all, subject)
  if mine.len == 0:
    return problemWith[seq[T]](~"no frame of {subject} can be shown on {view}")
  parsedOk(mine)

func frameTable*[T](
    subjects: seq[Subject], all: seq[T], room: Room, default: string
): seq[Line] =
  ## The subjects and their frames, as a table for a usage (from the registry), and the view's `default` subject.
  var rows: seq[Row]
  for s in subjects:
    for f in framesOf(all, s.name):
      rows.add row(@[plain(s.name), f.summary])
  if rows.len == 0:
    return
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
