# Packages

The design of packages, agreed in discussion on 2026-11-09 and built the same day: `core`, the generated registry,
the import checker, inferred table ownership, every module a package.  Revised by the second review (2026-11-09, built
2026-11-10): there is no layer of command packages (commands live in the package that owns what they manage, and a cycle
becomes an extension point); the `user` table is `user`'s; an `Sql` records the packages that wrote it.  This file
has the rules in full, and the reasons; CLAUDE.md points here.

## What a package is, and what it is not

Nim has **modules** (one `.nim` file) and nothing larger.  A directory means nothing to the language; "package" in
Nim means a nimble package (a whole project), which is not what is meant here; nothing in Nim stops a module
importing any other, and the only visibility is the `*` on a name.  So a *package* in this project is our own
concept, made of three things:

1. a **directory** that holds the files (the only grouping Nim's file system gives);
2. a **declaration**, `package.nim`, an ordinary Nim value that says what the package needs and what it provides;
3. a **check**, because the language will not: the build reads the declarations and the code and fails when the
   rules below are broken.

The aim: packages declare their dependencies; the build enforces a DAG; a package sees a database that already has
the tables of everything it depends on and calls its dependencies' code directly; a third party adds a package by
dropping a directory in and rebuilding (source drop-in, as Caddy does).

Rejected: loading shared libraries at run time (Nim has no stable ABI, and a rebuild is needed anyway); packages as
separate programs (slower, and no function calls between them).

**Not a sandbox.**  A package is source compiled into the program, with the whole process and the database file at
its disposal.  The checks catch mistakes; they do not contain a hostile package.  Installing a package is trusting it.

## Layout and rules

```
src/nimchoo/
  core/                      the framework (not a package; has no package.nim)
  pkg/
    library/                 a pgkind: the directory of the packages of that kind (2026-12-06)
      fold/                  a package, called "fold"
        package.nim
        fold.nim             implementation files: internal, whatever they are called
    resource/
      db/
        package.nim
        001-schema.sql
        store.nim
    activity/
      climbs/  (package.nim, 001-schema.sql, detect.nim, ...)
```

1. **A package is a directory that contains `package.nim`, directly under the directory of its pgkind**
   (`pkg/<pgkind>/<name>/`; the registry generator refuses one anywhere else, and says where to put it).  Its **name is
   the name of its directory** (not the path), and it is unique among all packages (compared as Nim compares names:
   ignoring underscores and case except that of the first letter).  The pgkind directories hold nothing but packages.
2. **No nesting**: a package directory contains no other `package.nim` anywhere below it.  It may have
   implementation subdirectories.  A pgkind directory holds no code.
3. **A package may contain** SQL files (`NNN-description.sql`) and implementation files.
4. **Imports** (checked by a test, which reads every `import` line): a file imports only from its own package, from
   `core`, from standard libraries and third-party libraries, and from the files of packages listed in its
   package's `depends`.  Any file of a dependency may be imported: the language cannot hide the others, so the
   rule does not pretend to.  A test file may import the internals of the package it tests.  `core` imports no
   package.
5. **Fragments** are recorded as `<package name>/NNN-description.sql`, as they are now (`climbs/001-schema.sql`), so
   the database of the author is valid when the packages move.  **Never edit a fragment that any database has had**:
   add a numbered file (the rules of the schema are in `dev/DATABASE.md`).
6. **Table names are unique across all packages**, and the build says which two packages both make one.
7. **Commands are in their packages**: a package may provide a command, in its `command.nim`, declared in `commands:`
   of its `package.nim` with a `commandName` constant.  Only a `package.nim` imports a package's `command.nim`.  **No
   command hides a cycle**: when a command would need a package above its own, that package defines an extension point
   and the higher one contributes.
8. **Per-second data** are stored per activity, as arrays, never changed once written; other data refer to them by
   time, never by index.
9. **Adding a package**: the directory, its `package.nim` (the `##` documentation, then `depends`), the files and
   tests; `nimble registry`; its fragments in `fragments:` (the package must depend on the packages whose tables they
   refer to: the build checks); a command in `commands:` with a `commandName` constant.

### package.nim

An ordinary Nim value; the name is not in it (the directory gives it).

```nim
const package* = Package(
  depends: @["sectors", "importer", "names"],
  fragments: @[fragment("001-schema.sql")],
  commands: @[climbsCommand],
  contributes: contributions,       # a proc returning what it offers to extension points; see below
)
```

(Built: `depends`, `fragments` and `commands` (a `CommandDecl`: name, summary, `run`; the registry's `commands` is what
`nch` dispatches on and prints in its usage).  `contributes` (built 2026-11-09 with the first extension point, import steps) is a proc, because the values are made at run time and `package` is a constant.  `fragments` (built 2026-11-09): the DDL files of a package, `fragment("001-schema.sql")` (read next to
`package.nim` when the program is compiled), in the order they are applied; the registry's `allFragments` joins them.  The type is in `core/manifest.nim`; it is not called `package.nim`, because a `package.nim` is what makes a directory a package.)

The registry (below) reads it.  A package's own documentation is the `##` comment at its top ("The packages, as
built").

### The registry

Generated from the package directories and sorted into dependency order (`nimble registry` runs `tools/genregistry.nim`
and writes `src/nimchoo/registry.nim`; the other nimble tasks run it first).  It fails the build on a cycle, a missing
dependency, a duplicate package name or a duplicate command name.  A compile-time scan of directories would not notice
a *new* directory, because Nim does not recompile a module whose files have not changed, hence the generator.  The
generated file **is checked in** (decided 2026-11-09), with a test that makes it again and fails if it differs, so plain
`nim c` works on a fresh clone and a stale registry cannot go unnoticed.  It replaced the dispatcher's table of
commands and the usage list; It also holds `allFragments`, `allAccess` and `extensions` (what the packages contribute to each other).  `modules.nim` is gone.

## Pgkinds and ptkinds (2026-12-06)

What a package is, and what an extension point is for, each a word of its own because "kind" alone already means too
much (a channel's, a warning's, a segment's).  The names and one-line descriptions are written once, in
`core/kinds.nim`; `nch packages` shows a package's pgkind (`--kind PGKIND` keeps one) and `nch packages --points` the
points under their ptkinds.

**pgkind**, a package's kind, is the directory it sits in, the lowest first:

| pgkind | what it is | packages (2026-12-06) |
|---|---|---|
| **library** | code with no tables, no command and no state of its own | `args`, `fold`, `geo`, `readings`, `ride`, `ui`, `zip`, ... |
| **resource** | owns one place outside the data: the database file, the cache, the log, the network, the server | `db`, `cache`, `log`, `download`, `bundle`, `themes`, `web` |
| **format** | knows a file's layout, and reads it into the program's own terms | `fit` |
| **spine** | owns what everything else refers to: the user, the activity and its raw data, the selection; runs the import | `user`, `importer`, `series`, `selection` |
| **reference** | tables not made from rides: loaded or made by hand, and looked up | `names` |
| **registry** | holds an open list that the views and the activity packages share | `subject`, `upkeep` |
| **activity** | owns an aspect of an activity in its own tables, or manages activities or a type of its own with a plural command; may write at import, and presents to the views | `activities`, `altitude`, `climbs`, `ff`, `segments`, `tags` |
| **view** | draws a subject from what is contributed, knowing no activity package | `calendar`, `map`, `plot`, `summary` |

* **The owner of a table writes it (the access model) and presents it.**  That is why an activity package both writes
  at import and contributes frames and sections: one principle, not two roles.  The activity itself is the spine's
  (`importer` owns `activity`); the activity packages hang off it.
* **`user` is context**: who a command is for.  Any package above the libraries may read it (the views and `web` do).
* **The rules that bite are on the low pgkinds**: a library uses only libraries; a resource uses no data; a view uses
  only libraries, resources and the registries (`subject`), and `user`.  The others may use what they need (an activity
  package uses the views whose points it contributes to), and the graph stays a DAG, as the registry checks.  The rules
  are written once, `core/kinds.pgUses` (with `contextPackage`, `user`), and the imports test checks every declared
  dependency against them (2026-12-06; `near`'s spatial SQL moved to `db` and `editable` stopped naming `subject` first).
* **The directory is a claim, checked** (`tests/core/test_inventory.nim`): a library has no tables, commands or
  points; a view defines presentation points and owns no tables; an activity package owns tables or has a command.

**ptkind**, an extension point's kind, is declared with the point (`pointDecl(point, ptkPresentation, summary)`):

| ptkind | what it is | defined by (mostly) |
|---|---|---|
| **presentation** | data pushed up to a view, which draws it without knowing who made it | views |
| **pipeline** | work done by other packages while the import writes | the spine |
| **variant** | an open list, which the package that defines it goes through without knowing its members | registry, resources, activity packages |
| **reach-up** | a command low down needs something of a package above it: exists only because no command may hide a cycle | low plural commands |

A point's ptkind mostly follows from its definer's pgkind, but not always (`user/has` is the spine's and a reach-up),
so it is declared.  The reach-ups are the exceptions: three on 2026-12-06 (`activities/criteria`, `names/rides`,
`user/has`), each a candidate to remove (plan, 4b).

## Layers: libraries below, commands above

Most of the cycles in the code come from a library and its *command* living in one directory.  So a package is
either a **library** (tables and functions) or a **command** package (the command, built on libraries); a library
never depends on a command package.  The cycles there were (all four broken on 2026-11-09):

| Cycle now | Cause | Resolved by |
|---|---|---|
| `cli` ↔ `ui` | `ui/logfile` needs `cli/catalog` (the list of commands) | **done (2026-11-09)**: the log (`Log`, `Level`, `LogEvent`) is `core/logfile.nim` and takes the command as a string; `ui` no longer imports `cli` |
| `fit` ↔ `profile` ↔ `xlsx` ↔ `zipbytes` | `profile` is part of `fit`; `zipbytes` needs `fit/bytes`, a general byte reader | **done (2026-11-09)**: `profile` is in the package `fit` (`default`, `load`, `model` keep their names); `bytes`, `zip`, `xlsx`, `bundle`, `cache`, `download` are packages below it; `fit/command.nim` stays in `src/nimchoo/fit/` until `fitcmd` |
| `db` ↔ `user` | `nch db` (in `db/`) uses the delete countdown (`user/wipe`) | **done**: `confirm` is a package; `dbcmd` is a command package |
| `climbs` ↔ `importer` ↔ `landmark` ↔ `names` | `landmark`'s command uses `climbs/report` and `names`; the importer's command names activities | **done**: libraries below, commands above; and `landmark` turned out to be part of `names` (see Decisions) |

(The list of the imports that made the cycles is in the git history of this file, at the commit before this one.  They
were found with a script that reads every `import`; SQL reads are not imports.)

## Extension points

Where a *low* package must call code that it cannot know at run time.  **One is built** (2026-11-09):

* **import steps** (`importer/steps.nim`: `importStepPoint`): work for each activity as it is written; `series` contributes.

How it works (`core/extension.nim`, all in memory; nothing to do with the database):

```nim
# importer/steps.nim: the package that defines the point owns its type
const importStepPoint* = ExtensionPoint[ImportStep](name: "importer/steps")

# series/package.nim
proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[contribute(importStepPoint, seriesStep)]
const package* = Package(depends: @["db", "importer", "readings"], contributes: contributions)
```

* `core` knows no domain type.  A `Contribution` holds its value type-erased (a boxed `T` under a common base); `get(point)`
  gives the typed list back, in dependency order (the one order of every point: a point that relies on it says so).  The point is named by a constant, so a typo is a
  compile error; the constant's name ends in `Point`, and every call to `contribute` names it (a test checks), so a grep
  for it finds every contribution; `contribute` records where it is called and what it is given, for `nch packages
  --point POINT` (2026-12-06).  Two points that share a name but not a type are refused when the registry is made
  (`collectExtensions`; tested).
* The generated registry holds `extensions`, made when `nch` starts.  A command package cannot import the registry
  (the registry imports its `package.nim`), so `nch.nim` copies it into `Globals.extensions` and a command reads
  `g.extensions.get(importStepPoint)`.  Libraries get the list as an argument (`ImportOptions.steps`): no global.
* A test that builds a `Globals` gets no steps unless it passes them (`@[seriesStep]`).

**Deferred, until something needs them** (decided 2026-11-09):

* **on-demand activity work** ("each activity not yet done by version N of my method"): two cases exist (`climbs/work`,
  per activity; the impulses, per user, model and hour) and they differ in shape.  Commands call the library that owns
  the work directly.  A point pays when some command must trigger work from a package it cannot depend on (`activities
  --import` pre-computing, an `nch update`).
* name sources, deletion lines, sector naming: solved by layering (the command package depends on the libraries it
  joins).  A new point is added only when a second real case exists.

## The database

### Ownership is inferred

The package that makes a table owns it; nothing is listed in `package.nim`.

* (Built: `core/ownership.nim`, `tableOwners`/`ownerOf`, and `tests/core/test_ownership.nim` on today's modules, each module standing in for a package.)  At compile time the registry scans the package's fragments for `create [virtual] table NAME` and
  `alter table … rename to` (fragments are plain DDL by rule).
* A test checks it exactly with SQLite: apply the fragments package by package, in dependency order, and diff
  `sqlite_master` after each.  Anything that a text scan cannot see (SpatiaLite makes `idx_activity_start` when a
  function is called) shows up there, and a disagreement fails the test.
* An index belongs to the owner of its table; a SpatiaLite `idx_<table>_<column>` table belongs to the owner of
  `<table>`; SpatiaLite's own metadata tables and the `fragment` and `user` tables belong to `core`.

### The access model: dependencies are grants

SQLite has no users or `GRANT`.  It has `sqlite3_set_authorizer`: SQLite calls a function of ours for every table
and column a statement touches, as the statement is prepared, with the action (read, insert, update, delete); the
function answers allow or deny.  Used as the Postgres model would be:

| Postgres | here |
|---|---|
| a role for each package | an access profile for each package |
| `GRANT SELECT` on the tables of dependencies | may **read** tables owned by itself, by its `depends`, and by `core` |
| only the owner writes | may **write** only tables it owns |
| connect as the role | one shared connection; `query`, `scalar`, `execute`, `prepareStmt` and `execScript` know the file they are called from (worked out when the program is compiled: the nearest directory above it with a `package.nim`), hence the package, and say so when the statement is prepared |
| the server refuses | a `StoreError` that names the package, the table and the statement |

So declaring a dependency *is* the grant, and a join across packages is now a dependency like an import.  What
remains true: the columns of a table are the API to everyone who reads it; changing them means touching the
readers.  They are now visible, acyclic and few, and the typed readers and the tests find a broken one.

**Built (2026-11-09)**: the rule is `core/access.nim` (pure; `refusal`), made from the owners (`core/ownership.nim`), the
`depends` and the foreign keys by `accessOf` in `core/registry.nim`; `pkg/resource/db/access.nim` is SQLite's authorizer and the
file-to-package rule; the registry makes `allAccess`, which `nch.nim` puts in `Globals.access` and the tests give their
stores.  A violation is a `StoreError` naming the package, the table and the statement.  What was settled on the way:

* **The tables of `db`** (`fragment` and SpatiaLite's metadata) may be read by every package, written by `db` alone.
  The `user` table is the `user` package's (since 2026-11-10): the packages whose tables refer to it declare `user`;
  `user/users.nim` is how `nch users` changes it, and `user/session.nim` (`openSession`) finds the user a command works for.
* **Cascades are authorised by SQLite too** (the first sketch here said not): `delete from activity` reports a delete of
  every table that refers to it.  What a cascade does to the tables that refer, directly or through others, to a table the
  same statement writes (and the reading of the other parents of those tables) is the database's doing and is allowed
  (`written` in `refusal`; the foreign keys come from the fragments, `parentTables`, and a test compares them with SQLite's).
  So `delete from user` by `db` reaches everything, as the schema means it to.
* **Triggers**: what a trigger does is the database's own business (not checked); making one is allowed on any table the
  package may read (`model` has one on `user_profile`).  A fragment is checked as the package it belongs to, so it may
  change the definition of its own tables only.
* **A query is checked as the package whose file runs it, not the one that built it**: a query that joins another package's
  tables must be run by a package that may read them (`replaceSelection` takes ids, not the command's query).
* **The one piece of state**: a thread variable holds the package for the length of a `prepare` (the authorizer gets nothing
  from SQLite but the connection's pointer, and the statement helpers get nothing but the connection).  It is cleared
  after each.  Code outside the packages (`core`, tests, tools) is not checked.
* A `prepare` that SQLite repeats by itself (the schema changed under a statement) is not checked again.

Other details: SQLite's own tables and functions are allowed to all; the check costs nothing per row (it runs when a
statement is prepared); one connection stays because an import writes several packages' tables in one transaction (separate
connections or database files could not make that atomic, and foreign keys do not span files).

The stages planned (report-only first, then writes, then reads) were done in one go: a temporary report mode listed
every violation of the whole suite at once (about ten kinds, all found by running the tests), they were fixed, and the
mode was deleted.  Tests run the program in-process, so the suite exercises the rules.  This is a check for mistakes,
not a security boundary (see above).

**Later, not now:** stable views.  An owner would publish a view over a table and dependents would read only the
view, so the owner could change the table.  The authorizer can allow "the base table, through a view of the same
package".  Spatial queries name the base table and could not use it.  Wanted only if a schema change starts to hurt.

### Fragments with packages

Each package's fragments are numbered files, applied once each (the `db` package's documentation).  Besides:

* a fragment touches only its own package's tables (the authorizer checks it while the fragment runs);
* a new database applies fragments in dependency order; an old one gets later fragments of an early package after
  the fragments of the packages that depend on it.  **A test builds the database in several valid orders and
  compares the schemas** (tables, columns, indexes, foreign keys): this automates the comparison the `db` package
  asks for by hand before a squash;
* a database with fragments from a package this build lacks is refused, naming the package;
* fragments are for imported and hand-entered data; derived data uses the version of its on-demand work.

## Tests

`tests/` mirrors the packages (`tests/<pgkind>/<package>/test_*.nim`; `tests/core/` mirrors `core/`).  **When a
package moves, its tests move with it, in the same commit**, and `tests/all.nim` is updated.  Tests never touch the network or the
real cache.  A package's tests may import its internals.  Running only the tests of one package and of those that
depend on it becomes possible (the DAG says which) and is worth a nimble task: the suite is 45 seconds.

## Third parties

A contributor puts each package in the directory of its pgkind, like any other (`pkg/activity/fred/`), so it needs a
unique name (the build says when it is not).  A package's tables must be unique too.  The package list is
whatever the registry finds; nothing else needs editing.

## How it was built (2026-11-09)

In this order:

1. **Inventory** of packages and layers (settled with the author; the decisions are below).
2. **`core` and the registry**: `Package`, `CommandDecl`, the generated registry, the import checker
   (`tests/core/test_imports.nim`), table ownership inferred from the fragments and checked against SQLite
   (`core/ownership.nim`, `tests/core/test_ownership.nim`).
3. **The leaf libraries** moved into `packages/` (`util/`, `text/`, `geo`, ...).
4. **The four cycles broken** (libraries below, commands above), `ui`, `db`, `fit` (with `profile`), `names` (with
   `landmark`), `importer`, `climbs`, `selection` and the rest made packages; **every command is a package**
   (`packages/commands/*cmd`), and `nch.nim` dispatches on the registry; the `Command` enum and `cli/catalog` are gone.

5. **The extension points**: the mechanism and the import steps; on-demand work and criteria are
   deferred (see "Extension points").
6. **The access model** (see "The access model").  It made the owners do their own writes: the
   selection is written by `selection` (`replaceSelection`), deleting activities moved from the package `delete` (which is
   gone) into `importer` (`remove.nim`), the `user` table and `user_profile` are written by `user` (`users.nim`, `profile.nim`)
   (`profile.nim`).
7. **The fragments**: they come from the registry (`Package.fragments`, in dependency order; the build refuses a
   fragment in the wrong package and a `references` to a package not in `depends`), `modules.nim` and the `ddl.nim` files are
   gone, and `tests/resource/db/test_orders.nim` builds the schema in other valid orders and from a database made before a
   package's later fragments, and compares.

The second round (2026-11-10) built the rest: the commands went into their packages (there is no
`commands/` group and no `cmd` suffix), `user` owns the `user` table (`Session`, `openSession`), `db_connector` is imported by
`db` only, an `Sql` records the packages that wrote its pieces, and the extension points that break the cycles were made
(after import, what a user has, pages the server may run, activity criteria).  `nch packages` shows the result, and each
package documents itself.

## The packages, as built

**What each package is for, what it owns and its rules are in the `##` comment at the top of its `package.nim`**, which is
its page on the documentation site (`nimble docs`; the front page lists them all), and which `nch packages NAME` prints.
What it depends on is in its `package.nim` and what tables it owns is in its SQL, not repeated here, so that they cannot
differ; `nch packages`, `--points`, `--point POINT` and `--graph` show them, and `nch db` the tables.  `core/` is not a package: `errors`, `ids`, the
`Package`, `CommandDecl` and `Fragment` types, `Globals` and the exit codes, the log, table ownership, the dependency order
and the inventory.

## Decisions (the author, 2026-11-09)

* **Command packages ended in `cmd`** (until 2026-11-10) (the nch command name is in `package.nim`), since a library and its command had the
  same name; and **a command is associated with one package**.
* **`core` holds `Globals`, the log and the exit codes** (G1, L1, S1 in the discussion): pluggable logs are not needed
  (the point of the packages is to extend with FIT-related functionality, not to support another platform); the
  import steps left `Globals` and came back as `Globals.extensions` (the extension point).  Commands name themselves with a
  string (`commandName`), not an enum, because they cannot import the registry.
* **`db`, not `store`**: the base fragment is recorded as `db/001-schema.sql`, and a package's fragments are named after
  its directory.
* **`landmark` is part of `names`.**  Landmarks are the author's own names for places and come before GeoNames when
  something is named, so `names` read the `landmark` table, while `landmark/suggest` read `names`' `feature` table by
  SQL: a cycle the imports did not show.  `names` is the fundamental package.  An extension point for "name sources"
  was considered and rejected until a second kind of own name exists.  The helper `columns` was a second accidental
  edge (`landmark/command` took it from `climbs/report`) and is `pkg/library/ui/columns.nim`.
* **The selection** is two things: the stored selection (a table, the address bits, the content key; package
  `selection`, which `climbs` and `map` use) and the search language of `nch activities` (`criteria`,
  `ranges`, which live with the command).  They were one package, and the pair made a loop: `climbs` reads the stored
  selection, and `--climbs` reads `effort`.  `activities` no longer depends on `climbs`: `--climbs` is a criterion that `climbs` offers through the point `activities/criteria` (2026-11-10).
* `zip` and `xlsx` are small utility packages (`xlsx` has one user, `fit`'s profile; merging them is possible).
* The calendar became the package `calendar` (2026-11-10), which uses the rows of `activities`.

**Lessons.**  Separating a command from its library can hide a cycle: look at what the command *needs* from other
packages and at what a library reads *by SQL*, not only at imports.  The import checker cannot see SQL; a text scan of
the SQL strings against `depends` can (it found three undeclared dependencies and one real loop), and step 6 makes the
check exact.  A name that is a module and a constant at once clashes in Nim (style insensitivity): `commandname` and
`commandName`.  Embedded files read with `staticRead` and a relative path (`NOTICE`, `data/Profile.xlsx`) break when
a package moves; `version` walks up to `nimchoo.nimble` instead.
