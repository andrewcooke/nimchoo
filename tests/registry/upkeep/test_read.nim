## What reads the work of `upkeep/tasks` says which tables it reads, and each task which it writes, so that what reads
## a table brings the work of the tasks that write it up to date first (`tasksReading`).  The frames and shades of the
## views are checked with their packages (`declared.undeclared`); here, what the summary and `nch activities` use: the
## values, the summary's sections, the criteria of other packages; and what the tasks write (those that fetch, offline,
## write nothing: `ride-names`, `terrain`, `climb-names` and `segment-names` are not seen to).

import std/[options, sequtils, strutils, unittest]
import nimchoo/core/[access, errors, extension]
import nimchoo/pkg/resource/db/[access, sqltext, statement, store]
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/subject/values
import nimchoo/pkg/registry/upkeep/[step, upkeep]
import nimchoo/pkg/activity/activities/criterion
import nimchoo/pkg/activity/sectors/kinds
import nimchoo/pkg/view/summary/sections
from nimchoo/registry import allFragments, extensions, newAllAccess
import ../../support/[climbdata, declared, env, rideworld, shims, testglobals]

proc unworked(name: string): Session =
  ## The world of one ride (named, selected, tagged), before its work is done.
  let w = world(name)
  result = openSession(
    w.db, allFragments, access = newAllAccess(amEnforce), extensions = extensions
  )
  let ride = result.db.scalar(int64, "select id from activity")
  result.db.addTag(ride, "bike:test")

proc opened(name: string): Session =
  ## The world of one ride (named, selected, tagged), its work done as far as it can be offline.
  let w = world(name)
  result = openSession(
    w.db, allFragments, access = newAllAccess(amEnforce), extensions = extensions
  )
  let ride = result.db.scalar(int64, "select id from activity")
  result.db.addTag(ride, "bike:test")
  let g = testGlobals(w.db)
  discard bringUpToDate(g, result, "test", shNothing, allTasks(g))

proc climbed(name: string): Session =
  ## Three rides (selected) up one road, their work done: there is a climb and a segment, with efforts on them.
  result = fresh(name)
  for k in 0 ..< 3:
    result.addRide("default", "r" & $k, 1000 + k * 100_000, 5.0, eastbound(5.0))
  result.db.execute(
    "insert into activity_selection(user_id, activity_id, n) select :user, id, id from activity",
    user = result.userId,
  )
  let g = testGlobals(result.path)
  discard bringUpToDate(g, result, "test", shNothing, allTasks(g))

proc sourceOf(subject: string): Sql =
  ## The rows of a subject as its values see them, written after `from`.
  if subject == "activities":
    return sqlOf("activity a join file f on f.id = a.file_id")
  for k in extensions.get(sectorKindPoint):
    if k.name == subject:
      return k.source
  raiseAssert "no rows for the values of " & subject

proc rowsRead(st: Session, subject: string): seq[string] =
  ## The tables that the rows of the subject read, alone.
  startRecording()
  discard st.db.query(int64, sqlOf("select 1 from ") & sourceOf(subject))
  stopRecording()

proc readOf(st: Session, v: Value): seq[string] =
  ## The tables that working out the value reads, for every row of its subject (and its item found, if it has one).
  startRecording()
  if v.item.isSome:
    try:
      discard v.item.get.find(st, "nothing")
    except StoreError:
      discard # (what it reads to find none is read all the same)
    let rows = v.item.get.rows(1, "item")
    discard st.db.query(
      Option[float],
      sqlOf("select (select ") & v.sql & " from " & rows & ") from " &
        sourceOf(v.subject),
    )
  else:
    discard st.db.query(
      Option[float], sqlOf("select ") & v.sql & " from " & sourceOf(v.subject)
    )
  stopRecording()

suite "what reads the work of the tasks says what it reads":
  teardown:
    useTestCache()

  test "each value reads only the tables it declares":
    let st = opened("declared-values")
    defer:
      st.close()
    for v in extensions.get(valuePoint):
      let read = st.readOf(v).filterIt(it notin st.rowsRead(v.subject))
      # (the rows are the subject's: what a value adds is its own)
      let undeclared = undeclared(read, v.tables)
      check undeclared.len == 0
      if undeclared.len > 0:
        echo v.subject, " ", v.name, ": ", undeclared

  test "each section of the summary reads only the tables it declares (a ride's, with its values')":
    let st = opened("declared-sections")
    defer:
      st.close()
    let up = climbed("declared-sections-climb")
    defer:
      up.close()
    let inRide = extensions.get(valuePoint).filterIt(it.inRide)
    for s in extensions.get(summarySectionPoint):
      let (world, id) =
        case s.subject
        of "activities":
          (st, st.db.scalar(int64, "select id from activity"))
        of "tags":
          (st, st.db.scalar(int64, "select id from tag"))
        of "climbs":
          (up, up.db.scalar(int64, "select min(sector_id) from climb"))
        of "segments":
          (up, up.db.scalar(int64, "select min(sector_id) from segment"))
        else:
          (st, 1'i64)
      startRecording()
      var pieces = 0
      world.reading:
        pieces = s.read(world, extensions, id).len
      let read = stopRecording()
      if s.subject in ["climbs", "segments"]:
        check pieces > 0 # (what it reads to show nothing is not all that it reads)
      var declared = s.tables
      if s.subject == "activities":
        for v in inRide:
          declared.add v.tables
      for k in extensions.get(sectorKindPoint):
        declared.add k.tables
          # (what describes a sector of each kind: `SectorKind.tables`)
      let undeclared = undeclared(read, declared)
      check undeclared.len == 0
      if undeclared.len > 0:
        echo s.subject, " ", s.name, ": ", undeclared

  test "each picture shown over a summary (a small map) reads only the tables it declares":
    let st = climbed("declared-insets")
    defer:
      st.close()
    let insets = extensions.get(summaryInsetPoint)
    check insets.len > 0
    for i in insets:
      let ids =
        if i.subject == "activities":
          st.db.query(int64, "select id from activity")
        elif i.subject == "climbs":
          st.db.query(int64, "select sector_id from climb")
        else:
          st.db.query(int64, "select sector_id from segment")
      check ids.len > 0 # (there is one to draw)
      startRecording()
      st.reading:
        discard i.draw(st, ids[0], some(@[1'i64]), 1.0, 60, 12)
      let undeclared = undeclared(stopRecording(), i.tables).filterIt(
          it notin ["SpatialIndex", "geometry_columns"]
        ) # (SpatiaLite's own, by which it looks up a place)
      check undeclared.len == 0
      if undeclared.len > 0:
        echo i.subject, " ", i.name, ": ", undeclared

  test "each criterion of another package reads only the tables it declares":
    let st = opened("declared-criteria")
    defer:
      st.close()
    for c in extensions.get(activityCriterionPoint):
      startRecording()
      var condition = sqlOf("1")
      try:
        condition = c.resolve(st, @["farellones"]).condition
      except StoreError:
        discard # (what it reads to find nothing is read all the same)
      discard st.db.query(
        int64,
        sqlOf("select a.id from activity a join file f on f.id = a.file_id where ") &
          condition,
      )
      let read = stopRecording().filterIt(it notin st.rowsRead("activities"))
      let undeclared = undeclared(read, c.tables)
      check undeclared.len == 0
      if undeclared.len > 0:
        echo c.doc.names[0], ": ", undeclared

proc writtenBy(st: Session): seq[tuple[task: string, unkept: seq[string]]] =
  ## Each task run in turn: the tables it wrote and does not keep (SpatiaLite's own, which it writes with a geometry,
  ## left out).
  let ctx = quietContext(testGlobals(st.path))
  for t in inOrder(extensions.get(upkeepPoint)):
    startRecording()
    try:
      discard t.run(st, ctx)
    except StoreError, DownloadError:
      discard # (what it wrote before it stopped was written all the same)
    let written = recordedWrites()
    discard stopRecording()
    let unkept = written.filterIt(
      it notin t.keeps and not it.startsWith("idx_") and it != "geometry_columns_time"
    )
    if unkept.len > 0:
      result.add (t.name, unkept)

suite "a task says what it writes":
  teardown:
    useTestCache()

  test "each task writes only the tables it keeps: a ride with heart rate":
    let st = unworked("written")
    defer:
      st.close()
    let unkept = st.writtenBy
    check unkept.len == 0
    if unkept.len > 0:
      echo unkept

  test "each task writes only the tables it keeps: rides up a climb":
    let st = fresh("written-climb")
    defer:
      st.close()
    for k in 0 ..< 3:
      st.addRide("default", "r" & $k, 1000 + k * 100_000, 5.0, eastbound(5.0))
    let unkept = st.writtenBy
    check unkept.len == 0
    if unkept.len > 0:
      echo unkept
