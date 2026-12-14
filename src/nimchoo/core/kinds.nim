## The kinds of things the packages are made of, each a word of its own because "kind" alone already means too much: a
## package's **pgkind** (what it is, and so which packages it may use) and an extension point's **ptkind** (what it is
## for, between the package that defines it and those that contribute).  A package's pgkind is the directory it sits in,
## `pkg/<pgkind>/<name>/`, which the registry generator reads and checks; a point's is in its declaration (`pointDecl`).
## Each kind's name and what it is are written once, here (dev/PACKAGES.md, "Pgkinds and ptkinds").

import std/options

{.push raises: [].}

type
  PgKind* = enum
    ## The kind of a package (its pgkind), the lowest first.
    pgkLibrary
    pgkResource
    pgkFormat
    pgkSpine
    pgkReference
    pgkRegistry
    pgkActivity
    pgkView

  PtKind* = enum
    ## The kind of an extension point (its ptkind).  In the order `nch packages --points` lists them: the reach-ups,
    ## the exceptions, last.
    ptkPresentation
    ptkPipeline
    ptkVariant
    ptkReachUp

const pgKinds*: array[PgKind, tuple[name, what: string]] = [
  pgkLibrary: (
    "library",
    "helpers any package may use: no tables, no command and no state of their own",
  ),
  pgkResource: (
    "resource",
    "one thing outside the program that the others go through: the database file, the cache, the log, the network, the web server",
  ),
  pgkFormat:
    ("format", "knows a file's layout, and reads it into the program's own terms"),
  pgkSpine: (
    "spine",
    "owns what everything else refers to: the user, the activity and its raw data, the selection; runs the import",
  ),
  pgkReference: (
    "reference",
    "data not from your rides, loaded or made by hand: the names of places, the countries, your landmarks",
  ),
  pgkRegistry: (
    "registry",
    "where the activity packages and the views meet: the subjects a view can show, the tasks that keep the data up to date",
  ),
  pgkActivity: (
    "activity",
    "what is known of your rides, a package each: the activities as listed, their altitude, climbs and segments, best times and places, fitness and fatigue, tags",
  ),
  pgkView: (
    "view",
    "shows a subject (a map, a plot, a calendar, a summary) from what other packages give it, knowing none of them",
  ),
] ## the name of each pgkind (the directory of its packages), and what it is

const ptKinds*: array[PtKind, tuple[name, what: string]] = [
  ptkPresentation: (
    "presentation",
    "data pushed up to a view, which draws it without knowing who made it",
  ),
  ptkPipeline: ("pipeline", "work done by other packages while the import writes"),
  ptkVariant: (
    "variant",
    "an open list, which the package that defines it goes through without knowing its members",
  ),
  ptkReachUp: (
    "reach-up",
    "a command low down needs something of a package above it: the point exists only because no command may hide a cycle",
  ),
] ## the name of each ptkind, and what it is

const contextPackage* = "user"
  ## the package that any package above the libraries may use, whatever its pgkind: who a command is for (`web` and the
  ## views read it)

const pgUses*: array[PgKind, tuple[may: set[PgKind], rule: string]] = [
  pgkLibrary: ({pgkLibrary}, "a library uses only libraries"),
  pgkResource:
    ({pgkLibrary, pgkResource}, "a resource uses no data: only libraries and resources"),
  pgkFormat: ({PgKind.low .. PgKind.high}, ""),
  pgkSpine: ({PgKind.low .. PgKind.high}, ""),
  pgkReference: ({PgKind.low .. PgKind.high}, ""),
  pgkRegistry: ({PgKind.low .. PgKind.high}, ""),
  pgkActivity: ({PgKind.low .. PgKind.high}, ""),
  pgkView: (
    {pgkLibrary, pgkResource, pgkRegistry},
    "a view uses only libraries, resources and the registries: it knows no activity, format, reference or spine package",
  ),
]
  ## the pgkinds that a package of each pgkind may use, and the rule in words; the low pgkinds' rules are the ones that
  ## bite, and among the others the registry keeps the graph a DAG (dev/PACKAGES.md, "Pgkinds and ptkinds").  Checked
  ## against every declared dependency by `tests/core/test_imports.nim`.

func ruleBroken*(user, used: PgKind, usedName: string): Option[string] =
  ## The rule that a package of pgkind `user` breaks by using `usedName`, of pgkind `used`; none if it may.
  if used in pgUses[user].may or (usedName == contextPackage and user != pgkLibrary):
    none(string)
  else:
    some(pgUses[user].rule)

func pgKindNamed*(name: string): Option[PgKind] =
  ## The pgkind called `name` (as its directory is), if there is one.
  for k in PgKind:
    if pgKinds[k].name == name:
      return some(k)
