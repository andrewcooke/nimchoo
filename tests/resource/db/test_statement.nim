import std/[options, strutils, unittest]
import db_connector/db_sqlite
import nimchoo/core/[errors, ids]
import nimchoo/pkg/resource/db/statement

proc memory(): DbConn =
  result = open(":memory:", "", "", "")
  result.execScript(
    "create table t(id integer primary key, name text, x real, n integer, note text, b blob)"
  )
  result.execute(
    "insert into t(name, x, n, note) values (:name, :x, :n, :note)",
    name = "alpha",
    x = 1.5,
    n = 3,
    note = some("hi"),
  )
  result.execute(
    "insert into t(name, x, n, note) values (:name, :x, :n, :note)",
    name = "beta",
    x = 2.0,
    n = 4,
    note = none(string),
  )

suite "statement: typed reading and binding":
  test "rows are read into tuples by the types of the fields":
    let db = memory()
    defer:
      db.close()
    let rows = db.query(
      (string, float, int, Option[string]), "select name, x, n, note from t order by id"
    )
    check rows == @[("alpha", 1.5, 3, some("hi")), ("beta", 2.0, 4, none(string))]
  test "objects too, and ids":
    type Row = object
      id: UserId
      name: string

    let db = memory()
    defer:
      db.close()
    let rows = db.query(Row, "select id, name from t where n > :n", n = 3)
    check rows.len == 1 and rows[0].name == "beta" and int64(rows[0].id) == 2
  test "one column is read as one value; scalar and queryOne":
    let db = memory()
    defer:
      db.close()
    check db.query(string, "select name from t order by id") == @["alpha", "beta"]
    check db.scalar(int, "select count(*) from t") == 2
    check db.queryOne(string, "select name from t where n = :n", n = 4).get == "beta"
    check db.queryOne(string, "select name from t where n = :n", n = 99).isNone
    expect StoreError:
      discard db.scalar(int, "select n from t where n = :n", n = 99)
  test "an enum by its number; a number none of its members is an error":
    type Colour = enum
      cRed
      cGreen

    let db = memory()
    defer:
      db.close()
    check db.query(Colour, "select n - 3 from t order by id") == @[cRed, cGreen]
    expect StoreError:
      discard db.query(Colour, "select n from t")
  test "a single optional column is one value (NULL is none)":
    let db = memory()
    defer:
      db.close()
    check db.query(Option[string], "select note from t order by id") ==
      @[some("hi"), none(string)]
  test "bound values are values, not sql":
    let db = memory()
    defer:
      db.close()
    db.execute("insert into t(name) values (:name)", name = "x'); drop table t; --")
    check db.scalar(int, "select count(*) from t where name like :name", name = "x'%") ==
      1
    check db.scalar(int, "select count(*) from t") == 3
  test "an empty string is text; an absent Option is NULL":
    let db = memory()
    defer:
      db.close()
    db.execute(
      "insert into t(name, note) values (:name, :note)", name = "", note = none(string)
    )
    check db.scalar(int, "select count(*) from t where name = ''") == 1
    check db.scalar(int, "select count(*) from t where note is null") == 2
  test "a whole number reads as a real, not the other way":
    let db = memory()
    defer:
      db.close()
    check db.scalar(float, "select coalesce(x, 0) + 1 from t where n = 4") == 3.0
    expect StoreError:
      discard db.scalar(int, "select x from t where n = 4")
  test "a column of the wrong type, a NULL, or the wrong width is an error that names the column":
    let db = memory()
    defer:
      db.close()
    try:
      discard db.query((string, int), "select name, name from t")
      fail()
    except StoreError as e:
      check "column 1 (name) is text, not an integer" in e.msg
    try:
      discard db.query((string, string), "select name, note from t")
      fail()
    except StoreError as e:
      check "column 1 (note) is null, not text" in e.msg
    expect StoreError:
      discard db.query((string,), "select name, x from t")
    expect StoreError:
      discard db.query((string, float, int), "select name, x from t")

suite "statement: a query built from pieces, with named values":
  test "the values go by name, in whatever order the pieces are joined":
    let db = memory()
    defer:
      db.close()
    let a = sqlOf("select name from t where n >= :low").with("low", 3)
    let b = sqlOf(" and x < :high order by id").with("high", 2.0)
    check db.query(string, a & b) == @["alpha"]
    let flipped =
      sqlOf("select name from t where x < :high").with("high", 9.0) &
      sqlOf(" and n >= :low order by id").with("low", 3)
    check db.query(string, flipped) == @["alpha", "beta"]
  test "one name may stand twice; it is one value":
    let db = memory()
    defer:
      db.close()
    let q = sqlOf("select count(*) from t where n = :n or n + 1 = :n").with("n", 4)
    check db.scalar(int, q) == 2
  test "a value is data: a quote or a drop table does nothing":
    let db = memory()
    defer:
      db.close()
    let q = sqlOf("select count(*) from t where name = :who").with(
        "who", "x'; drop table t; --"
      )
    check db.scalar(int, q) == 0
    check db.scalar(int, "select count(*) from t") == 2
  test "a list of any length is one value":
    let db = memory()
    defer:
      db.close()
    let q = sqlOf(
        "select name from t where id in (select value from json_each(:ids)) order by id"
      )
      .with("ids", jsonList([2'i64, 1'i64, 99'i64]))
    check db.query(string, q) == @["alpha", "beta"]
    let named = sqlOf(
        "select id from t where name in (select value from json_each(:names)) order by id"
      )
      .with("names", jsonList(["beta", "a \"quoted\" name", "alpha"]))
    check db.query(int64, named) == @[1'i64, 2]
  test "a name with no value, a value with no name, or a name given two values is an error that says which":
    let db = memory()
    defer:
      db.close()
    try:
      discard db.query(string, sqlOf("select name from t where n = :n"))
      fail()
    except StoreError as e:
      check ":n but no value" in e.msg
    try:
      discard db.query(string, sqlOf("select name from t").with("zz", 1))
      fail()
    except StoreError as e:
      check ":zz is not used" in e.msg
    try:
      discard db.query(
        string, sqlOf("select name from t where n = :n").with("n", 1).with("n", 2)
      )
      fail()
    except StoreError as e:
      check ":n is given twice, and differently" in e.msg
    # (the same piece twice: its name has one value)
    let piece = sqlOf("n = :n").with("n", 1)
    discard
      db.query(string, sqlOf("select name from t where ") & piece & " or " & piece)
    try:
      discard db.query(string, sqlOf("select name from t where n = ?"))
      fail()
    except StoreError as e:
      check "only :names" in e.msg
  test "execute and an absent Option":
    let db = memory()
    defer:
      db.close()
    db.execute(
      sqlOf("insert into t(name, note) values (:name, :note)")
        .with("name", "gamma")
        .with("note", none(string))
    )
    check db.scalar(int, "select count(*) from t where note is null") == 2

suite "statement: only :names, and they are checked when the program is compiled":
  test "a ? in the sql, a missing value, an unknown value, a value without a name: none compile":
    let db = memory()
    defer:
      db.close()
    check compiles(db.scalar(int, "select count(*) from t where n = :n", n = 3))
    check not compiles(db.scalar(int, "select count(*) from t where n = ?", 3))
    check not compiles(db.scalar(int, "select count(*) from t where n = ?", n = 3))
    check not compiles(db.scalar(int, "select count(*) from t where n = :n"))
    check not compiles(db.scalar(int, "select count(*) from t where n = :n", m = 3))
    check not compiles(
      db.scalar(int, "select count(*) from t where n = :n", n = 3, m = 4)
    )
    check not compiles(db.scalar(int, "select count(*) from t where n = :n", 3))
    check not compiles(db.execute("delete from t where n = :n", n = 1, n = 2))
  test "a ? in quoted text, and a :: or a : in quoted text, are text":
    let db = memory()
    defer:
      db.close()
    check db.scalar(int, "select '?' = :q", q = "?") == 1
    check db.scalar(string, "select '12:30' || :t", t = "!") == "12:30!"

suite "statement: one statement to a text":
  test "a text of two statements is refused, not run in part":
    let db = memory()
    expect StoreError:
      discard
        prepareStmtAs(db, "delete from t where n = 3; delete from t where n = 4", "")
    check db.scalar(int, "select count(*) from t") == 2

  test "a text of no statement is refused":
    let db = memory()
    expect StoreError:
      discard prepareStmtAs(db, "-- only a comment", "")

  test "a closing semicolon or comment is no second statement":
    let db = memory()
    check db.scalar(int, "select count(*) from t; -- both rows") == 2
