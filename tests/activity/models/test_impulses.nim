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
import nimchoo/pkg/activity/models/[calc, command, curve, impulses, models, params]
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

proc models(s: Session, which = everyOne()): seq[string] =
  load(s.db, s.userId, Model, which).mapIt(it.name)

proc impulses(s: Session): seq[string] =
  load(s.db, s.userId, Impulse).mapIt(it.name)

proc model(s: Session, name: string): Model =
  find(s.db, s.userId, Model, name).get

proc defaultI(s: Session): Impulse =
  find(s.db, s.userId, Impulse, "default").get

proc another(s: Session, name = "other", gamma = 2.0): Impulse =
  ## Another impulse of the user.
  var i = startingImpulse()
  i.name = name
  i.gamma = gamma
  i.selected = false
  s.db.insert(s.userId, i)
  find(s.db, s.userId, Impulse, name).get

suite "the impulses and the models in the database":
  test "every user has their own of what everyone starts with, selected":
    let path = fresh("start")
    let s = open(path)
    let bob = makeUser(s, extensions.get(userMadePoint), "bob")
    for user in [s.userId, bob]:
      let i = load(s.db, user, Impulse)
      check i.len == 1 and i[0].selected and i[0].name == "default" and
        sameValues(i[0], startingImpulse())
      let m = load(s.db, user, Model, selectedOnes())
      check m.mapIt((it.name, it.impulse, it.decayD)) ==
        @[("fatigue", "default", 7.0), ("fitness", "default", 42.0)]
    s.db.delete(load(s.db, s.userId, Impulse))
    check s.impulses.len == 0 and s.models.len == 0 # (its models go with it)
    s.close()
    let b = open(path, "bob")
    check b.models.len == 2
    b.db.execute("delete from user where name = 'bob'")
    check b.q("select count(*) from model", int) == 0 and
      b.q("select count(*) from impulse", int) == 0
    b.close()
  test "a model is added, with its patterns; a name is used once, case and accents aside; bad values are refused":
    let s = open(fresh("add"))
    defer:
      s.close()
    var m = Model(name: "flat", impulse: "DEFAULT", decayD: 3)
    m.patterns = @[pattern("sport:cycling*"), pattern("bike:*")]
    s.db.insert(s.userId, m)
    let got = s.model("Flat")
    check got.impulse == "default" and got.decayD == 3 and not got.selected
    check got.patterns == @[pattern("bike:*"), pattern("sport:cycling*")]
    m.name = "FLÁT"
    expect StoreError:
      s.db.insert(s.userId, m)
    m.name = "bad"
    m.decayD = 0
    expect StoreError:
      s.db.insert(s.userId, m)
    m.decayD = 1
    m.impulse = "nonesuch"
    expect StoreError:
      s.db.insert(s.userId, m)
    var i = startingImpulse()
    i.name = "bad"
    i.zero = 6
    expect StoreError:
      s.db.insert(s.userId, i)
    check s.models.len == 3
  test "a model cannot be made from another user's impulse":
    let s = open(fresh("others"))
    defer:
      s.close()
    let bob = makeUser(s, extensions.get(userMadePoint), "bob")
    discard s.another("mine")
    expect StoreError:
      s.db.insert(bob, Model(name: "x", impulse: "mine", decayD: 1))
    expect StoreError:
      s.db.execute(
        "update model set impulse_id = (select id from impulse where name = 'mine') where user_id = :bob",
        bob = bob,
      )
  test "the steps: names, within the selection, the selection added":
    let s = open(fresh("search"))
    defer:
      s.close()
    for name in ["cycling:easy", "cycling:hard", "running"]:
      s.db.insert(s.userId, Model(name: name, impulse: "default", decayD: 1))
    check s.models == @["cycling:easy", "cycling:hard", "fatigue", "fitness", "running"]
    check s.models(foundBy(@[pattern("Cycling:H*"), pattern("run*")], amEvery, false)) ==
      @["cycling:hard", "running"]
    check s.models(foundBy(@[pattern("cycling:*")], amEvery, true)) ==
      @["cycling:easy", "cycling:hard", "fatigue", "fitness"]
    check s.models(foundBy(@[pattern("*")], amSelection, false)) ==
      @["fatigue", "fitness"]
    selectOnly(s.db, s.userId, @[s.model("running")])
    check s.models(selectedOnes()) == @["running"]

suite "model: impulses, worked out when wanted":
  test "importing makes no impulse, with or without an FTHR; the heart rate is stored":
    let s = open(fresh("import"))
    defer:
      s.close()
    s.setFthr(154)
    let r = s.importRide()
    check r.extras.len == 1
    check s.q("select n_readings from series where reading = 'heart_rate'", int) == 2099
    check s.q("select count(*) from impulse_lump", int) == 0
  test "when wanted they are worked out; asking again does nothing":
    let s = open(fresh("wanted"))
    defer:
      s.close()
    s.setFthr(154)
    discard s.importRide()
    check calculateMissing(s.db, s.userId, s.defaultI) ==
      Calculated(activities: 1, stretches: 1)
    check s.q("select count(*) from impulse_lump", int) == 1
    check calculateMissing(s.db, s.userId, s.defaultI) == Calculated()
  test "close to the original's algorithm, but for the pauses, which count for nothing":
    let s = open(fresh("original"))
    defer:
      s.close()
    s.setFthr(154)
    discard s.importRide()
    proc total(): float =
      s.db.execute("delete from impulse_lump")
      discard calculateMissing(s.db, s.userId, s.defaultI)
      s.q("select sum(value_per_10s) from impulse_lump", float)

    check abs(total() - 63.79) < 0.01
    # the original counts a pause of up to a minute, and gives 72.53 on its 10-second grid (this is exact: within 1%)
    s.db.execute("delete from ride_break")
    check abs(total() - 72.53) / 72.53 < 0.01
  test "no FTHR, no impulse; with one given later, the existing activities get theirs":
    let s = open(fresh("later"))
    defer:
      s.close()
    discard s.importRide()
    check calculateMissing(s.db, s.userId, s.defaultI) == Calculated()
    s.setFthr(154)
    check calculateMissing(s.db, s.userId, s.defaultI) ==
      Calculated(activities: 1, stretches: 1)
  test "an activity with no heart rate has no impulse":
    let s = open(fresh("nohr"))
    defer:
      s.close()
    s.setFthr(154)
    discard s.importRide()
    s.db.execute("delete from series where reading = 'heart_rate'")
    check calculateMissing(s.db, s.userId, s.defaultI) == Calculated()
  test "a changed FTHR deletes that user's impulses (only theirs), an unchanged one does not":
    let path = fresh("trigger")
    let a = open(path)
    discard makeUser(a, extensions.get(userMadePoint), "bob")
    a.setFthr(154)
    discard a.importRide()
    discard calculateMissing(a.db, a.userId, a.defaultI)
    a.close()
    let b = open(path, "bob")
    defer:
      b.close()
    b.setFthr(150)
    discard b.importRide("bobs.fit")
    discard calculateMissing(b.db, b.userId, b.defaultI)
    check b.q("select count(*) from impulse_lump", int) == 2
    b.setFthr(150)
    check b.q("select count(*) from impulse_lump", int) == 2 # (unchanged)
    b.setFthr(160)
    check b.q("select count(*) from impulse_lump", int) == 1
    check b.q(
      "select count(*) from impulse_lump i join activity a on a.id = i.activity_id join file f on f.id = a.file_id join user u on u.id = f.user_id where u.name = 'default'",
      int,
    ) == 1
    b.db.execute(
      "update user_profile set fthr_bpm = null where user_id = :userId",
      userId = b.userId,
    )
    check b.q("select count(*) from impulse_lump", int) == 1
  test "a retired activity's impulses are deleted by a changed FTHR or zones too, as it may come back":
    let s = open(fresh("retired"))
    defer:
      s.close()
    s.setFthr(154)
    discard s.importRide()
    let ride = s.db.query(ActivityId, "select id from activity")
    for change in [0, 1]:
      discard calculateMissing(s.db, s.userId, s.defaultI)
      check s.q("select count(*) from impulse_lump", int) == 1
      check s.setRetired(ride, true).len == 1
      if change == 0:
        s.setFthr(170)
      else:
        s.db.execute(
          "insert into user_zone(user_id, n, upper_pct) values (:user, 1, 60)",
          user = s.userId,
        )
      check s.q("select count(*) from impulse_lump", int) == 0
      check s.setRetired(ride, false).len == 1

  test "a higher FTHR means less impulse":
    let s = open(fresh("higher"))
    defer:
      s.close()
    discard s.importRide()
    s.setFthr(150)
    discard calculateMissing(s.db, s.userId, s.defaultI)
    let low = s.q("select sum(value_per_10s) from impulse_lump", float)
    s.setFthr(170)
    discard calculateMissing(s.db, s.userId, s.defaultI)
    check s.q("select sum(value_per_10s) from impulse_lump", float) < low
  test "each impulse has its own, and they go with their activity and their impulse; models share them":
    let s = open(fresh("cascade"))
    defer:
      s.close()
    s.setFthr(154)
    discard s.importRide()
    let other = s.another
    discard calculateMissing(s.db, s.userId, s.defaultI)
    check calculateMissing(s.db, s.userId, other) ==
      Calculated(activities: 1, stretches: 1)
    check s.q("select count(*) from impulse_lump", int) == 2 # (and not one a model)
    check lumpsOf(s.db, s.model("fitness")) == lumpsOf(s.db, s.model("fatigue")) and
      lumpsOf(s.db, s.model("fitness")).len == 1
    s.db.delete(@[other])
    check s.q("select count(*) from impulse_lump", int) == 1
    s.db.execute("delete from activity_all")
    check s.q("select count(*) from impulse_lump", int) == 0
  test "the faults of the sensor in the heart rate are said once an activity, whatever the impulses":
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
    discard s.another
    let said = ensureImpulses(s)
    check s.q("select count(*) from impulse_lump", int) == 2
    check said.len == 1
    check "2,001 heart-rate readings that do not change ignored: a fault of the sensor?" in
      said[0].text
    check ensureImpulses(s).len == 0 # (said when worked out)
    check faultsLine(0, 3).text == "3 heart-rate spikes ignored: a fault of the sensor?"
    check faultsLine(0, 1).text == "1 heart-rate spike ignored: a fault of the sensor?"
    check faultsLine(1200, 3).text ==
      "1,200 heart-rate readings that do not change and 3 spikes ignored: a fault of the sensor?"
  test "an edit of an impulse's value deletes what it gave; a new name, or an edit of a model, keeps it":
    let s = open(fresh("edit"))
    defer:
      s.close()
    s.setFthr(154)
    discard s.importRide()
    discard ensureImpulses(s)
    let m = s.model("fitness")
    var n = m
    n.decayD = 20
    n.patterns = @[pattern("sport:*")]
    update(s.db, s.userId, m, n)
    check s.model("fitness") == n
    let i = s.defaultI
    var j = i
    j.name = "mine"
    update(s.db, s.userId, i, j)
    check s.q("select count(*) from impulse_lump", int) == 1
    check s.model("fitness").impulse == "mine"
    var k = j
    k.gamma = 3
    update(s.db, s.userId, j, k)
    check s.q("select count(*) from impulse_lump", int) == 0
    check find(s.db, s.userId, Impulse, "mine").get == k
  test "the patterns choose which impulses count":
    let s = open(fresh("patterns"))
    defer:
      s.close()
    s.setFthr(154)
    discard s.importRide()
    discard ensureImpulses(s)
    var m = s.model("fitness")
    s.db.addTag(s.q("select id from activity", int64), "sport:cycling:road")
    for (tag, n) in [("sport:cycling*", 1), ("x", 0)]:
      var changed = m
      changed.patterns = @[pattern(tag)]
      update(s.db, s.userId, m, changed)
      check lumpsOf(s.db, m).len == n

proc ff(g: Globals, args: varargs[string]): int =
  runOf[Model](g, @args)

proc imp(g: Globals, args: varargs[string]): int =
  runOf[Impulse](g, @args)

suite "nch models and nch impulses":
  test "the tables":
    let models = startingModels()
    check table(kindOf(Model), models, @[false, false], 200).lines.mapIt(it.line.text) ==
      @[
        "model    impulse  decay  tags", "fitness  default    42d",
        "fatigue  default     7d",
      ]
    check table(
      kindOf(Impulse),
      @[startingImpulse()],
      @[false],
      200,
      @[(heading: "models", cells: @[plain("fatigue, fitness")])],
    ).lines
      .mapIt(it.line.text) ==
      @[
        "impulse  gamma  zero  one  models",
        "default      2     1    6  fatigue, fitness",
      ]
  test "add, with every value or a base; nothing is worked out yet; a name is taken once":
    let db = fresh("addcmd")
    let s = open(db)
    s.setFthr(154)
    discard s.importRide()
    s.close()
    let g = testGlobals(db)
    check g.imp("--add", "flat", "--base", "default", "--gamma", "1") == exitOk
    check g.ff("--add", "slow", "--impulse", "FLAT", "--decay", "60d") == exitOk
    check g.ff(
      "--add", "slower", "--base", "slow", "--decay", "90d", "--tags", "sport:*"
    ) == exitOk
    let t = open(db)
    defer:
      t.close()
    let f = t.model("slower")
    check f.impulse == "flat" and f.decayD == 90 and f.patterns == @[pattern("sport:*")] and
      not f.selected
    check t.q("select count(*) from impulse_lump", int) == 0
    check g.ff("--add", "Slow", "--impulse", "flat", "--decay", "60d") == exitOk
      # (nothing to do)
    check g.ff("--add", "Slow", "--impulse", "flat", "--decay", "61d") == exitFailure
      # the name is taken
    check g.ff("--add", "x", "--impulse", "nope", "--decay", "1d") == exitFailure
    check g.imp("--add", "bad", "--base", "default", "--zero", "9") == exitFailure
      # (zero is not below one)
    check g.ff("--add", "x", "--base", "nope") == exitFailure
    check g.ff("--add", "z", "--decay", "3d") == exitUsage # (no --base)
    check t.models.len == 4 and t.impulses == @["default", "flat"]
    check g.ff() == exitOk and g.imp() == exitOk
  test "edit and rename, those everyone starts with too":
    let db = fresh("editcmd")
    let g = testGlobals(db)
    check g.ff("--add", "mine", "--base", "fitness") == exitOk
    check g.ff("--edit", "MINE", "--decay", "10d", "--tags") == exitOk
    check g.ff("--edit", "mine", "--rename", "Mine") == exitOk # (its own name)
    check g.ff("--edit", "mine", "--rename", "yours") == exitOk
    check g.ff("--edit", "yours", "--rename", "fitness") == exitFailure
    check g.ff("--edit", "yours", "--impulse", "nope") == exitFailure
    check g.imp("--edit", "default", "--gamma", "3", "--rename", "hard") == exitOk
    check g.ff("--edit", "yours") == exitUsage # (nothing to change)
    check g.ff("--edit", "nope", "--decay", "3d") == exitFailure
    let t = open(db)
    defer:
      t.close()
    check t.model("yours").decayD == 10 and t.model("yours").impulse == "hard"
    check t.models == @["fatigue", "fitness", "yours"]
    check t.impulses == @["hard"]
  test "the selection, and deleting what is listed; an impulse takes its models with it":
    let db = fresh("deletecmd")
    let g = testGlobals(db)
    for name in ["a:1", "a:2", "b"]:
      check g.ff("--add", name, "--base", "fitness") == exitOk
    check g.ff("--names", "a:*", "--also", "--select") == exitOk
    let t = open(db)
    defer:
      t.close()
    check t.models(selectedOnes()) == @["a:1", "a:2", "fatigue", "fitness"]
    check g.ff("--names", "nowhere", "--select") == exitFailure
      # a search that finds none keeps the selection
    check t.models(selectedOnes()).len == 4
    check g.ff("--names", "a:*", "--delete", "--no") == exitFailure
      # (--no: nothing deleted)
    check t.models.len == 5
    check g.ff("--within", "--names", "a:*", "--delete", "-y") == exitOk
    check t.models == @["b", "fatigue", "fitness"]
    check g.imp("--add", "other", "--base", "default") == exitOk
    check g.ff("--edit", "b", "--impulse", "other") == exitOk
    check g.imp("--names", "default", "--delete", "-y") == exitOk
    check t.models == @["b"] and t.impulses == @["other"]

suite "nch users: the FTHR and the impulses":
  test "setting it works nothing out; changing it deletes the impulses; clearing it deletes them":
    let db = fresh("usercmd")
    let s = open(db)
    discard s.importRide()
    s.close()
    check userCommand.run(testGlobals(db), @["--edit", "default", "--fthr", "154"]) ==
      exitOk
    let t = open(db)
    check t.q("select count(*) from impulse_lump", int) == 0
    discard calculateMissing(t.db, t.userId, t.defaultI)
    check t.q("select count(*) from impulse_lump", int) == 1
    t.close()
    check userCommand.run(testGlobals(db), @["--edit", "default", "--fthr", "160"]) ==
      exitOk
    let u = open(db)
    check u.q("select count(*) from impulse_lump", int) == 0
    discard calculateMissing(u.db, u.userId, u.defaultI)
    u.close()
    check userCommand.run(testGlobals(db), @["--edit", "default", "--clear-fthr"]) ==
      exitOk
    let v = open(db)
    defer:
      v.close()
    check v.q("select count(*) from impulse_lump", int) == 0
    check v.q("select n_readings from series where reading = 'heart_rate'", int) == 2099
      # (the heart rate stays)
  test "changing the zones deletes the impulses; setting the same ones, or clearing the default, does not":
    let db = fresh("userzones")
    let s = open(db)
    s.setFthr(154)
    discard s.importRide()
    discard calculateMissing(s.db, s.userId, s.defaultI)
    let before = s.q("select sum(value_per_10s) from impulse_lump", float)
    s.close()
    proc count(): int =
      let t = open(db)
      defer:
        t.close()
      t.q("select count(*) from impulse_lump", int)

    check userCommand.run(testGlobals(db), @["--edit", "default", "--clear-zones"]) ==
      exitOk
    check count() == 1
    check userCommand.run(
      testGlobals(db), @["--edit", "default", "--zones", "60,70,80,90,110"]
    ) == exitOk
    check count() == 0
    let t = open(db)
    discard calculateMissing(t.db, t.userId, t.defaultI)
    check t.q("select sum(value_per_10s) from impulse_lump", float) > before
      # (lower edges: more impulse)
    t.close()
    check userCommand.run(
      testGlobals(db), @["--edit", "default", "--zones", "60,70,80,90,110"]
    ) == exitOk
    check count() == 1
  test "making a user with an FTHR":
    let db = fresh("usernew")
    check userCommand.run(testGlobals(db), @["--add", "bob", "--fthr", "150"]) == exitOk
