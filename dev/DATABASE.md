# The database

One SQLite file with SpatiaLite (`nch db` says where it is).  Its schema is made of **fragments**, SQL files that each
package keeps for its own tables; the `db` package applies them and checks every statement against the package that
runs it.  How a package is made is in `dev/PACKAGES.md`; this file is the rules of the schema.

## Fragments

* A fragment is a file `NNN-description.sql` in the directory of the package that owns its tables, listed in that
  package's `package.nim` (`fragments: @[fragment("001-schema.sql")]`).  It is read when the program is compiled, so it
  is inside `nch`.  It is recorded by its package's name, `climbs/001-schema.sql`, so a database stays valid when a
  package moves between pgkinds.
* **The order**: `db/001-schema.sql` (SpatiaLite's metadata) first, always; then the packages in dependency order, each
  package's fragments in the order it lists them.
* **Opening a database applies the fragments it has not had**, each in a transaction, and records each in the table
  `fragment` (`name`, `applied_epoch`, `sha256`).  The checksum is of the fragment's whole text, comments included, and
  of the version of the data its seed puts in (`withSeed`).
* **A database that cannot be brought up to date is refused**, and the message says to run `nch db --delete` and import
  again:
  * it has a fragment this build does not ("from a newer version of nch");
  * it has a fragment whose checksum is not this build's ("made by a different version of nch").
* An old database gets the fragments added since in the same order as a new one, so a later fragment of a low package
  is applied after the fragments of the packages that depend on it.  **A test builds the schema in several valid
  orders**, and from a database made before a package's later fragments, **and compares** the tables, columns, indexes
  and foreign keys (`tests/resource/db/test_orders.nim`).

## The rules of a fragment

* **After the first release, never edit a fragment that any database has had, and never delete one**: add a numbered
  file (`alter table`, `update`).  This holds for comments too: they are in the checksum.  Until then, squash instead
  (below).  SQLite cannot drop a column that has a foreign key
  or an index without rebuilding the table.
* **Plain DDL**: the registry reads `create [virtual] table NAME` and `alter table … rename to` from the text, to know
  who owns what (below).  Data is put in from Nim, by the fragment's seed; a seed's data has a version (a hash), which is
  part of the checksum, so changed data is a changed fragment.
* **A fragment touches only its own package's tables** (the authorizer checks it while the fragment runs), and a
  `references` names only tables of the package or of its `depends` (the build checks).
* **Table names are unique across all packages** (the build says which two packages make the same one).
* **Every table is `strict`** (a test checks).  A column says its unit (`distance_m`, `start_epoch`, `values_f64`).
* **A geometry column** is declared `blob` and registered with `RecoverGeometryColumn(table, column, 4326, 'POINT',
  'XY')`, because SpatiaLite's `AddGeometryColumn` does not work on a strict table.
* New files are made with `auto_vacuum = incremental`; `reclaim()` gives the space back after a big delete.

## Data worked out from the activities

Fragments hold the structure, and the tables for imported data and data given by hand.  What is worked out from the
activities (the terrain heights, the ascent, the climbs, the names of rides, the impulses) is kept in tables too, with a
table that says which activities have been done (`climbs_done`), and is brought up to date by the tasks of
`upkeep/tasks`: what changes the activities runs them, and what reads their work asks for it first.  **That work has no
version**: when the way it is worked out changes, the database is rebuilt.

## Squashing

Until the first release only the author has a database, so a change to the schema is made in the package's
`001-schema.sql` itself (and any later fragments are merged into it), and the database is rebuilt (`~/reboot.sh`, or `nch
db --delete` then import again; the cache survives).  Once anyone else has a database, never squash again: add
fragments, as the rules above say.

* Before deleting the old fragments, compare the schema they make with the squashed one (every table, column, index and
  foreign key, from a fresh database each way).
* What was given by hand (the users and their FTHR, the impulses, the models, the landmarks, tags, names, what is retired) is not in the
  FIT files: it is kept beside the database as the commands that give it (`resource/db/given.nim`), and an import runs them.
  **A command that changes such a thing changes its line there.**  A rebuild loses only the saved selections.

## Who owns a table

**The package whose fragment makes a table owns it**; nothing is listed in `package.nim`.

* The registry scans the fragments when the program is compiled (`core/ownership.nim`).  A test applies the fragments
  package by package, in dependency order, and compares `sqlite_master` after each with what the scan says, so what a
  scan cannot see (SpatiaLite making `idx_activity_all_start_point` when a function is called) fails it
  (`tests/core/test_ownership.nim`).
* An index belongs to the owner of its table; a SpatiaLite spatial index (`idx_<table>_<column>` and its parts) to the
  owner of `<table>`.  A table that no fragment makes (`fragment`, which `db` makes before any fragment runs, and
  SpatiaLite's and SQLite's own tables) has no owner.
* A view is owned as a table is, and reads only its own package's tables (the registry refuses one that reads
  another's).  SQLite tells the authorizer of a read of a view's columns by the view's name, and passes what is read
  through it as a view's doing (not checked again); but a `count(*)` through a view is told as a read of the table
  under it.  With one owner for both, the answer is the same either way.

## Who may touch a table: dependencies are grants

SQLite has no users or `GRANT`, but it has an authorizer (`sqlite3_set_authorizer`): a function of ours that SQLite asks
about every table and column a statement touches, with the action, as the statement is prepared.  It is used as
Postgres's roles would be:

| Postgres | here |
|---|---|
| a role for each package | an access profile for each package (`allAccess`, made by the registry) |
| `GRANT SELECT` on the tables of dependencies | a package may **read** its own tables, those of its `depends`, and `db`'s |
| only the owner writes | a package may **write** only its own tables |
| connect as the role | one shared connection: `query`, `scalar`, `execute`, `prepareStmt` and `execScript` know the file they are called from (when the program is compiled: the nearest directory above it with a `package.nim`), and so the package |
| the server refuses | a `StoreError` naming the package, the table and the statement |

So declaring a dependency *is* the grant, and a join across packages is a dependency like an import.  The columns of a
table are its API to every package that reads it.  A table with no owner may be read and written by any package.

* **A statement is checked as the package whose file runs it**, not the one that built it: a query that joins another
  package's tables must be run by a package that may read them.  An `Sql` records the packages that wrote its pieces:
  a read is allowed if any of them may make it (an activity criterion that another package offers), a write only if
  the package running it may.
* **Cascades** are reported by SQLite too: what a cascade does to the tables that refer, directly or not, to a table the
  statement writes is the schema's doing, and allowed.  So `delete from user` reaches everything, as the schema means.
* **Triggers**: what a trigger does is not checked; making one is allowed on any table the package may read.
* **The one piece of state** is a thread variable holding the package for the length of a `prepare` (the authorizer gets
  nothing from SQLite but the connection), cleared after each.  A `prepare` that SQLite repeats by itself (the schema
  changed under a statement) is not checked again.  Code outside the packages (`core`, the tests, the tools) is not
  checked.
* The check costs nothing per row: it runs when a statement is prepared.  There is one connection because an import
  writes several packages' tables in one transaction (separate files could not make that atomic, and foreign keys do not
  span files).
* It catches mistakes; it is not a security boundary (a package is code compiled into the program).

The rule is `core/access.nim` (pure), made from the owners, the `depends` and the foreign keys (`accessOf`,
`core/registry.nim`); `pkg/resource/db/access.nim` is the authorizer.  The tests run commands in-process, so the whole
suite exercises it.
