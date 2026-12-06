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
  pgkLibrary: ("library", "code with no tables, no command and no state of its own"),
  pgkResource: (
    "resource",
    "owns one place outside the data: the database file, the cache, the log, the network, the server",
  ),
  pgkFormat:
    ("format", "knows a file's layout, and reads it into the program's own terms"),
  pgkSpine: (
    "spine",
    "owns what everything else refers to: the user, the activity and its raw data, the selection; runs the import",
  ),
  pgkReference:
    ("reference", "tables not made from rides: loaded or made by hand, and looked up"),
  pgkRegistry:
    ("registry", "holds an open list that the views and the activity packages share"),
  pgkActivity: (
    "activity",
    "owns an aspect of an activity in its own tables (its readings, its altitude, its tags, its efforts, its impulse), or manages activities or a type of its own with a plural command; may write at import, and presents to the views (the activity itself is the spine's)",
  ),
  pgkView:
    ("view", "draws a subject from what is contributed, knowing no activity package"),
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

func pgKindNamed*(name: string): Option[PgKind] =
  ## The pgkind called `name` (as its directory is), if there is one.
  for k in PgKind:
    if pgKinds[k].name == name:
      return some(k)
