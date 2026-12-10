## The access rules at work in the database layer (pkg/resource/db/access.nim): a statement is refused while it is
## prepared, naming the package and the table; and the package of a statement is the one its file is in.

import std/[algorithm, os, sequtils, strutils, tables, unittest]
import nimchoo/core/[access, errors, fragment, ownership, registry]
import nimchoo/pkg/resource/db/[access, sqltext, statement, store]
import nimchoo/pkg/spine/user/session
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess, packages
import ../../support/sources

let dir = getTempDir() / "nch-test-access"

proc open(name: string): Session =
  createDir(dir)
  let path = dir / name & ".db"
  removeFile(path)
  openSession(
    path, allFragments, access = newAllAccess(amEnforce), extensions = extensions
  )

proc refusal(s: Session, package, sql: string): string =
  ## What preparing `sql` as `package` says, "" if it is allowed.
  try:
    discard prepareStmtAs(s.db, sql, package)
  except StoreError as e:
    return e.msg

suite "access: statements":
  test "a package may read the tables it depends on and write its own":
    let s = open("own")
    check s.refusal("climbs", "select count(*) from activity") == ""
    check s.refusal("segments", "delete from effort") == ""
    s.close()

  test "a package may not write the table of another, and the message says who, what and where":
    let s = open("write")
    let why = s.refusal("climbs", "delete from activity_all")
    check "'climbs'" in why and "'activity_all'" in why and "'importer'" in why
    check "delete from activity_all" in why
    check s.refusal(
      "climbs",
      "insert into activity_selection(user_id, activity_id, n) values (1, 1, (select count(*) from activity_selection where user_id = 1))",
    ) != ""
    s.close()

  test "a package may not read the table of one it does not depend on":
    let s = open("read")
    check s.refusal("series", "select count(*) from effort") != ""
    check s.refusal("series", "select count(*) from user") != ""
    check s.refusal("series", "select count(*) from fragment") == ""
    check s.refusal("user", "select id from activity") != ""
      # (the activities are a view of importer's: a package that does not depend on it may not read it)
    s.close()

  test "code outside the packages is not checked":
    let s = open("outside")
    check s.refusal("", "delete from activity_all") == ""
    s.close()

  test "the package of a source file is the nearest directory above it with a package.nim":
    const
      inPackage = packageOfFile(
        repository / "src" / "nimchoo" / "pkg" / "activity" / "activities" /
          "command.nim"
      )
      inCore = packageOfFile(repository / "src" / "nimchoo" / "core" / "x.nim")
      inTests = packageOfFile(currentSourcePath())
    check inPackage == "activities"
    check inCore == ""
    check inTests == ""

proc refusalSql(s: Session, runner: string, q: Sql): string =
  ## What preparing the query as `runner` says (the packages that wrote its pieces are in the query), "" if allowed.
  try:
    discard prepareSql(s.db, q, runner)
  except StoreError as e:
    return e.msg

suite "access: pieces written by several packages":
  test "the packages that wrote the pieces are recorded, once each, in order":
    let q = sqlFrom("a", "x") & sqlFrom("b", "y") & sqlFrom("c", "x") & "d"
    check q.text == "abcd"
    check q.packages == @["x", "y"]
    check sqlOf("x").packages.len == 0 # (this file is not in a package)

  test "a read of the table of a package that wrote a piece is allowed, and not without it":
    let s = open("pieces")
    let whole =
      sqlFrom("select count(*) from activity a where ", "series") &
      sqlFrom("a.id in (select activity_id from effort)", "climbs")
    check s.refusalSql("series", whole) == ""
    let alone =
      sqlFrom("select count(*) from activity a where ", "series") &
      sqlFrom("a.id in (select activity_id from effort)", "series")
    check s.refusalSql("series", alone) != ""
    s.close()

  test "a piece cannot make the runner write the contributor's tables":
    let s = open("piecewrite")
    let q = sqlFrom("delete from effort where ", "series") & sqlFrom("1 = 1", "climbs")
    check "writes table 'effort'" in s.refusalSql("series", q)
    s.close()

suite "access: the foreign keys that carry a cascade":
  test "the scan of the fragments finds the foreign keys SQLite has":
    let s = open("fk")
    let scanned = parentTables(baseFragments & allFragments)
    let ours = tableOwners(baseFragments & allFragments)
    for table in s.db.query(
      string, "select name from sqlite_master where type = 'table'"
    ):
      if table.toLowerAscii notin ours: # (SpatiaLite's own tables)
        continue
      let real = s.db
        .query(string, "select \"table\" from pragma_foreign_key_list(:t)", t = table)
        .mapIt(it.toLowerAscii).sorted
      check scanned.getOrDefault(table.toLowerAscii).sorted == real.deduplicate(true)
    s.close()

  test "deleting an activity as the importer is allowed, though it cascades into the tables of other packages":
    let s = open("cascade")
    check s.refusal("importer", "delete from activity_all") == ""
    check s.refusal("importer", "delete from user") != ""
    s.close()

suite "access: fragments":
  test "a package may change the definition of its own tables and may not change another's":
    let s = open("define")
    var why = ""
    try:
      execScriptAs(s.db, "alter table activity_all add column zz text", "climbs")
    except StoreError as e:
      why = e.msg
    check "'climbs'" in why and "'activity_all'" in why
    execScriptAs(s.db, "alter table effort add column zz text", "segments")
    s.close()

  test "a package may put a trigger on a table of one it depends on, and not on one it does not":
    let s = open("trigger")
    execScriptAs(
      s.db,
      "create temp trigger t1 after update of fthr_bpm on user_profile begin select 1; end",
      "ff",
    )
    var why = ""
    try:
      execScriptAs(
        s.db,
        "create trigger t2 after update of fthr_bpm on user_profile begin select 1; end",
        "series",
      )
    except StoreError as e:
      why = e.msg
    check "'series'" in why
    s.close()

suite "access: views":
  proc withView(name: string): Session =
    ## A database with a view of `segments` over its table of efforts.
    let view = Fragment(
      name: "segments/999-view.sql",
      sql: "create view effort_v as select * from effort;",
    )
    createDir(dir)
    let path = dir / name & ".db"
    removeFile(path)
    let fragments = allFragments & view
    openSession(
      path, fragments, access = accessOf(packages, fragments), extensions = extensions
    )

  test "a view is read by its name, by the packages that may read its owner's tables, and by no other":
    let s = withView("view")
    defer:
      s.close()
    check s.refusal("segments", "select activity_id from effort_v") == ""
    check s.refusal("climbs", "select activity_id from effort_v") == ""
    let why = s.refusal("series", "select activity_id from effort_v")
    check "'series'" in why and "'effort_v'" in why and "'segments'" in why
    check s.refusal("series", "select count(*) from effort_v") != ""
      # (read as the table under it, of the same owner: the same answer)

  test "a view is not written, nor made again, by another package":
    let s = withView("viewdefine")
    defer:
      s.close()
    var why = ""
    try:
      execScriptAs(s.db, "drop view effort_v", "climbs")
    except StoreError as e:
      why = e.msg
    check "'climbs'" in why and "'effort_v'" in why

  test "what is read through a view is recorded as the view, but a count as the table under it":
    let s = withView("viewrecord")
    defer:
      s.close()
    startRecording()
    discard s.db.query(int64, "select activity_id from effort_v")
    check stopRecording() == @["effort_v"]
    startRecording()
    discard s.db.scalar(int, "select count(*) from effort_v")
    check stopRecording() == @["effort"] # (SQLite names no column of the view)

suite "access: the tables read are recorded (a test of what a view declares)":
  test "the authorizer sees each table, once; what is not recorded is not noted":
    let s = open("record")
    defer:
      s.close()
    startRecording()
    discard s.db.scalar(int, "select count(*) from activity_selection")
    discard s.db.query(
      int64,
      "select a.id from activity a join file f on f.id = a.file_id where f.user_id = :userId",
      userId = s.userId,
    )
    check stopRecording() == @["activity", "activity_selection", "file"]
    check s.db.scalar(int, "select count(*) from file") == 0
    check stopRecording().len == 0 # (not recording: nothing)
  test "SpatiaLite's own table of reference systems is not a table read":
    let s = open("recordsrs")
    defer:
      s.close()
    startRecording()
    discard s.db.scalar(int, "select count(*) from file")
    discard s.db.scalar(int, "select count(*) from spatial_ref_sys")
    check stopRecording() == @["file"]
  test "recording starts empty":
    let s = open("recordempty")
    defer:
      s.close()
    startRecording()
    discard s.db.scalar(int, "select count(*) from user")
    discard stopRecording()
    startRecording()
    check stopRecording().len == 0
