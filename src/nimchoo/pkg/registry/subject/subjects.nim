## What a view is a view of: the type of a subject and the extension point they are contributed to.
##
## A subject is a kind of thing the user chooses and then looks at in different views (the activities, the climbs).  The
## package that manages one contributes it; every view reads the registry of them, so that none has to know the packages
## above it.  Each view names the subject it shows when it is not told (a plot is of one activity, a map and a calendar
## of the activities).

import std/[options, sequtils, strutils]
import ../../../core/[errors, extension, globals, line, markup, tabular]
import ../../library/args/args
import ../../library/ui/units
import ../../spine/user/session
import ./[sort, values]

{.push raises: [].}

type
  SelectedThings* = proc(st: Session): seq[int64] {.nimcall, raises: [StoreError].}
    ## The things (their numbers) that the user's selection of the subject holds, in its order.

  Pick* = object
    ## One thing of a selection, for a view that shows them one by one (the plot of an activity).
    id*: int64 ## the thing's number (an activity's)
    start*: Option[int64]
      ## when it began, Unix seconds; none for a thing with no time of its own (a climb)
    label*: string ## what the user reads: "2026-11-21 09:21 El Toyo and back"

  PickList* = proc(st: Session): seq[Pick] {.nimcall, raises: [StoreError].}
    ## Some of the subject's things, in their own order.

  SortKeys* = proc(all: seq[Value]): seq[SortKey] {.nimcall, noSideEffect, raises: [].}
    ## The keys the subject's things are sorted by (its command's `--sort`), of the values of every subject.

  Ranking* = proc(st: Session, ids: seq[int64], order: Sorting): seq[int64] {.
    nimcall, raises: [StoreError]
  .} ## The things `ids` (each once) in the order, its keys resolved here.

  Sorts* = object ## how a subject's things are put in another order than their own
    keys*: SortKeys
    rank*: Ranking

  Listed* = object
    ## a subject's things as a table, written as the other displays of them write each figure
    grid*: Grid
      ## a row each (its id the thing's, the selected in `select`), the thing's name in the first column
    sortedBy*: seq[tuple[heading, key: string]]
      ## the headings that sort it, each by the key of the subject (`sorts`) that orders its things so

  Picking* = object ## a subject's things one by one, for a view that shows them so
    selection*: PickList ## the user's selection (in its own order)
    all*: PickList
      ## every one but the retired (in the subject's own order, as its command lists them)
    table*: proc(st: Session): Listed {.nimcall, raises: [StoreError].}
      ## those of `all`, in its order, for the page of the subjects
    sorts*: Sorts

  TimeGap* = tuple[t0, t1: int64]
    ## A stretch of a thing's own time (Unix seconds) in which nothing was recorded: a ride's pause.

  GapList* =
    proc(st: Session, id: int64): seq[TimeGap] {.nimcall, raises: [StoreError].}
    ## The gaps in the time of one thing (by its `Pick.id`), in time order.

  Subject* = object
    name*: string ## what the user types: `nch map activities`
    summary*: Line ## one line, for the list of subjects
    selected*: SelectedThings
      ## what a view shows; it says "the selection is empty" when there are none
    via*: Option[string]
      ## whose selection it is, when the user does not select these things themselves but has those of the things
      ## selected: "activity" (the tags of the selected activities); none: they are selected themselves
    emptyHint*: Line ## what to do about it: "see `nch activities --select`"
    pick*: Option[Picking]
      ## its things one by one, for a view that shows them so; none: the subject is not shown so
    gaps*: Option[GapList]
      ## where a line over a thing's own time breaks (a ride's pauses), so that every line of it breaks at the same
      ## places, whoever drew it; none: nowhere

func emptyText*(s: Subject): Line =
  ## What a view says, as a warning, when the selection it would show is empty: nothing to show is no failure.
  ~"the selection of {s.name} is empty (" & s.emptyHint & ~")"

func selectedText*(s: Subject, n: int): Line =
  ## How many of the things the selection holds, and whose selection that is: "159 selected", "5 via activity
  ## selection".
  if s.via.isSome:
    ~"{count(n)} via {s.via.get} selection"
  else:
    ~"{count(n)} selected"

const subjectPoint* = extensionPoint(Subject, "subject/subjects")
  ## The subjects: contributed by the package that manages the selection of each.

type ThingKey* = object
  ## A key that shows one thing of a subject in another view, from the window that shows it (the summary's): `M`, a map
  ## of the ride.  Contributed by the view.
  key*: char ## none of the window's own keys
  does*: string ## what it does, for the list of keys: "a map of it, in the browser"
  subjects*: proc(ext: Extensions): seq[string] {.nimcall, raises: [].}
    ## those whose things it shows
  open*:
    proc(g: Globals, subject: string, id: int64): Option[Line] {.nimcall, raises: [].}
    ## show the thing (printing nothing: the window is open); why not, if it cannot be

const thingKeyPoint* = extensionPoint(ThingKey, "subject/keys")
  ## The keys that show a thing in another view.

func isWord*(value: string): bool =
  ## A name of a subject or of a frame: lower case letters and digits.
  value.len > 0 and value.allIt(it in {'a' .. 'z', '0' .. '9'})

const frameName* = check(isWord, "the name of a frame")
  ## the values of `--frames` and `--frame` of a view

func isNumber*(value: string): bool =
  ## A whole number, as the number of a thing is written in a page's address.
  value.len in 1 .. 18 and value.allCharsInSet(Digits)

func takeNumber*(value: string): Option[int64] =
  ## The number of a thing, of a text that `isNumber`.
  try:
    some(int64(parseBiggestInt(value)))
  except ValueError:
    raiseAssert "`isNumber` has a value of 18 digits at most: " & value

func takeSubject*(subjects: var seq[string], arg: string): Problem =
  ## The positional `SUBJECT` of a view: a name (`isWord`); the modes allow one.
  if not isWord(arg):
    return refuse(~"'{arg}' is not a name of a subject")
  subjects.add arg
  fine

func findSubject*(
    all: seq[Subject], asked: Option[string], default: string
): Option[Subject] =
  ## The subject the user named, or the view's `default` when none was named; none if there is no such subject.
  let name = asked.get(default)
  for s in all:
    if s.name == name:
      return some(s)

func noSubject*(all: seq[Subject], asked: Option[string], view, default: string): Line =
  ## Why `findSubject` found none: there are none that `view` ("a map") can show, or the name (`asked`, else the view's
  ## `default`) is not one of them.
  if all.len == 0:
    return ~"no subject can be shown on {view}"
  let name = asked.get(default)
  ~"no subject '{name}' (the subjects are " & codeList(all.mapIt(it.name)) & ~")"
