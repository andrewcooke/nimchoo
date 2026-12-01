import std/[options, sequtils, strutils, unittest]
import nimchoo/core/line
import nimchoo/packages/ff/[calc, params]
import nimchoo/packages/editable/editable
import nimchoo/packages/subject/[steps, subjects]
import nimchoo/packages/util/args/args
import nimchoo/packages/tags/tag

proc action(args: varargs[string]): Action[Model] =
  let p = parseArgs(@args)
  doAssert p.kind == pkOk, p.problem
  p.params.action

suite "model: the command line":
  test "no arguments: the selection; --names and --all are the criteria, with the steps":
    check action().kind == akList and action().names.len == 0
    let p = parseArgs(@["--names", "cycling:*", "run", "--within", "--select"]).params
    check p.action.kind == akList and p.action.names == @["cycling:*", "run"] and
      p.search == Search(kind: seFound, select: true, among: amSelection)
    check parseArgs(@["--all", "--select"]).params.search ==
      Search(kind: seAll, select: true)
    check parseArgs(@[]).params.search.kind == seSelection
  test "--add with the values given, on default or a base":
    let a = action("--add", "flat")
    check a.kind == akAdd and a.name == "flat" and a.base.isNone and a.given.len == 0
    let q = action(
      "--add", "x", "--base", "flat", "--gamma", "1.5", "--zero", "1", "--one", "5",
      "--max-gap", "30s", "--zones", "60,70,80,90,100", "--fitness-decay", "50d",
      "--fatigue-decay", "9d", "--fitness-scale", "2", "--fatigue-scale", "4", "--tags",
      "sport:cycling*", "bike:*",
    )
    check q.base == some("flat")
    var base = defaultModel()
    base.gamma = 7
    base.fitnessScale = 3
    let m = made(modelKind(), q, base)
    check m.name == "x" and m.gamma == 1.5 and m.one == 5 and m.maxGapS == 30 and
      m.zonesPct == [60.0, 70, 80, 90, 100] and m.fitnessDecayD == 50 and
      m.fatigueDecayD == 9 and m.fitnessScale == 2 and m.fatigueScale == 4 and
      m.patterns.len == 2
    let r = made(modelKind(), action("--add", "y", "--zero", "2"), base)
    check r.gamma == 7 and r.fitnessScale == 3 and r.zero == 2 # (the rest from the base)
  test "--edit changes only what is given; --tags alone clears the patterns":
    var old = defaultModel()
    old.name = "mine"
    old.patterns = @[parsePattern("x").pattern.get]
    let m = edited(modelKind(), action("--edit", "mine", "--gamma", "3", "--tags"), old)
    check m.gamma == 3 and m.zero == old.zero and m.patterns.len == 0 and
      m.name == "mine"
    check edited(modelKind(), action("--edit", "mine", "--rename", "new"), old).name ==
      "new"
  test "durations have their units: 2m is 120 seconds, 36h is 1.5 days":
    let m = made(
      modelKind(),
      action("--add", "x", "--max-gap", "2m", "--fitness-decay", "36h"),
      defaultModel(),
    )
    check m.maxGapS == 120 and m.fitnessDecayD == 1.5
  test "a duration with no unit is the question, the default unit added":
    let q = parseArgs(
      @["--add", "x", "--max-gap", "30", "--fitness-decay", "50", "--fatigue-decay=9"]
    )
    check q.kind == pkUnit
    check q.fix.args ==
      @[
        "--add", "x", "--max-gap", "30s", "--fitness-decay", "50d", "--fatigue-decay=9d"
      ]
  test "a name is written as a tag is":
    check parseArgs(@["--add", "cycling:hard"]).problem == ""
    check parseArgs(@["--add", "a b"]).problem.contains("holds only")
    check parseArgs(@["--add", "x", "--names", "a"]).problem ==
      "`--names` and `--add` cannot be used together"
    check parseArgs(@["--names", "a b"]).problem.contains("holds only")
  test "the values only with --add or --edit; one action at a time":
    check parseArgs(@["--gamma", "3"]).problem ==
      "`--gamma` goes with `--add NAME` or `--edit NAME`"
    check parseArgs(@["--add", "x", "--edit", "y"]).problem ==
      "`--add` and `--edit` cannot be used together"
    check parseArgs(@["--base", "x"]).problem == "`--base` goes with `--add NAME`"
    check parseArgs(@["--rename", "x"]).problem == "`--rename` goes with `--edit NAME`"
    check parseArgs(@["--edit", "x"]).problem.startsWith(
      "`--edit` needs one of `--rename NEW`"
    )
    check parseArgs(@["--edit", "x", "--gamma", "2", "--within"]).problem ==
      "`--within` does not go with `--edit`"
    check parseArgs(@["--select"]).problem ==
      "`--select` goes with `--names PATTERN...` or `--all`"
    check parseArgs(@["--names", "x", "--delete", "--also"]).problem ==
      "`--also` does not go with `--delete`"
    check parseArgs(@["--within"]).problem == "`--within` goes with `--names PATTERN...`"
  test "problems":
    check parseArgs(@["--add"]).problem.contains("needs a value")
    check parseArgs(@["--add", "x", "--gamma", "a"]).problem.contains("is a number")
    check parseArgs(@["--add", "x", "--gamma", "nan"]).problem.contains("is a number")
    for bad in ["1.5s", "0s", "nans", "-1s", "2mi"]:
      check parseArgs(@["--add", "x", "--max-gap", bad]).problem.contains(
        "whole seconds"
      )
    check parseArgs(@["--add", "x", "--fitness-decay", "9x"]).problem.contains(
      "a duration with its unit"
    )
    check parseArgs(@["--add", "x", "--zones", "1,2,3"]).problem.contains(
      "five percentages"
    )
    check parseArgs(@["--add", "x", "--zones", "1,2,3,4,x"]).problem.contains(
      "five percentages"
    )
    check parseArgs(@["--add", "x", "--tags", "a b"]).problem.contains("holds only")
    check parseArgs(@["bob"]).problem == "unexpected argument bob"
    check parseArgs(@["-x"]).problem.contains("unexpected option")
  test "what is checked of the whole model, once it is made":
    check problem(
      made(modelKind(), action("--add", "x", "--zero", "7"), defaultModel())
    ).get
      .contains("zero must be less")
    check problem(
      made(
        modelKind(),
        action("--add", "x", "--zones", "90,80,100,110,120"),
        defaultModel(),
      )
    ).get
      .contains("increase")
  test "help":
    check parseArgs(@["-h"]).help
    check parseArgs(@["--add", "x", "--gamma", "q", "-h"]).problem != ""
      # (the first problem stops it)

suite "model: one name for each attribute":
  test "the heading is the option's name with its unit; a value shown can be given back":
    for a in modelKind().attrs:
      let stem = a.opt.names[0][2 .. ^1].replace("-", "_")
      checkpoint a.heading
      check a.heading == stem or
        a.heading.startsWith(stem & "_") and
        a.heading[stem.len + 1 .. ^1] in ["s", "d", "pct"]
    let m = defaultModel()
    let zones = modelKind().attrs.filterIt(it.heading == "zones_pct")[0].show(m)
    check zones.plainText == "68,83,94,105,121"
