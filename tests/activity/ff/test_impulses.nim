import std/[options, os, sequtils, strutils, unittest]
import nimchoo/core/[errors, extension, globals, line]
import nimchoo/pkg/library/bytes/bytes
import nimchoo/pkg/library/editable/editable
import nimchoo/pkg/library/time/time
import nimchoo/pkg/library/warnings/warnings
import nimchoo/pkg/resource/db/[statement, store]
import nimchoo/pkg/format/fit/load
import nimchoo/pkg/spine/importer/[importer, retired]
import nimchoo/pkg/spine/series/step
import nimchoo/pkg/spine/user/[made, session]
import nimchoo/pkg/spine/user/command as userCommand
import nimchoo/pkg/registry/subject/steps
import nimchoo/pkg/activity/ff/[calc, command, impulses, models, params]
import nimchoo/pkg/activity/tags/tag
from nimchoo/registry import allAccess, allFragments, extensions, newAllAccess
import ../../support/[arrays, choochoo, rooms, shims, testglobals]

const
  profilePath = sdkProfile
  ride = testSource / "personal/2018-08-27-rec.fit"

let p = loadProfile(profilePath)
let dir = getTempDir() / "nch-test-model"

proc fresh(name: string): string =
  createDir(dir)
  result = dir / name & ".db"
  removeFile(result)

proc open(path: string, user = ""): Session =
  openSession(
    path,
    allFragments,
    (if user.len > 0: some(user) else: none(string)),
    access = allAccess,
    extensions = extensions,
  )

proc importRide(s: Session, name = "ride.fit"): ImportResult =
  var ws: seq[Warning]
  s.importFile(p, name, readBytes(ride), ws, @[seriesStep])

proc q(s: Session, sqlText: string, T: typedesc): T =
  s.db.scalar(T, sqlText)

proc setFthr(s: Session, fthr: int) =
  s.db.execute(
    """insert into user_profile(user_id, fthr_bpm) values (:userId, :fthr)
    on conflict(user_id) do update set fthr_bpm = excluded.fthr_bpm""",
    userId = s.userId,
    fthr = fthr,
  )

proc pattern(text: string): TagPattern =
  parsePattern(text).pattern.get

proc named(ms: seq[Model]): seq[string] =
  ms.mapIt(it.name)

suite "model: the models in the database":
  test "a new database has the default model, as the program defines it, selected":
    let s = open(fresh("default"))
    defer:
      s.close()
    let ms = loadModels(s.db)
    check ms.len == 1
    var d = defaultModel()
    d.id = ms[0].id
    check ms[0] == d
    check findModel(s.db, "default").isSome and findModel(s.db, "nope").isNone
    check findModel(s.db, "DEFAULT").isSome # (case aside, as tags)
    check selectedModels(s.db, s.userId).named == @["default"]
    let bob = makeUser(s, extensions.get(userMadePoint), "bob")
    check selectedModels(s.db, bob).named == @["default"] # (a new user has it too)
  test "a new user is given default, made again if it was deleted, and a renamed one is left alone":
    let s = open(fresh("newuser"))
    defer:
      s.close()
    s.db.execute("update ff_model set name = 'mine', folded = 'mine'")
    let bob = makeUser(s, extensions.get(userMadePoint), "bob")
    check loadModels(s.db).named == @["default", "mine"]
    check selectedModels(s.db, bob).named == @["default"]
    check selectedModels(s.db, s.userId).named == @["mine"] # (the first user keeps it)
    s.db.execute("delete from ff_model")
    let carol = makeUser(s, extensions.get(userMadePoint), "carol")
    check selectedModels(s.db, carol).named == @["default"]
  test "a model is added, with its patterns; a name is used once, case and accents aside; bad values are refused":
    let s = open(fresh("add"))
    defer:
      s.close()
    var m = defaultModel()
    m.name = "flat"
    m.gamma = 1
    m.patterns = @[pattern("sport:cycling*"), pattern("bike:*")]
    discard insertModel(s.db, m)
    let got = findModel(s.db, "flat").get
    check got.gamma == 1
    check got.patterns == @[pattern("bike:*"), pattern("sport:cycling*")]
    m.name = "FLÁT"
    expect StoreError:
      discard insertModel(s.db, m)
    m.name = "bad"
    m.zero = 6
    expect StoreError:
      discard insertModel(s.db, m)
    check loadModels(s.db).len == 2
    check selectedModels(s.db, s.userId).named == @["default"] # (not selected)
  test "the steps: names, within the selection, the selection added":
    let s = open(fresh("search"))
    defer:
      s.close()
    for name in ["cycling:easy", "cycling:hard", "running"]:
      var m = defaultModel()
      m.name = name
      discard insertModel(s.db, m)
    check searchModels(s.db, s.userId, @[], amEvery, false).named ==
      @["cycling:easy", "cycling:hard", "default", "running"]
    check searchModels(s.db, s.userId, @[pattern("cycling:*")], amEvery, false).named ==
      @["cycling:easy", "cycling:hard"]
    check searchModels(
      s.db, s.userId, @[pattern("Cycling:H*"), pattern("run*")], amEvery, false
    ).named == @["cycling:hard", "running"]
    check searchModels(s.db, s.userId, @[pattern("cycling:*")], amEvery, true).named ==
      @["cycling:easy", "cycling:hard", "default"]
    check searchModels(s.db, s.userId, @[pattern("*")], amSelection, false).named ==
      @["default"]
    replaceModelSelection(
      s.db,
      s.userId,
      searchModels(s.db, s.userId, @[pattern("r*")], amEvery, false).mapIt(it.id),
    )
    check selectedModels(s.db, s.userId).named == @["running"]

proc defaultM(s: Session): Model =
  findModel(s.db, "default").get

suite "model: impulses, worked out when wanted":
  test "importing makes no impulse, with or without an FTHR; the heart rate is stored":
    let s = open(fresh("import"))
    defer:
      s.close()
    s.setFthr(154)
    let r = s.importRide()
    check r.extras.len == 1
    check s.q("select n_readings from series where reading = 'heart_rate'", int) == 2099
    check s.q("select count(*) from impulse", int) == 0
  test "when wanted they are worked out; asking again does nothing":
    let s = open(fresh("wanted"))
    defer:
      s.close()
    s.setFthr(154)
    discard s.importRide()
    check calculateMissing(s.db, s.userId, s.defaultM) ==
      Calculated(activities: 1, stretches: 1)
    check s.q("select count(*) from impulse", int) == 1
    check calculateMissing(s.db, s.userId, s.defaultM) == Calculated()
  test "close to the original's algorithm, but for the pauses, which count for nothing":
    let s = open(fresh("original"))
    defer:
      s.close()
    s.setFthr(154)
    discard s.importRide()
    proc total(): float =
      s.db.execute("delete from impulse")
      discard calculateMissing(s.db, s.userId, s.defaultM)
      s.q("select sum(value_per_10s) from impulse", float)

    check abs(total() - 63.79) < 0.01
    # the original counts a pause of up to a minute, and gives 72.53 on its 10-second grid (this is exact: within 1%)
    s.db.execute("delete from ride_break")
    check abs(total() - 72.53) / 72.53 < 0.01
  test "no FTHR, no impulse; with one given later, the existing activities get theirs":
    let s = open(fresh("later"))
    defer:
      s.close()
    discard s.importRide()
    check calculateMissing(s.db, s.userId, s.defaultM) == Calculated()
    s.setFthr(154)
    check calculateMissing(s.db, s.userId, s.defaultM) ==
      Calculated(activities: 1, stretches: 1)
  test "an activity with no heart rate has no impulse":
    let s = open(fresh("nohr"))
    defer:
      s.close()
    s.setFthr(154)
    discard s.importRide()
    s.db.execute("delete from series where reading = 'heart_rate'")
    check calculateMissing(s.db, s.userId, s.defaultM) == Calculated()
  test "a changed FTHR deletes that user's impulses (only theirs), an unchanged one does not":
    let path = fresh("trigger")
    let a = open(path)
    a.db.execute("insert into user(name) values ('bob')")
    a.setFthr(154)
    discard a.importRide()
    discard calculateMissing(a.db, a.userId, a.defaultM)
    a.close()
    let b = open(path, "bob")
    defer:
      b.close()
    b.setFthr(150)
    discard b.importRide("bobs.fit")
    discard calculateMissing(b.db, b.userId, b.defaultM)
    check b.q("select count(*) from impulse", int) == 2
    b.setFthr(150)
    check b.q("select count(*) from impulse", int) == 2 # (unchanged)
    b.setFthr(160)
    check b.q("select count(*) from impulse", int) == 1
    check b.q(
      "select count(*) from impulse i join activity a on a.id = i.activity_id join file f on f.id = a.file_id join user u on u.id = f.user_id where u.name = 'default'",
      int,
    ) == 1
    b.db.execute(
      "update user_profile set fthr_bpm = null where user_id = :userId",
      userId = b.userId,
    )
    check b.q("select count(*) from impulse", int) == 1
  test "a retired activity's impulses are deleted by a changed FTHR or zones too, as it may come back":
    let s = open(fresh("retired"))
    defer:
      s.close()
    s.setFthr(154)
    discard s.importRide()
    let ride = s.db.query(ActivityId, "select id from activity")
    for change in [0, 1]:
      discard calculateMissing(s.db, s.userId, s.defaultM)
      check s.q("select count(*) from impulse", int) == 1
      check s.setRetired(ride, true).len == 1
      if change == 0:
        s.setFthr(170)
      else:
        s.db.execute(
          "insert into user_zone(user_id, n, upper_pct) values (:user, 1, 60)",
          user = s.userId,
        )
      check s.q("select count(*) from impulse", int) == 0
      check s.setRetired(ride, false).len == 1

  test "a higher FTHR means less impulse":
    let s = open(fresh("higher"))
    defer:
      s.close()
    discard s.importRide()
    s.setFthr(150)
    discard calculateMissing(s.db, s.userId, s.defaultM)
    let low = s.q("select sum(value_per_10s) from impulse", float)
    s.setFthr(170)
    discard calculateMissing(s.db, s.userId, s.defaultM)
    check s.q("select sum(value_per_10s) from impulse", float) < low
  test "each model has its own, and they go with their activity and their model":
    let s = open(fresh("cascade"))
    defer:
      s.close()
    s.setFthr(154)
    discard s.importRide()
    var m = defaultModel()
    m.name = "other"
    let other = insertModel(s.db, m)
    check s.q("select count(*) from impulse", int) == 0
    discard calculateMissing(s.db, s.userId, s.defaultM)
    check calculateMissing(s.db, s.userId, findModel(s.db, "other").get) ==
      Calculated(activities: 1, stretches: 1)
    check s.q("select count(*) from impulse", int) == 2
    deleteModels(s.db, @[other])
    check s.q("select count(*) from impulse", int) == 1
    s.db.execute("delete from activity_all")
    check s.q("select count(*) from impulse", int) == 0
  test "the faults of the sensor in the heart rate are said once an activity, whatever the models":
    let s = open(fresh("faults"))
    defer:
      s.close()
    s.setFthr(154)
    discard s.importRide()
    let (id, start) =
      s.db.queryOne(tuple[id, start: int64], "select id, start_epoch from activity").get
    s.db.execute("delete from series where reading = 'heart_rate'")
    var noise: seq[(UnixTime, int)]
    for k in 0 .. 2000:
      noise.add (UnixTime(start + k), 242 + k mod 4) # (a strap's digital noise)
    s.db.putHeart(id, noise)
    var m = defaultModel()
    m.name = "other"
    m.id = insertModel(s.db, m)
    let said = ensureImpulses(s, @[s.defaultM, m])
    check said.len == 1
    check "2,001 heart-rate readings that do not change ignored: a fault of the sensor?" in
      said[0].text
    check ensureImpulses(s, @[s.defaultM, m]).len == 0 # (said when worked out)
    check faultsLine(0, 3).text == "3 heart-rate spikes ignored: a fault of the sensor?"
    check faultsLine(0, 1).text == "1 heart-rate spike ignored: a fault of the sensor?"
    check faultsLine(1200, 3).text ==
      "1,200 heart-rate readings that do not change and 3 spikes ignored: a fault of the sensor?"
  test "an edit that changes the impulse deletes the model's impulses; one that does not keeps them":
    let s = open(fresh("edit"))
    defer:
      s.close()
    s.setFthr(154)
    discard s.importRide()
    var m = defaultModel()
    m.name = "other"
    m.id = insertModel(s.db, m)
    discard calculateMissing(s.db, s.userId, m)
    var n = m
    n.fitnessDecayD = 20
    n.patterns = @[pattern("sport:*")]
    updateModel(s.db, m, n)
    check s.q("select count(*) from impulse", int) == 1
    var o = n
    o.gamma = 3
    updateModel(s.db, n, o)
    check s.q("select count(*) from impulse", int) == 0
    check findModel(s.db, "other").get == o
  test "the patterns choose which impulses count":
    let s = open(fresh("patterns"))
    defer:
      s.close()
    s.setFthr(154)
    discard s.importRide()
    var m = s.defaultM
    discard calculateMissing(s.db, s.userId, m)
    check userLumps(s.db, s.userId, m).len == 1
    m.patterns = @[pattern("sport:cycling*")]
    check userLumps(s.db, s.userId, m).len == 1 # (the ride's sport is cycling)
    s.db.execute(
      "insert into ff_model_pattern(model_id, pattern) values (:id, 'x')", id = m.id
    )
    check userLumps(s.db, s.userId, m).len == 0 # (no tag matches "x")

suite "nch ff":
  test "the table":
    let s = open(fresh("list"))
    defer:
      s.close()
    var m = defaultModel()
    m.name = "flat"
    m.patterns = @[pattern("sport:cycling*")]
    check table(modelKind(), @[s.defaultM, m], @[true, false], 200).lines.mapIt(
      it.line.text
    ) ==
      @[
        "model    gamma  zero  one  fitness decay  fatigue decay  fitness scale  fatigue scale  tags",
        "default      2     1    6            42d             7d              1              5",
        "flat         2     1    6            42d             7d              1              5  sport:cycling*",
      ]
  test "add, from default or a base; nothing is worked out yet; a name is taken once":
    let db = fresh("addcmd")
    let s = open(db)
    s.setFthr(154)
    discard s.importRide()
    s.close()
    let g = testGlobals(db)
    check command.run(g, @["--add", "flat", "--base", "default", "--gamma", "1"]) ==
      exitOk
    check command.run(
      g, @["--add", "flatter", "--base", "flat", "--zero", "2", "--tags", "sport:*"]
    ) == exitOk
    let t = open(db)
    defer:
      t.close()
    let f = findModel(t.db, "flatter").get
    check f.gamma == 1 and f.zero == 2 and f.patterns == @[pattern("sport:*")]
    check t.q("select count(*) from impulse", int) == 0
    check command.run(g, @["--add", "Flat", "--base", "default"]) == exitFailure
      # the name is taken
    check command.run(g, @["--add", "bad", "--base", "default", "--zero", "9"]) ==
      exitFailure # (zero is not below one)
    check command.run(g, @["--add", "x", "--base", "nope"]) == exitFailure
    # a search that finds none keeps the selection
    let chosen = selectedModels(t.db, t.userId).mapIt(it.name)
    check chosen.len > 0
    check command.run(g, @["--names", "nowhere", "--select"]) == exitFailure
    check selectedModels(t.db, t.userId).mapIt(it.name) == chosen
    check command.run(g, @["--add", "a b"]) == exitUsage # (not a name)
    check command.run(g, @["--gamma", "9"]) == exitUsage
      # (a value with no --add or --edit)
    check command.run(g, @["--add", "y", "--names", "x"]) == exitUsage
    check command.run(g, @["--add", "y", "--select"]) == exitUsage
    check command.run(g, @["--add", "z", "--gamma", "3"]) == exitUsage # (no --base)
    check loadModels(t.db).len == 3
    check command.run(g, @[]) == exitOk
  test "edit and rename, default too":
    let db = fresh("editcmd")
    let g = testGlobals(db)
    check command.run(g, @["--add", "mine", "--base", "default"]) == exitOk
    check command.run(g, @["--edit", "MINE", "--fatigue-decay", "10d", "--tags"]) ==
      exitOk
    check command.run(g, @["--edit", "mine", "--rename", "yours"]) == exitOk
    check command.run(g, @["--edit", "yours", "--rename", "default"]) == exitFailure
    check command.run(g, @["--edit", "default", "--gamma", "3"]) == exitOk
    check command.run(g, @["--edit", "yours"]) == exitUsage # (nothing to change)
    check command.run(g, @["--edit", "nope", "--gamma", "3"]) == exitFailure
    let t = open(db)
    defer:
      t.close()
    check findModel(t.db, "yours").get.fatigueDecayD == 10
    check findModel(t.db, "mine").isNone
    check findModel(t.db, "default").get.gamma == 3
  test "the selection, and deleting what is listed, default too":
    let db = fresh("deletecmd")
    let g = testGlobals(db)
    for name in ["a:1", "a:2", "b"]:
      check command.run(g, @["--add", name, "--base", "default"]) == exitOk
    check command.run(g, @["--names", "a:*", "--also", "--select"]) == exitOk
    let t = open(db)
    defer:
      t.close()
    check selectedModels(t.db, t.userId).named == @["a:1", "a:2", "default"]
    check command.run(g, @["--names", "a:*", "--delete", "--no"]) == exitFailure
      # (--no: nothing deleted)
    check loadModels(t.db).len == 4
    check command.run(g, @["--within", "--names", "a:*", "--delete", "-y"]) == exitOk
    check loadModels(t.db).named == @["b", "default"]
    check command.run(g, @["--names", "default", "--delete", "-y"]) == exitOk
    check loadModels(t.db).named == @["b"]
    check selectedModels(t.db, t.userId).len == 0
    check command.run(g, @["--names", "a:*", "--delete", "--select"]) == exitUsage
    check command.run(g, @["--all", "--names", "b"]) == exitUsage

suite "nch users: the FTHR and the impulses":
  test "setting it works nothing out; changing it deletes the impulses; clearing it deletes them":
    let db = fresh("usercmd")
    let s = open(db)
    discard s.importRide()
    s.close()
    check userCommand.run(testGlobals(db), @["--edit", "default", "--fthr", "154"]) ==
      exitOk
    let t = open(db)
    check t.q("select count(*) from impulse", int) == 0
    discard calculateMissing(t.db, t.userId, t.defaultM)
    check t.q("select count(*) from impulse", int) == 1
    t.close()
    check userCommand.run(testGlobals(db), @["--edit", "default", "--fthr", "160"]) ==
      exitOk
    let u = open(db)
    check u.q("select count(*) from impulse", int) == 0
    discard calculateMissing(u.db, u.userId, u.defaultM)
    u.close()
    check userCommand.run(testGlobals(db), @["--edit", "default", "--clear-fthr"]) ==
      exitOk
    let v = open(db)
    defer:
      v.close()
    check v.q("select count(*) from impulse", int) == 0
    check v.q("select n_readings from series where reading = 'heart_rate'", int) == 2099
      # (the heart rate stays)
  test "changing the zones deletes the impulses; setting the same ones, or clearing the default, does not":
    let db = fresh("userzones")
    let s = open(db)
    s.setFthr(154)
    discard s.importRide()
    discard calculateMissing(s.db, s.userId, s.defaultM)
    let before = s.q("select sum(value_per_10s) from impulse", float)
    s.close()
    proc count(): int =
      let t = open(db)
      defer:
        t.close()
      t.q("select count(*) from impulse", int)

    check userCommand.run(testGlobals(db), @["--edit", "default", "--clear-zones"]) ==
      exitOk
    check count() == 1
    check userCommand.run(
      testGlobals(db), @["--edit", "default", "--zones", "60,70,80,90,110"]
    ) == exitOk
    check count() == 0
    let t = open(db)
    discard calculateMissing(t.db, t.userId, t.defaultM)
    check t.q("select sum(value_per_10s) from impulse", float) > before
      # (lower edges: more impulse)
    t.close()
    check userCommand.run(
      testGlobals(db), @["--edit", "default", "--zones", "60,70,80,90,110"]
    ) == exitOk
    check count() == 1
  test "making a user with an FTHR":
    let db = fresh("usernew")
    check userCommand.run(testGlobals(db), @["--add", "bob", "--fthr", "150"]) == exitOk
