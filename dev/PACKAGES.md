# Packages

nimchoo is a set of packages, so that it can be extended by adding a package without editing the others.  This file is
the design and its rules in full; CLAUDE.md points here.  The rules of the database schema (fragments, ownership,
access) are in `dev/DATABASE.md`.  The program describes its own packages: `nch packages` (`--points`, `--point POINT`,
`PACKAGE --graph`).

## What a package is, and what it is not

Nim has **modules** (one `.nim` file) and nothing larger.  A directory means nothing to the language; "package" in Nim
means a nimble package (a whole project), which is not what is meant here; nothing in Nim stops a module importing any
other, and the only visibility is the `*` on a name.  So a *package* here is our own concept, made of three things:

1. a **directory** that holds the files (the only grouping the file system gives);
2. a **declaration**, `package.nim`, an ordinary Nim value that says what the package needs and what it provides;
3. a **check**, because the language will not: the build and the tests read the declarations and the code and fail
   when the rules below are broken.

The aim: packages declare their dependencies; the build enforces a DAG; a package sees a database that already has the
tables of everything it depends on and calls its dependencies' code directly; a third party adds a package by dropping a
directory in and rebuilding (a source drop-in).

Rejected: loading shared libraries at run time (Nim has no stable ABI, and a rebuild is needed anyway); packages as
separate programs (slower, and no function calls between them).

**Not a sandbox.**  A package is source compiled into the program, with the whole process and the database file at its
disposal.  The checks catch mistakes; they do not contain a hostile package.  Installing a package is trusting it.

## Layout and rules

```
src/nimchoo/
  core/                      the framework (not a package; has no package.nim)
  registry.nim               generated: every package, in dependency order
  pkg/
    library/                 a pgkind: the directory of the packages of that kind
      fold/                  a package, called "fold"
        package.nim
        fold.nim             implementation files: internal, whatever they are called
    resource/
      db/
        package.nim
        001-schema.sql
        store.nim
    activity/
      climbs/  (package.nim, 001-schema.sql, command.nim, detect.nim, ...)
```

1. **A package is a directory that contains `package.nim`, directly under the directory of its pgkind**
   (`pkg/<pgkind>/<name>/`; the registry generator refuses one anywhere else, and says where to put it).  Its **name is
   the name of its directory** (not the path), and it is unique among all packages (compared as Nim compares names:
   ignoring underscores and case except that of the first letter).  The pgkind directories hold nothing but packages.
2. **No nesting**: a package directory contains no other `package.nim` anywhere below it.  It may have implementation
   subdirectories.
3. **A package may contain** SQL fragments (`NNN-description.sql`: `dev/DATABASE.md`) and implementation files.
4. **Imports** (checked by `tests/core/test_imports.nim`, which reads every `import` line): a file imports only from its
   own package, from `core`, from standard and third-party libraries, and from the files of packages listed in its
   package's `depends`, within what its pgkind may use (below).  Any file of a dependency may be imported: the language
   cannot hide the others, so the rule does not pretend to.  A test file may import the internals of the package it
   tests.  `core` imports no package.
5. **`depends` also names the packages whose tables it reads in SQL**: the import checker cannot see SQL, but the
   authorizer refuses the read (`dev/DATABASE.md`).
6. **Table names are unique across all packages**; a package writes only its own tables.  **Never edit a fragment that
   any database has had**: add a numbered file.
7. **Commands are in their packages**: a package may provide a command, in its `command.nim`, declared in `commands:` of
   its `package.nim` with a `commandName` constant.  Only a `package.nim` imports a package's `command.nim`.  **No
   command hides a cycle**: when a command would need a package above its own, that package defines an extension point
   and the higher one contributes.
8. **Per-second data** are stored per activity, as arrays, never changed once written; other data refer to them by
   time, never by index.
9. **Adding a package**: the directory, its `package.nim` (the `##` documentation, then the constant), the files and
   tests (`tests/<pgkind>/<name>/`, imported by `tests/all.nim`); `nimble registry`; its fragments in `fragments:`; a
   command in `commands:`.

### package.nim

Its `##` comment is the package's documentation: what it is for, what it owns and its rules.  The first line is a
summary of at most 100 characters (the generator refuses a longer one, or none).  It is the package's page on the
documentation site (`nimble docs`) and what `nch packages NAME` prints.  What a package depends on and what tables it
owns are not repeated there: `package` and the SQL say so, and `nch packages` shows them.

Then one constant, an ordinary Nim value; the name is not in it (the directory gives it):

```nim
proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[contribute(importStepPoint, tagsStep)]

const package* = Package(
  depends: @["args", "db", "importer", "selection", "subject", "ui", "user"],
  fragments: @[fragment("001-schema.sql")],
  commands: @[CommandDecl(name: command.commandName, summary: "...", run: command.run, args: command.args)],
  defines: @[],                     # the extension points it defines: `pointDecl(point, ptkind, summary)`
  contributes: contributions,       # what it offers to the points of packages below it
)
```

The type is `Package` in `core/manifest.nim`.  `contributes` is a proc because the values (steps with procs in them)
are made at run time, while `package` is a constant.  A fragment is read next to `package.nim` when the program is
compiled.

### The registry

`nimble registry` (`tools/genregistry.nim`, run first by the other nimble tasks) reads the package directories and
writes `src/nimchoo/registry.nim`: every package with its documentation, in dependency order, and what is made from
them (`allFragments`, `schema`, `allAccess`, `extensions`, the commands `nch` dispatches on).  It fails on a cycle, a
missing dependency, a name used twice (package or command), a contribution to a point nobody defines, and a package in
the wrong place.  A compile-time scan of directories would not notice a *new* directory (Nim does not recompile a
module whose files have not changed), hence the generator.  The generated file is **checked in**, so plain `nim c` works
on a fresh clone, and a test makes it again and fails if it differs, so a stale one cannot go unnoticed.

`core/` is not a package: the types every package shares (errors, ids, `Package`, `CommandDecl`, `Fragment`, `Globals`
and the exit codes), the log, the dependency order, table ownership and access, and extension points.

## Pgkinds and ptkinds

What a package is, and what an extension point is for, each have a word of their own, because "kind" alone already
means too much.  The names and one-line descriptions are written once, in `core/kinds.nim`; `nch packages` shows each
package's pgkind (`--kind PGKIND` keeps one) and `nch packages --points` the points under their ptkinds.

**pgkind**, a package's kind, is the directory it sits in, the lowest first:

| pgkind | what it is |
|---|---|
| **library** | code with no tables, no command and no state of its own |
| **resource** | owns one place outside the data: the database file, the cache, the log, the network, the server |
| **format** | knows a file's layout, and reads it into the program's own terms |
| **spine** | owns what everything else refers to: the user, the activity and its raw data, the selection; runs the import |
| **reference** | tables not made from rides: loaded or made by hand, and looked up |
| **registry** | holds an open list that the views and the activity packages share |
| **activity** | owns an aspect of an activity in its own tables, or manages activities or a type of its own with a plural command; may write at import, and presents to the views |
| **view** | draws a subject from what is contributed, knowing no activity package |

* **The owner of a table writes it and presents it.**  That is why an activity package both writes at import and
  contributes frames and sections: one principle, not two roles.  The activity itself is the spine's (`importer` owns
  `activity`); the activity packages hang off it.
* **`user` is context**: who a command is for.  Any package above the libraries may use it, whatever its pgkind.
* **The rules that bite are on the low pgkinds**: a library uses only libraries; a resource uses only libraries and
  resources (no data); a view uses only libraries, resources, the registries and `user`.  The others may use what they
  need (an activity package uses the views whose points it contributes to), and the graph stays a DAG, as the registry
  checks.  The rules are written once, `core/kinds.pgUses`, and the imports test checks every declared dependency
  against them.
* **The directory is a claim, checked** (`tests/core/test_inventory.nim`): a library has no tables, commands or points;
  a view defines presentation points and owns no tables; an activity package owns tables or has a command.

**ptkind**, an extension point's kind, is declared with the point (`pointDecl(point, ptkPresentation, summary)`):

| ptkind | what it is | defined by (mostly) |
|---|---|---|
| **presentation** | data pushed up to a view, which draws it without knowing who made it | views |
| **pipeline** | work done by other packages while the import writes, or kept up to date after | the spine, `upkeep` |
| **variant** | an open list, which the package that defines it goes through without knowing its members | registries, resources, activity packages |
| **reach-up** | a command low down needs something of a package above it: exists only because no command may hide a cycle | low plural commands |

A point's ptkind mostly follows from its definer's pgkind, but not always (`user/has` is the spine's and a reach-up),
so it is declared.  The reach-ups are exceptions, each a candidate to remove.

## Extension points

Where a *low* package must call code of a package above it, which it cannot import.  The package that defines a point
owns its type; the packages above contribute values of it.  All in memory (`core/extension.nim`); nothing to do with
the database.

```nim
# importer/steps.nim: the package that defines the point owns its type
const importStepPoint* = ExtensionPoint[ImportStep](name: "importer/steps")

# tags/package.nim
proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[contribute(importStepPoint, tagsStep)]
```

* `core` knows no domain type.  A `Contribution` holds its value type-erased (a boxed `T` under a common base);
  `get(point)` gives the typed list back, **in dependency order** (the one order of every point: a point that relies on
  it says so).
* The point is named by a constant, so a typo is a compile error; the constant's name ends in `Point`, and every call
  to `contribute` names it (a test checks), so a grep finds every contribution.  `contribute` records where it is
  called, for `nch packages --point POINT`.  Two points that share a name but not a type are refused when the registry
  is made.
* The registry's `extensions` are put in `Globals.extensions` when `nch` starts (`head.nim`), and a command reads
  `g.extensions.get(point)`.  A command cannot import the registry (the registry imports its `package.nim`).
  Libraries get what they need as arguments: no global.
* A test that builds a `Globals` gets no contributions unless it passes them.
* **A point is made when it is needed**: when a package must call one it cannot depend on, not in advance.

## Tests

`tests/` mirrors the packages (`tests/<pgkind>/<package>/test_*.nim`; `tests/core/` mirrors `core/`; a test checks
that every package has its directory and every directory a package).  **When a package moves, its tests move with it,
in the same commit.**  A package's tests may import its internals.

## Third parties

A contributor puts each package in the directory of its pgkind, like any other (`pkg/activity/fred/`), so it needs a
unique name, and unique table names (the build says when they are not).  The package list is whatever the registry
finds; nothing else needs editing.

## Pitfalls

* **A cycle can hide in SQL or in a command.**  Look at what a command *needs* from other packages, and at what a
  package reads *by SQL*, not only at its imports: the import checker cannot see SQL (the authorizer can).
* **A module and a constant with the same name clash** (style insensitivity): `commandname` and `commandName`.
* **`staticRead` with a relative path breaks when a package moves**: walk up to `nimchoo.nimble` instead (as `version`
  does).
