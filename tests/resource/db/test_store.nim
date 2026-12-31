import std/[algorithm, options, os, sequtils, sets, strutils, unittest]
import db_connector/db_sqlite
import nimchoo/core/[errors, globals]
import nimchoo/pkg/library/ride/coord
import nimchoo/pkg/library/time/time
import nimchoo/pkg/resource/db/[fragment, statement, store]
import nimchoo/pkg/spine/user/session
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[arrays, sources, testglobals]

let dir = getTempDir() / "nch-test-db"

proc tempDb(name: string): string =
  createDir(dir)
  result = dir / name & ".db"
  removeFile(result)

proc open(path: string, user = defaultUser): Session =
  ## The whole schema.
  openSession(
    path,
    allFragments,
    (if user.len > 0: some(user) else: none(string)),
    access = allAccess,
    extensions = extensions,
  )

proc count(s: Store, table: string): int =
  s.db.scalar(int, "select count(*) from " & table)

var seedRuns = 0

proc putSeven(db: DbConn) {.raises: [StoreError].} =
  inc seedRuns
  db.execute("insert into t(x) values (7)")

proc failingSeed(db: DbConn) {.raises: [StoreError].} =
  db.execute("insert into t(x) values (1)")
  raiseStore("the seed failed")

func frag(name, sqlText: string): Fragment =
  Fragment(name: name, sql: sqlText)

suite "database: opening and bringing the schema up to date":
  test "every table is strict; a geometry column holds only its kind of geometry; deleted space can be given back":
    let s = open(tempDb("strict"))
    defer:
      s.close()
    for t in [
      "user", "file", "activity_all", "series", "ride_break", "route", "seen_file",
      "sector", "effort", "efforts_done", "climbs_done", "landmark", "ff_model",
      "impulse", "country", "coverage", "feature", "activity_selection", "user_profile",
      "fragment",
    ]:
      checkpoint t
      check s.db.scalar(
        int,
        "select strict from pragma_table_list where schema = 'main' and name = :name",
        name = t,
      ) == 1
    expect StoreError:
      s.db.execute(
        "insert into landmark(name, lon_deg, lat_deg, radius_m) values ('x', 'west', 1, 1)"
      )
    s.db.execute(
      "insert into landmark(name, lon_deg, lat_deg, radius_m) values ('x', 1, 1, 1)"
    )
    expect StoreError:
      s.db.execute(
        "insert into feature(id, country, name, class, code, geom) values (1, 'CL', 'x', 'T', 'PK', MakePoint(1, 2, 4326))"
      )
    check s.db.scalar(int, "pragma auto_vacuum") == 2
    s.reclaim()

  test "a column says its unit: an instant ends in _epoch, never _t or _at; every measurement (a real or an integer) says its unit":
    let s = open(tempDb("units"))
    defer:
      s.close()
    var tables = @["fragment"]
    for f in allFragments:
      let words = f.sql.splitWhitespace
      for i in 1 ..< words.high:
        if words[i - 1].toLowerAscii == "create" and words[i].toLowerAscii == "table":
          tables.add words[i + 1].split('(')[0]
    check "series" in tables and "effort" in tables
    const units =
      ["_m", "_s", "_epoch", "_pct", "_d", "_per_10s", "_deg", "_bytes", "_bpm"]
      ## what a measurement ends in: metres, seconds, an instant, a percentage, days, an impulse's rate, degrees, bytes,
      ## beats per minute
    const unitless = ["gamma", "zero", "one", "fitness_scale", "fatigue_scale"]
      ## reals with no unit: a model's numbers (powers, weights)
    const counted = [
      "id", "manual", "retired", "is_default", "which", "cell", "cell_lon", "cell_lat",
      "n", "name_n", "n_heights", "n_readings", "n_rides", "features", "population",
      "highest", "session", "part", "target",
    ]
      ## integers that measure nothing: (besides the ids) flags, cells of the grid, counts, numbers given in order, a
      ## kind by its number (an enum's `ord`)
    for t in tables:
      for (c, kind) in s.db.query(
        (string, string), "select name, type from pragma_table_info(:t)", t = t
      ):
        checkpoint t & "." & c
        check not (c.endsWith("_t") or c.endsWith("_at"))
        case kind.toLowerAscii
        of "real":
          check c in unitless or units.anyIt(c.endsWith(it))
        of "integer":
          check c in counted or c.endsWith("_id") or units.anyIt(c.endsWith(it))
        else:
          discard

  test "a store is closed when it goes out of scope; closing by hand as well is fine":
    let path = tempDb("scope")
    block opened:
      let s = open(path)
      s.db.execute("create table scratch(x integer)")
      check fileExists(path & "-wal") # (the write-ahead log exists while it is open)
    check not fileExists(path & "-wal")
      # (the last connection to close copies it back and removes it)
    let t = open(path)
    t.close()
    t.close() # (twice: nothing happens the second time)
    let u = open(path)
    check u.db.scalar(int, "select count(*) from scratch") == 0

  test "a statement is finalized when its last copy goes, so the database can close":
    let path = tempDb("stmt")
    let s = open(path)
    block statements:
      let st = prepareStmt(s.db, "insert into user(name) values (?)")
      let copy = st # (a handle: the statement is one)
      copy.bindText(1, "carol")
      copy.run()
      st.bindText(1, "dave")
      st.run()
    s.close() # (would complain of unfinalized statements)
    check open(path, "carol").userName == "carol"

  test "the fragments applied are recorded: every one the packages have":
    let s = open(tempDb("recorded"))
    let names = s.db.query(string, "select name from fragment order by name")
    var wanted = (baseFragments & allFragments).mapIt(it.name)
    wanted.sort
    check names == wanted
    check "tags/001-schema.sql" in names # (one that came later)
    s.close()

  test "each fragment is recorded with the checksum of its SQL":
    let path = tempDb("checksums")
    let one = frag("m/001.sql", "create table t(x integer);")
    openStore(path, @[one]).close()
    let s = openStore(path, @[one])
    defer:
      s.close()
    check s.db.scalar(string, "select sha256 from fragment where name = 'm/001.sql'") ==
      one.checksum
    check one.checksum.len == 64
    check one.checksum != frag("m/001.sql", "create table t(x integer); ").checksum
      # (any change)
    check one.checksum == frag("other/name.sql", "create table t(x integer);").checksum
      # (only the SQL counts)

  test "a database made from different SQL is refused, and told to start again":
    let path = tempDb("changed")
    openStore(path, @[frag("m/001.sql", "create table t(x integer);")]).close()
    try:
      openStore(path, @[frag("m/001.sql", "create table t(x integer, y integer);")])
        .close()
      check false
    except StoreError as e:
      check "different version of nch" in e.msg
      check "m/001.sql" in e.msg
      check "nch db --delete" in e.msg
    # and the unchanged one is fine
    openStore(path, @[frag("m/001.sql", "create table t(x integer);")]).close()

  test "the data a seed puts in is part of the checksum, when it is given a version":
    let plain = frag("m/001.sql", "create table t(x integer);")
    let v1 = plain.withSeed(putSeven, "list-1")
    let v2 = plain.withSeed(putSeven, "list-2")
    check v1.checksum != plain.checksum and v1.checksum != v2.checksum
    check plain.withSeed(putSeven).checksum == plain.checksum
      # (no version: the SQL alone)
    let path = tempDb("seedversion")
    openStore(path, @[v1]).close()
    openStore(path, @[v1]).close() # the same data: fine
    try:
      openStore(path, @[v2]).close() # other data: refused
      check false
    except StoreError as e:
      check "different version of nch" in e.msg and "nch db --delete" in e.msg

  test "a changed fragment that has a seed is noticed too":
    let path = tempDb("changedseeded")
    seedRuns = 0
    openStore(
      path, @[frag("m/001.sql", "create table t(x integer);").withSeed(putSeven)]
    )
      .close()
    expect StoreError:
      openStore(
        path,
        @[frag("m/001.sql", "create table t(x integer, z integer);").withSeed(putSeven)],
      )
        .close()
    check seedRuns == 1 # (not seeded again)

  test "opening again changes nothing":
    let path = tempDb("again")
    let a = open(path)
    let id = a.userId
    a.close()
    let b = open(path)
    check b.userId == id
    check b.count("user") == 1
    check b.count("fragment") == baseFragments.len + allFragments.len
    b.close()

  test "the directory is created":
    let path = dir / "sub" / "deeper" / "x.db"
    removeDir(dir / "sub")
    open(path).close()
    check fileExists(path)
    removeDir(dir / "sub")

  test "an in-memory database":
    let s = open(":memory:")
    check s.count("user") == 1
    s.close()

  test "a database with a fragment this build does not have is refused":
    let path = tempDb("newer")
    let a = open(path)
    a.db.execute(
      "insert into fragment(name, applied_epoch, sha256) values ('future/001-x.sql', 0, 'x')"
    )
    a.close()
    expect StoreError:
      discard open(path)

  test "a file that is not a database is a StoreError":
    let path = tempDb("junk")
    writeFile(path, "this is not an sqlite database, not at all.")
    expect StoreError:
      discard open(path)

suite "database: opening read-only":
  test "a database that is there can be read, and nothing can be written":
    let path = tempDb("readonly")
    let w = open(path)
    w.db.execute(
      "insert into landmark(name, lon_deg, lat_deg, radius_m) values ('x', 1, 1, 1)"
    )
    w.close()
    let s = openReadOnly(path, allFragments, allAccess)
    defer:
      s.close()
    check s.count("landmark") == 1
    check s.count("user") == 1
    expect StoreError:
      s.db.execute(
        "insert into landmark(name, lon_deg, lat_deg, radius_m) values ('y', 1, 1, 1)"
      )
    expect StoreError:
      s.db.execScript("create table zz(x)")
    check s.count("landmark") == 1

  test "a file that is not there is an error, and is not made, nor its directory":
    let path = dir / "not-made" / "x.db"
    removeDir(dir / "not-made")
    expect StoreError:
      discard openReadOnly(path, allFragments, allAccess)
    check not fileExists(path)
    check not dirExists(dir / "not-made")
    expect StoreError:
      discard openReadOnly(":memory:", allFragments, allAccess)

  test "a database that has not had all the fragments is not brought up to date":
    let path = tempDb("behind")
    openStore(path, @[frag("m/001.sql", "create table t(x integer);")]).close()
    let more = @[
      frag("m/001.sql", "create table t(x integer);"),
      frag("m/002.sql", "create table u(x integer);"),
    ]
    try:
      discard openReadOnly(path, more)
      check false
    except StoreError as e:
      check "m/002.sql" in e.msg
    let a = openReadOnly(path, more[0 .. 0])
    a.close()
    # (nothing was applied: a read-write open still has the second one to do)
    let b = openStore(path, more)
    check b.db.scalar(int, "select count(*) from fragment where name = 'm/002.sql'") == 1
    b.close()

  test "a database made from different SQL, or from a newer version, is refused":
    let path = tempDb("other")
    openStore(path, @[frag("m/001.sql", "create table t(x integer);")]).close()
    try:
      discard openReadOnly(
        path, @[frag("m/001.sql", "create table t(x integer, y integer);")]
      )
      check false
    except StoreError as e:
      check "different version of nch" in e.msg
    try:
      discard openReadOnly(path, @[])
      check false
    except StoreError as e:
      check "newer version of nch" in e.msg

  test "a file that is not a database, or not one of ours, is a StoreError":
    let junk = tempDb("junk-ro")
    writeFile(junk, "this is not an sqlite database, not at all.")
    expect StoreError:
      discard openReadOnly(junk, allFragments)
    let foreign = tempDb("foreign")
    let f = db_sqlite.open(foreign, "", "", "")
    f.exec(sql"create table t(x)")
    f.close()
    expect StoreError:
      discard openReadOnly(foreign, allFragments)

  test "our SQL functions are there, though SpatiaLite is not loaded":
    let path = tempDb("functions")
    open(path).close()
    let s = openReadOnly(path, allFragments, allAccess)
    defer:
      s.close()
    check s.db.scalar(int, "select fold('É') = 'e'") == 1

  test "Globals.readOnly makes openStore and openSession read-only":
    let path = tempDb("globals")
    open(path).close()
    var g = testGlobals(path)
    g.readOnly = true
    let s = openStore(g)
    expect StoreError:
      s.db.execute("insert into user(name) values ('new')")
    s.close()
    let t = openSession(g)
    check t.userName == defaultUser
    t.close()
    expect StoreError:
      discard openSession(testGlobals(dir / "missing-g.db", readOnly = true))
    check not fileExists(dir / "missing-g.db")

suite "database: fragments":
  test "a seed runs right after its fragment's SQL, once":
    seedRuns = 0
    let path = tempDb("seed")
    let seeded = frag("m/001.sql", "create table t(x integer);").withSeed(putSeven)
    openStore(path, @[seeded]).close()
    check seedRuns == 1
    let s = openStore(path, @[seeded]) # again: not run again
    defer:
      s.close()
    check seedRuns == 1
    check s.count("t") == 1
    check s.db.scalar(int, "select x from t") == 7

  test "a seed that fails undoes its fragment":
    let path = tempDb("seedfail")
    expect StoreError:
      openStore(
        path, @[frag("m/001.sql", "create table t(x integer);").withSeed(failingSeed)]
      )
        .close()
    let s = openStore(path, @[frag("m/001.sql", "create table t(x integer);")])
      # the fragment was not recorded
    defer:
      s.close()
    check s.count("t") == 0

  test "applied in the order given, each only once":
    let path = tempDb("order")
    let one = frag("m/001.sql", "create table t(x integer);")
    let two = frag("m/002.sql", "create index t_x on t(x);") # needs the first
    let s = openStore(path, @[one, two])
    check s.count("t") == 0
    s.close()
    let again = openStore(path, @[one, two]) # nothing to apply: no clash
    again.close()

  test "a module's fragments can be used without the others":
    let s = openStore(":memory:", @[frag("m/001.sql", "create table t(x);")])
    check s.count("spatial_ref_sys") > 0 # the database's own
    check s.db.scalar(int, "select count(*) from sqlite_master where name = 'user'") == 0
    check s.db.scalar(int, "select count(*) from sqlite_master where name = 'file'") == 0
    s.close()

  test "a fragment added later is applied to an existing database":
    let path = tempDb("later")
    let one = frag("m/001.sql", "create table t(x);")
    openStore(path, @[one]).close()
    let s = openStore(path, @[one, frag("m/002.sql", "create table u(y);")])
    check s.count("u") == 0
    check s.count("fragment") == baseFragments.len + 2
    s.close()

  test "a fragment that fails is rolled back completely":
    let path = tempDb("rollback")
    let bad = frag("m/001.sql", "create table ok1(x); create table ok1(y);")
    expect StoreError:
      discard openStore(path, @[bad])
    # nothing of it remains, so a corrected fragment of that name applies
    let s = openStore(path, @[frag("m/001.sql", "create table ok1(x);")])
    check s.count("ok1") == 0
    check s.count("fragment") == baseFragments.len + 1
    s.close()

  test "the error says which fragment":
    try:
      discard openStore(":memory:", @[frag("m/001.sql", "create tabel nonsense")])
      check false
    except StoreError as e:
      check "m/001.sql" in e.msg

  test "every sql file on disk is in the list of fragments, and the other way round":
    var onDisk: HashSet[string]
    for s in sources("src/nimchoo", [".sql"]):
      onDisk.incl s.path.parentDir.lastPathPart & "/" & s.path.extractFilename
    var listed: HashSet[string]
    for f in baseFragments & allFragments:
      listed.incl f.name
    check onDisk == listed

suite "database: cascades":
  test "deleting a user deletes everything under them":
    let s = open(":memory:")
    defer:
      s.close()
    s.db.execute(
      """insert into file(user_id, name, sha256, imported_epoch)
                    values (1, 'f', 'x', 0)"""
    )
    s.db.execute(
      """insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch)
                    values (1, 0, 0, 10, 0, 10)"""
    )
    s.db.putTrack(1, @[Coord(t: UnixTime(5), lon: 1.0, lat: 2.0)])
    s.db.execute(
      "insert into ride_break(activity_id, start_epoch, end_epoch, kind) values (1, 2, 4, 'pause')"
    )
    s.db.execute(
      "insert into seen_file(user_id, path, size_bytes, modified_epoch, file_id) values (1, '/p', 1, 1, 1)"
    )
    s.db.execute("delete from user where id = 1")
    for t in ["file", "activity", "series", "ride_break", "seen_file"]:
      check s.count(t) == 0

suite "database: the schema":
  test "foreign keys are enforced":
    let s = open(":memory:")
    expect StoreError:
      s.db.execute(
        """insert into file(user_id, name, sha256, imported_epoch)
                      values (999, 'f', 'x', 0)"""
      )
    s.close()

  test "ride_break is WITHOUT ROWID, keyed by activity":
    let s = open(":memory:")
    for table in ["ride_break"]:
      check s.db.scalar(
        int, "select wr from pragma_table_list where name = :name", name = table
      ) == 1
    s.close()

  test "a duplicate key is a StoreError":
    let s = open(":memory:")
    s.db.execute(
      "insert into file(user_id, name, sha256, imported_epoch) values (:userId, 'f', 'x', 0)",
      userId = s.userId,
    )
    s.db.execute(
      """insert into activity_all(file_id, session, start_epoch, end_epoch, riding_start_epoch, riding_end_epoch)
                    values (1, 0, 0, 0, 0, 0)"""
    )
    let ins = prepareStmt(
      s.db,
      "insert into ride_break(activity_id, start_epoch, end_epoch, kind) values (?, ?, ?, ?)",
    )
    ins.bindInt(1, 1)
    ins.bindInt(2, 1)
    ins.bindInt(3, 5)
    ins.bindText(4, "pause")
    ins.run()
    ins.bindInt(1, 1)
    ins.bindInt(2, 1)
    ins.bindInt(3, 5)
    ins.bindText(4, "pause")
    expect StoreError:
      ins.run()
    s.close()

suite "database: prepared statements":
  test "a statement can be run again and again, with nulls":
    let s = open(":memory:")
    s.db.execute("create table t(a integer, b real, c text, d integer)")
    let ins = prepareStmt(s.db, "insert into t values (?, ?, ?, ?)")
    for i in 1 .. 3:
      ins.bindInt(1, int64(i))
      ins.bindReal(2, some(float(i) / 2))
      if i == 2:
        ins.bindNull(3)
      else:
        ins.bindText(3, "x" & $i)
      ins.bindInt(4, none(int))
      ins.run()
    check s.count("t") == 3
    check s.db.scalar(float, "select b from t where a = 3") == 1.5
    check s.db.scalar(int, "select count(*) from t where c is null") == 1
    check s.db.scalar(int, "select count(*) from t where d is null") == 3
    s.close()

  test "a bad statement is a StoreError":
    let s = open(":memory:")
    expect StoreError:
      discard prepareStmt(s.db, "insert into nonesuch values (1)")
    s.close()

  test "a script of several statements":
    let s = open(":memory:")
    execScript(s.db, "create table a(x); create table b(y);")
    check s.db.scalar(
      int, "select count(*) from sqlite_master where name in ('a', 'b')"
    ) == 2
    expect StoreError:
      execScript(s.db, "create table c(x); create table c(y);")
    s.close()

suite "database: where it lives":
  test "the option wins, then the environment, then the data directory":
    let saved = getEnv("NCH_DB")
    putEnv("NCH_DB", "/from/env.db")
    check resolveDbPath(some("/from/option.db")) == "/from/option.db"
    check resolveDbPath(none(string)) == "/from/env.db"
    # (a path is from the root, so that it names the same file wherever it is used)
    check resolveDbPath(some("../y.db")) == getCurrentDir().parentDir / "y.db"
    check resolveDbPath(some(":memory:")) == ":memory:"
    putEnv("NCH_DB", "env.db")
    check resolveDbPath(none(string)) == getCurrentDir() / "env.db"
    delEnv("NCH_DB")
    check resolveDbPath(none(string)).endsWith("nch" / "nch.db")
    if saved.len > 0:
      putEnv("NCH_DB", saved)

suite "database: two writers":
  test "a writer waits for another: the timeout is set when the database is opened":
    let s = openStore(tempDb("busy"), @[])
    check s.db.scalar(int, "pragma busy_timeout") == busyTimeoutMs
    s.close()

  test "a transaction that will write takes the write lock when it begins; one that reads does not":
    let path = tempDb("lock")
    let a = openStore(path, @[])
    let b = openStore(path, @[])
    b.db.execScript("pragma busy_timeout = 0")
      # (not to wait ten seconds for the refusal)
    a.beginRead()
    b.beginWrite() # a reader is no obstacle
    b.rollback()
    a.rollback()
    a.beginWrite()
    expect StoreError:
      b.beginWrite()
    a.rollback()
    b.beginWrite()
    b.rollback()
    a.close()
    b.close()

suite "database: one write transaction":
  proc counted(s: Store, fails: bool): int {.raises: [StoreError].} =
    ## (writes a row, then raises or returns, inside `writing`)
    result = -1
    s.writing:
      s.db.execute("insert into t(x) values (1)")
      if fails:
        raiseStore("refused")
      if not fails:
        return 1

  test "all of it is kept, or none: when the work raises, and when it returns early":
    let s = openStore(tempDb("writing"), @[frag("t", "create table t(x integer)")])
    s.writing:
      s.db.execute("insert into t(x) values (1)")
    check s.count("t") == 1
    expect StoreError:
      discard s.counted(true)
    check s.count("t") == 1
    check s.counted(false) == 1 # (a return leaves the transaction: it is undone)
    check s.count("t") == 1
    s.writing: # (no transaction was left open)
      s.db.execute("insert into t(x) values (2)")
    check s.count("t") == 2
    s.close()

  test "a transaction that only reads refuses a write, and the connection writes again after it":
    let s = openStore(tempDb("reading"), @[frag("t", "create table t(x integer)")])
    expect StoreError:
      s.reading:
        s.db.execute("insert into t(x) values (1)")
    s.reading:
      check s.count("t") == 0
    s.writing:
      s.db.execute("insert into t(x) values (2)")
    check s.count("t") == 1
    s.close()

  test "every write transaction is `writing`: no `beginWrite` outside the db package":
    for f in sources("src/nimchoo"):
      if not f.path.startsWith("src/nimchoo/pkg/resource/db/"):
        checkpoint f.path
        check "beginWrite(" notin f.text
