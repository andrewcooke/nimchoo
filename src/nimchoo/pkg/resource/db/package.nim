## The database: opening it, its schema as fragments, and the statements that touch it.
##
## The rules of the schema (fragments, their checksums, squashing, who owns and who may touch a table) are in
## dev/DATABASE.md; this package keeps them.
##
## * **Fragments** (`store.nim`): opening a database applies the fragments it has not had and records them in
##   `fragment`, and refuses one it cannot bring up to date.  New files are made with `auto_vacuum = incremental`;
##   `reclaim()` gives the space back after a big delete.
## * **Statements.**  Values are bound by name (`query(db, T, "... where id = :id", id = 3)`), never put into the text;
##   a `?`  is a compile error.  A query built from pieces is an `Sql` (`sqltext`), which also records the packages
##   whose files wrote its pieces.  Rows are read into typed tuples or objects.  Nothing else imports `db_connector`.
## * **Access** (`access.nim`): SQLite's authorizer, asking `core/access` of every statement as it is prepared; a
##   breach is a `StoreError` naming the package, the table and the SQL.
## * **Functions of our own in SQL** (`functions.nim`, registered in every connection, also a read-only one):
##   `fold(text)`, `haversine_m` and the grid of cells (`cell()`, `cell_coarse`, `cell_lon`, `cell_lat`, `cell_dx`,
##   `cell_dy`), each the same function as in `geo`, so that SQL and Nim cannot compute a cell differently.
##   Deterministic, so they may be used in an index.  A package above may add one (the point `db/functions`, registered
##   by every session: `ascent_m`, from `altitude`).
## * **Spatial conditions** (`distance.nim`): `withinSql`, whether a geometry comes within a distance of a point,
##   quickly (the distance in degrees decides first, the exact one only near the edge), for the searches by place.
## * **An import running** (`importing.nim`) is known by a lock on a file beside the database; while there is one, any
##   other `nch` says so and ends, with status 1, or with `--wait` runs when it has ended (`head.nim`; not `--help`,
##   `--version`, `--config` or completion).
## * **What was given by hand** (`given.nim`) is kept as the commands that give it again, in a script beside the
##   database that `db --delete` leaves; it is run before and after every import.
## * **Recording what is read and written**: `startRecording()`, `recordedWrites()` and `stopRecording()` (`access.nim`)
##   note the tables the authorizer sees read and written, so that a test can check what a view declares it reads
##   (`calendar/frames`) and a task of `upkeep/tasks` that it writes.
## * `db` makes the table `fragment` and SpatiaLite's metadata, which no package owns.  `nch db` says where the
##   database is and how big; `nch db --delete` deletes it.

import ../../../core/[extension, manifest]
import ./[command, functions]

const package* = Package(
  depends: @["args", "atomic", "fold", "geo", "hashing", "lookup", "ui"],
  fragments: @[],
  defines: @[
    pointDecl(
      sqlFunctionPoint,
      ptkVariant,
      summary =
        "functions of SQL written in Nim by the packages above (an activity's ascent), registered in every session's connection",
    )
  ],
  commands: @[
    CommandDecl(
      name: command.commandName,
      summary: "the database: where it is, how big, what each table holds; or delete it",
      run: command.run,
      args: command.args,
      head: command.headOptions,
    )
  ],
)
