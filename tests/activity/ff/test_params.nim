import std/[options, strutils, unittest]
import nimchoo/core/line
import nimchoo/pkg/library/args/args
import nimchoo/pkg/library/editable/editable
import nimchoo/pkg/registry/subject/[steps, subjects]
import nimchoo/pkg/activity/ff/[calc, params]
import nimchoo/pkg/activity/tags/tag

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
    let a = action("--add", "flat", "--base", "default")
    check a.kind == akAdd and a.name == "flat" and a.base == some("default") and
      a.given.len == 0
    let q = action(
      "--add", "x", "--base", "flat", "--gamma", "1.5", "--zero", "1", "--one", "5",
      "--fitness-decay", "50d", "--fatigue-decay", "9d", "--fitness-scale", "2",
      "--fatigue-scale", "4", "--tags", "sport:cycling*", "bike:*",
    )
    check q.base == some("flat")
    var base = defaultModel()
    base.gamma = 7
    base.fitnessScale = 3
    let m = made(modelKind(), q, base)
    check m.name == "x" and m.gamma == 1.5 and m.one == 5 and m.fitnessDecayD == 50 and
      m.fatigueDecayD == 9 and m.fitnessScale == 2 and m.fatigueScale == 4 and
      m.patterns.len == 2
    let r = made(modelKind(), action("--add", "y", "--base", "b", "--zero", "2"), base)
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
  test "durations have their units: 36h is 1.5 days":
    let m = made(
      modelKind(),
      action("--add", "x", "--base", "default", "--fitness-decay", "36h"),
      defaultModel(),
    )
    check m.fitnessDecayD == 1.5
  test "a duration with no unit is the question, the default unit added":
    let q = parseArgs(
      @["--add", "x", "--base", "b", "--fitness-decay", "50", "--fatigue-decay=9"]
    )
    check q.kind == pkUnit
    check q.fix.args ==
      @["--add", "x", "--base", "b", "--fitness-decay", "50d", "--fatigue-decay=9d"]
  test "--add needs --base or every value but the patterns, and says which are missing":
    let all = @[
      "--gamma", "2", "--zero", "1", "--one", "6", "--fitness-decay", "42d",
      "--fatigue-decay", "7d", "--fitness-scale", "1", "--fatigue-scale", "5",
    ]
    check parseArgs(@["--add", "x"] & all).problem == ""
    check parseArgs(@["--add", "x", "--base", "y"]).problem == ""
    check parseArgs(@["--add", "x"] & all[2 ..^ 1]).problem ==
      "`--add` needs `--base MODEL` (`--base default`: the program's), or every value (missing `--gamma`)"
    check parseArgs(@["--add", "x"]).problem.contains(
      "`--gamma`, `--zero`, `--one`, `--fitness-decay`, `--fatigue-decay`, `--fitness-scale`, `--fatigue-scale`)"
    )
  test "a name is written as a tag is":
    check parseArgs(@["--add", "cycling:hard", "--base", "default"]).problem == ""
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
    check parseArgs(@["--add", "x", "--max-gap", "30s"]).problem.contains("--max-gap")
    check parseArgs(@["--add", "x", "--fitness-decay", "9x"]).problem.contains(
      "a duration with its unit"
    )
    check parseArgs(@["--add", "x", "--zones", "68,83,94,105,121"]).problem.contains(
      "unexpected option"
    ) # (the zones are the user's: `nch users --edit NAME --zones`)
    check parseArgs(@["--add", "x", "--tags", "a b"]).problem.contains("holds only")
    check parseArgs(@["bob"]).problem == "unexpected argument bob"
    check parseArgs(@["-x"]).problem.contains("unexpected option")
  test "what is checked of the whole model, once it is made":
    check problem(
      made(
        modelKind(),
        action("--add", "x", "--base", "default", "--zero", "7"),
        defaultModel(),
      )
    ).get
      .contains("zero must be less")
  test "help":
    check parseArgs(@["-h"]).help
    check parseArgs(@["--add", "x", "--gamma", "q", "-h"]).problem != ""
      # (the first problem stops it)

suite "model: one name for each attribute":
  test "the heading is the option's name in words, with its unit after a slash":
    for a in modelKind().attrs:
      let stem = a.opt.names[0][2 .. ^1].replace("-", " ")
      checkpoint a.heading
      check a.heading == stem or
        a.heading.startsWith(stem & "/") and a.heading[stem.len + 1 .. ^1] in ["s", "d"]
