## The database: opening it, its schema as fragments, and the statements that touch it.
##
## * **Fragments (migrations).**  The structure is described by SQL files, `NNN-name.sql` in the directory of the package that
##   owns the tables, listed in that package's `package.nim`; the registry joins them, each package after those it depends
##   on.  The SQL is read when the program is compiled, so it is inside the `nch` binary.  Opening a database applies the
##   fragments it has not had, each in a transaction, and records them in the table `fragment` (name, applied_epoch, sha256).
##   A fragment that is recorded with another checksum is refused ("made by a different version of nch"), and so is one the
##   program does not have ("from a newer version"); the message says to start again with `nch db --delete`.
##   **Never edit a fragment that any database has had, and never delete one**: add a numbered file (`alter table`, `update`).
##   SQLite cannot drop a column that has a foreign key or an index without rebuilding the table.  Fragments are plain DDL;
##   data is inserted from Nim (a fragment may have a seed).  Every table must say `strict`.  A geometry column is declared
##   `blob` and registered with `RecoverGeometryColumn(table, column, 4326, 'POINT', 'XY')`, because SpatiaLite's
##   `AddGeometryColumn` does not work on a strict table.  New files are made with `auto_vacuum = incremental`; `reclaim()`
##   gives the space back after a big delete.
## * **Squashing (decided 2026-11-05).**  While only the author has a database, at a milestone, each package's fragments may
##   be merged into its `001-schema.sql` and the database rebuilt (`nch db --delete`, then import again; the cache
##   survives).  Once anyone else has a database, never squash again.  Before deleting the old fragments compare the schema
##   they make with the squashed one (every table, column, index and foreign key, from a fresh database each way).  What a
##   rebuild loses that cannot be made again from the FIT files: the users and their FTHR, models, the saved selection,
##   the landmarks and names given by hand.  Last squashed 2026-12-02 (each package has one fragment), with every
##   measurement's column saying its unit, the integers' too (`size_bytes`, `fthr_bpm`, `lon_deg`).
## * **Statements.**  Values are bound by name (`query(db, T, "... where id = :id", id = 3)`), never put into the text; a `?`
##   is a compile error.  A query built from pieces is an `Sql` (`sqltext`), which also records the packages whose files wrote
##   its pieces.  Rows are read into typed tuples or objects.  Nothing else imports `db_connector`.
## * **Access.**  SQLite's authorizer asks, for every statement as it is prepared, whether the package of the file it is
##   written in may touch each table (`access`): a package may write only its own tables and read those of the packages it
##   depends on; a breach is a `StoreError` naming the package, the table and the SQL.  A piece contributed by another
##   package may be read, but cannot make the runner write.
## * **Functions of our own in SQL** (`functions.nim`, registered in every connection, also a read-only one): `fold(text)`, `haversine_m` and
##   the grid of cells (`cell()`, `cell_coarse`, `cell_lon`, `cell_lat`, `cell_dx`, `cell_dy`), each the same function as in `geo`,
##   so that SQL and Nim cannot compute a cell differently.  Deterministic, so they may be used in an index.  A package above
##   may add one (the point `db/functions`, registered by every session: `ascent_m`, from `altitude`).
## * **Spatial conditions** (`distance.nim`): `withinSql`, whether a geometry comes within a distance of a point, quickly
##   (the distance in degrees decides first, the exact one only near the edge), for the searches by place.
## * **Recording what is read**: `startRecording()` and `stopRecording()` (`access.nim`) note the tables the authorizer sees read,
##   so that a test can check what a view declares it reads (`map/frames`).
## * The `db` package owns the table `fragment` and SpatiaLite's metadata.  The user is the `user` package's.  `nch db` says
##   where the database is and how big; `nch db --delete` deletes it.

import ../../../core/[extension, manifest]
import ./[command, functions]

const package* = Package(
  depends: @["args", "fold", "geo", "hashing", "lookup", "ui"],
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
