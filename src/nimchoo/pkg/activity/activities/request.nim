## What `nch activities` is asked to do, as a value that cannot say what makes no sense.
##
## An **action** (show them, delete them, name them again) on a **scope** (the selection, every activity, or those that match
## **filters**).  The command line is parsed into one (`criteria.parseArgs`); the combinations the options could be given in that
## mean nothing (`--delete -v`, `--delete --select`, `--all` with a criterion, `--first` with `--last`) are refused there and
## are not representable here.
##
## Two stages of filters, two types.  A `Filter` is a criterion as it was typed: a value that may refer to `latest` or `previous`
## (an activity found when the command runs), the words another package resolves.  A
## `Resolved` filter has its values (`criteria.matchSql` takes only these, so no reference can reach the SQL).  `refersTo` and
## `withoutLatest` are each one `case` over the kind of filter with no `else`: a new criterion does not compile until every place
## handles it.  Pure.

import std/options
import ../../../core/ids
import ../../library/ui/[clockspans, units]
import ../../resource/db/sqltext
import ../../registry/subject/[sort, steps, values]
import ../tags/tag
import ./criterion
export Among, clockspans

{.push raises: [].}

type
  Listed* = object
    ## `--names`: the values given, and perhaps the one of another activity.
    values*: seq[string]
    refers*: Option[Referent]
    none*: bool ## `none` was given: an activity with no value (it is not a text to find)

  PlaceKind* = enum
    plPoint
    plPlace
    plReferent

  Place* = object ## `--from`, `--near`: where.
    case kind*: PlaceKind
    of plPoint:
      lat*, lon*: float
    of plPlace:
      name*: string
        ## the place it means, chosen when the search is made (the first that it finds something near: names/places.nim)
    of plReferent:
      refers*: Referent ## where that activity started

  Clock* = enum
    ## The zone `--starts` reads times in: the computer's, as SQLite reads it (`'localtime'`, the same as `times.local()`).
    ckUtc ## the computer's zone is UTC (as the tests say)
    ckLocal

  Gps* = enum
    gpsWith ## --gps: only activities with at least one position
    gpsWithout ## --no-gps: only those without any

  FilterKind* = enum
    ftNames
    ftStarts
    ftPaths
    ftTags
    ftContributed
    ftValue
    ftGps
    ftDuplicates
    ftFrom
    ftNear

  Filter* = object ## One criterion, as given.
    case kind*: FilterKind
    of ftNames:
      listed*: Listed
    of ftStarts:
      spans*: seq[ClockSpan]
        ## --starts: of each kind, any ("or"); the two kinds both ("and")
      clock*: Clock
    of ftPaths:
      paths*: seq[string]
        ## text found in a path the file was imported from (or in its name)
    of ftTags:
      patterns*: seq[TagPattern] ## --tags: the activity has a tag matching each ("and")
    of ftContributed:
      contributed*: Contributed
        ## an option that another package offers (`--climbs`), as given
    of ftValue:
      ranged*: ValueRange ## a value's range option (`--distance`), as given
    of ftGps:
      gps*: Gps
    of ftDuplicates:
      discard # (--duplicates: those that overlap another in time)
    of ftFrom, ftNear:
      place*: Place
      radius*: Option[Distance] ## none: each its default (`near.startKm`, `passKm`)

  ResolvedKind* = enum
    ## In the order the conditions are written in the SQL.
    rtNames
    rtStarts
    rtPaths
    rtTags
    rtCondition
    rtValue
    rtGps
    rtDuplicates
    rtFrom
    rtNear

  Resolved* = object
    ## One criterion with its values: nothing in it refers to an activity that is yet to be found.
    case kind*: ResolvedKind
    of rtNames:
      typed*: seq[string]
        ## text found in what is shown, "Place / Name", whatever its case and accents
      noName*: bool ## `none` was given: the activities with no name match too
      exact*: seq[string]
        ## the whole of what is shown (what `latest` or `previous` came to)
    of rtStarts:
      spans*: seq[ClockSpan]
      clock*: Clock
      own*: bool
        ## read each in the zone it was ridden in, where it is known (to see whether that would change the answer)
    of rtPaths:
      paths*: seq[string]
    of rtTags:
      tags*: seq[TagPattern]
    of rtCondition:
      condition*: Sql
        ## from the package that offers the criterion: true for the activities that meet it
    of rtValue:
      asked*: Asked ## the value, with its item found and its range (in its unit)
      slot*: string ## names its values uniquely in the query
    of rtGps:
      gps*: Gps
    of rtDuplicates:
      discard
    of rtFrom, rtNear:
      lat*, lon*: float
      km*: float ## the radius

  Anchor* = object
    ## What an activity that a criterion refers to (the latest, the previous) is, as far as a criterion can use it.
    id*: ActivityId ## (its values are read from it: `subject/values`)
    shown*: string ## "Place / Name", as it is shown ("" if it has neither)
    start*: Option[(float, float)]
      ## where it started (latitude, longitude); none if it has no positions

  LimitKind* = enum
    lkFirst
    lkLast

  Limit* = object
    ## `--first N`, `--last N`: only that many of those that match, from that end of the order.
    kind*: LimitKind
    count*: int ## 1 or more
    order*: Sorting ## `--sort`, else the default

  ActionKind* = enum
    akList ## show them
    akDelete ## delete them (and everything made from them)
    akRetire ## keep them, out of sight (`importer/retired.nim`)
    akUnretire ## show them again
    akDistinct ## mark those that overlap as not duplicates

  Action* = object
    case kind*: ActionKind
    of akList:
      verbose*: bool ## -v: show more of each activity
      select*: bool
        ## --select: what is listed replaces the selection (the usage's steps)
    of akDelete, akRetire, akUnretire, akDistinct:
      discard ## (they show nothing: no `-v`, no `--select`)

  ScopeKind* = enum
    scSelection ## no criteria and no `--all`: the selection kept in the database
    scAll ## --all: every activity (not just the selection)
    scMatching ## those that meet the filters

  Scope* = object
    case kind*: ScopeKind
    of scSelection:
      discard
    of scAll:
      allLimit*: Option[Limit] ## `--all --first 3`
    of scMatching:
      filters*: seq[Filter]
        ## each kind at most once, except the contributed ones; not empty unless there is a limit
      invert*: bool
        ## --invert: the activities that do NOT meet the filters (before the limit); there is a filter to invert
      among*: Among ## --within: only the selection is searched
      also*: bool ## --also: the selection is added to what is found
      retired*: bool ## --retired: the retired activities are searched (and only they)
      limit*: Option[Limit]

  Request* = object
    action*: Action
    scope*: Scope
    order*: Option[Sorting]
      ## `--sort`; none: the selection's own order when it is listed, else the default

func limitOf*(s: Scope): Option[Limit] =
  ## The limit of the scope, if it has one (the selection has none).
  case s.kind
  of scSelection:
    none(Limit)
  of scAll:
    s.allLimit
  of scMatching:
    s.limit

func searches*(s: Scope): bool =
  ## Whether the activities are searched for among all of them (not the selection kept).
  s.kind != scSelection

func filtersOf*(s: Scope): seq[Filter] =
  ## The filters of a scope that has them (none for the others).
  case s.kind
  of scMatching:
    s.filters
  of scSelection, scAll:
    @[]

func amongOf*(s: Scope): Among =
  ## Where the scope's search looks (the selection is the selection, and `--all` every activity).
  case s.kind
  of scSelection, scAll: amEvery
  of scMatching: s.among

func searchesRetired*(s: Scope): bool =
  ## Whether the retired activities are searched (`--retired`), not the others.
  s.kind == scMatching and s.retired

func inverts*(s: Scope): bool =
  ## Whether the activities that do NOT meet the filters are meant.
  s.kind == scMatching and s.invert

func refersTo*(f: Filter, r: Referent): bool =
  ## Whether the criterion is measured against the activity `r` stands for.
  case f.kind
  of ftNames:
    f.listed.refers == some(r)
  of ftValue:
    f.ranged.spread.byReference and f.ranged.spread.refers == r
  of ftFrom, ftNear:
    f.place.kind == plReferent and f.place.refers == r
  of ftStarts, ftPaths, ftTags, ftContributed, ftGps, ftDuplicates:
    false

func usesLatest*(filters: seq[Filter]): bool =
  ## Whether a criterion refers to "latest".
  for f in filters:
    if f.refersTo(rfLatest):
      return true

func usesPrevious*(filters: seq[Filter]): bool =
  ## Whether a criterion refers to "previous".
  for f in filters:
    if f.refersTo(rfPrevious):
      return true

func withoutLatest*(f: Filter): Option[Filter] =
  ## The criterion without what refers to `latest` (none if that was all of it): the activities that meet what is left are
  ## those among which "latest" is found.
  case f.kind
  of ftNames:
    if f.listed.refers == some(rfLatest):
      if f.listed.values.len == 0 and not f.listed.none:
        none(Filter)
      else:
        var rest = f
        rest.listed.refers = none(Referent)
        some(rest)
    else:
      some(f)
  of ftValue:
    if f.refersTo(rfLatest):
      none(Filter)
    else:
      some(f)
  of ftFrom, ftNear:
    if f.refersTo(rfLatest):
      none(Filter)
    else:
      some(f)
  of ftStarts, ftPaths, ftTags, ftContributed, ftGps, ftDuplicates:
    some(f)

func tablesRead*(r: Request, values: seq[Value]): seq[string] =
  ## The tables that the values the request filters, sorts or lists by, and the criteria of other packages, read.
  var used: seq[string]
  for f in r.scope.filtersOf:
    if f.kind == ftValue:
      used.add f.ranged.value.name
    elif f.kind == ftContributed:
      result.add f.contributed.tables
  var orders: seq[Sorting]
  if r.order.isSome:
    orders.add r.order.get
  let limit = r.scope.limitOf
  if limit.isSome:
    orders.add limit.get.order
  for order in orders:
    for k in order:
      used.add k.key.name
  if r.action.kind == akList:
    for v in values:
      if v.shown:
        used.add v.name
  result.add tablesOf(values, used)
