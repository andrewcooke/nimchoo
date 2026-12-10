## Which package owns which table.  Nobody lists it: the package that makes a table owns it, and what a
## package makes is read from its fragments, which are plain DDL by rule (dev/DATABASE.md, "Who owns a
## table").  A view is owned as a table is, and reads only its own package's tables: SQLite reports a read of a view's
## columns by the view's name (what is read through it is not checked again), but a `count(*)` through it as a read of
## the table under it, so the two must have one owner for the answer to be the same.  A scan of the text is enough for `create table`, `create view`
## and `alter table ... rename to`; what it cannot
## see (SpatiaLite makes `idx_activity_all_start_point` when a function is called) is found by a test that applies the
## fragments to SQLite and compares (tests/core/test_ownership.nim).  Pure, so it can run at compile time.

import std/[options, strutils, tables]
import ./[errors, fragment]

{.push raises: [].}

type
  TableEventKind* = enum
    teCreate
    teRename

  TableEvent* = object ## what a piece of DDL does to the set of tables
    kind*: TableEventKind
    name*: string ## the table made, or the new name of a renamed one (lower case)
    renamed*: string ## for a rename, the old name

func withoutComments(sql: string): string =
  ## `-- ...` and `/* ... */` removed.
  var i = 0
  while i < sql.len:
    if sql.continuesWith("--", i):
      while i < sql.len and sql[i] != '\n':
        inc i
    elif sql.continuesWith("/*", i):
      i += 2
      while i < sql.len and not sql.continuesWith("*/", i):
        inc i
      i += 2
    else:
      result.add sql[i]
      inc i

func tableName(token: string): string =
  ## A name as written (maybe quoted, maybe with its schema `main.`), in lower case.
  result = token.toLowerAscii.strip(chars = {'"', '`', '[', ']', '\''})
  let dot = result.rfind('.')
  if dot >= 0:
    result = result[dot + 1 ..^ 1].strip(chars = {'"', '`', '[', ']', '\''})

func statementWords(statement: string): seq[string] =
  ## The words of an SQL statement, the brackets and the commas taken for spaces.
  statement.replace('(', ' ').replace(')', ' ').replace(',', ' ').splitWhitespace

func createdTable(words: seq[string]): Option[string] =
  ## The table `create [virtual] table [if not exists] NAME`, or the view `create view [if not exists] NAME`, makes.
  if words.len < 3 or words[0].toLowerAscii != "create":
    return none(string)
  var i = 1
  if words[i].toLowerAscii == "virtual":
    inc i
  if i < words.len and words[i].toLowerAscii in ["table", "view"]:
    inc i
    if i + 2 < words.len and words[i].toLowerAscii == "if" and
        words[i + 1].toLowerAscii == "not" and words[i + 2].toLowerAscii == "exists":
      i += 3
    if i < words.len:
      return some(words[i].tableName)
  none(string)

func tableEvents*(sql: string): seq[TableEvent] =
  ## The tables (and views) a script makes and renames, in order.  Indexes and triggers are not tables here;
  ## an index belongs to the owner of its table, so it is no question of ownership.
  for statement in sql.withoutComments.split(';'):
    let words = statementWords(statement)
    let created = createdTable(words)
    if created.isSome:
      result.add TableEvent(kind: teCreate, name: created.get)
    elif words.len >= 6 and words[0].toLowerAscii == "alter" and
        words[1].toLowerAscii == "table" and words[3].toLowerAscii == "rename" and
        words[4].toLowerAscii == "to":
      result.add TableEvent(
        kind: teRename, name: words[5].tableName, renamed: words[2].tableName
      )

func parentTables*(fragments: seq[Fragment]): Table[string, seq[string]] =
  ## Table -> the tables it refers to by `references` (a foreign key), read from `create table` and `alter table`
  ## in the fragments.  A test compares it with what SQLite says (`pragma foreign_key_list`).
  for f in fragments:
    for statement in f.sql.withoutComments.split(';'):
      let words = statementWords(statement)
      var child = ""
      let created = createdTable(words)
      if created.isSome:
        child = created.get
      elif words.len >= 3 and words[0].toLowerAscii == "alter" and
          words[1].toLowerAscii == "table":
        child = words[2].tableName
      if child.len == 0:
        continue
      for i in 0 ..< words.len - 1:
        if words[i].toLowerAscii == "references":
          let parent = words[i + 1].tableName
          if parent notin result.getOrDefault(child):
            result.mgetOrPut(child, @[]).add parent

func viewTables*(fragments: seq[Fragment]): Table[string, seq[string]] =
  ## View -> the tables it reads (those named after `from` and `join` in its `create view`).
  for f in fragments:
    for statement in f.sql.withoutComments.split(';'):
      let words = statementWords(statement)
      if words.len < 3 or words[0].toLowerAscii != "create" or
          words[1].toLowerAscii != "view":
        continue
      let view = createdTable(words)
      if view.isNone:
        continue
      for i in 0 ..< words.len - 1:
        if words[i].toLowerAscii in ["from", "join"]:
          let t = words[i + 1].tableName
          if t notin result.getOrDefault(view.get):
            result.mgetOrPut(view.get, @[]).add t

func ownerName*(f: Fragment): string =
  ## The package a fragment belongs to: the directory part of its name, `climbs` in `climbs/001-schema.sql`.
  f.name.split('/')[0]

func tableOwners*(
    fragments: seq[Fragment]
): Table[string, string] {.raises: [PackageError].} =
  ## Table name -> the package that makes it, from the fragments in the order they are applied.  Raises
  ## `PackageError` for a table that two fragments make, and for a rename of a table the package does not own.
  for f in fragments:
    let owner = f.ownerName
    for e in tableEvents(f.sql):
      case e.kind
      of teCreate:
        if e.name in result:
          raisePackage(
            "table '" & e.name & "' is made by '" & f.name & "' and was made by '" &
              result.getOrDefault(e.name) & "'"
          )
        result[e.name] = owner
      of teRename:
        if result.getOrDefault(e.renamed) != owner:
          raisePackage(
            "'" & f.name & "' renames '" & e.renamed & "', which '" & owner &
              "' does not make"
          )
        result.del e.renamed
        result[e.name] = owner

func baseTable*(table: string, owners: Table[string, string]): Option[string] =
  ## The owned table `table` is: itself, or, for a SpatiaLite spatial index (`idx_<table>_<column>` and its `_node`,
  ## `_parent` and `_rowid`), `<table>` (the longest owned name that fits); none if neither.  (In lower case.)
  let name = table.toLowerAscii
  if name in owners:
    return some(name)
  if name.startsWith("idx_"):
    var best = ""
    for t in owners.keys:
      if name.startsWith("idx_" & t & "_") and t.len > best.len:
        best = t
    if best.len > 0:
      return some(best)

func ownerOf*(table: string, owners: Table[string, string]): Option[string] =
  ## The package that owns `table`: the one that made it, or, for a SpatiaLite spatial index, the one that made the table
  ## it indexes (`baseTable`).
  let base = baseTable(table, owners)
  if base.isSome:
    return some(owners.getOrDefault(base.get))
