import std/[options, strutils, unittest]
import nimchoo/core/line
import nimchoo/pkg/library/args/args
import nimchoo/pkg/library/editable/editable
import nimchoo/pkg/registry/subject/steps
import nimchoo/pkg/activity/models/[calc, curve, models, params]
import nimchoo/pkg/activity/tags/tag

proc action(T: typedesc[Named], args: varargs[string]): Action[T] =
  let p = parseArgs(T, @args)
  doAssert p.kind == pkOk, p.problem
  p.params.action

proc ofModels(args: varargs[string]): Parsed[Params[Model]] =
  parseArgs(Model, @args)

proc ofImpulses(args: varargs[string]): Parsed[Params[Impulse]] =
  parseArgs(Impulse, @args)

suite "nch models and nch impulses: the command line":
  test "no arguments: the selection; --names and --all are the criteria, with the steps":
    check action(Model).kind == akList and action(Impulse).names.len == 0
    let p = ofModels("--names", "cycling:*", "run", "--within", "--select").params
    check p.action.kind == akList and p.action.names == @["cycling:*", "run"] and
      p.search == Search(kind: seFound, select: true, among: amSelection)
    check ofImpulses("--all", "--select").params.search ==
      Search(kind: seAll, select: true)
    check ofModels().params.search.kind == seSelection
  test "--add with every value, or a base and the values that differ":
    let a = action(Model, "--add", "slow", "--impulse", "default", "--decay", "60d")
    check a.kind == akAdd and a.name == "slow" and a.base.isNone
    let m = made(kindOf(Model), a, Model())
    check m.name == "slow" and m.impulse == "default" and m.decayD == 60 and
      m.patterns.len == 0
    let b = made(
      kindOf(Model),
      action(
        Model, "--add", "x", "--base", "slow", "--tags", "sport:cycling*", "bike:*"
      ),
      m,
    )
    check b.decayD == 60 and b.patterns.len == 2 # (the rest from the base)
    let i = made(
      kindOf(Impulse),
      action(Impulse, "--add", "y", "--base", "default", "--gamma", "1.5"),
      startingImpulse(),
    )
    check i.name == "y" and i.gamma == 1.5 and i.one == 6
  test "--edit changes only what is given; --tags alone clears the patterns":
    var old = startingModels()[0]
    old.patterns = @[parsePattern("x").pattern.get]
    let m = edited(
      kindOf(Model), action(Model, "--edit", "fitness", "--decay", "36h", "--tags"), old
    )
    check m.decayD == 1.5 and m.impulse == old.impulse and m.patterns.len == 0 and
      m.name == old.name
    check edited(
      kindOf(Model), action(Model, "--edit", "fitness", "--rename", "new"), old
    ).name == "new"
  test "a duration with no unit is the question, the default unit added":
    let q = ofModels("--add", "x", "--base", "b", "--decay", "50")
    check q.kind == pkUnit
    check q.fix.args == @["--add", "x", "--base", "b", "--decay", "50d"]
  test "--add needs --base or every value but the patterns, and says which are missing":
    check ofModels("--add", "x", "--impulse", "i", "--decay", "1d").problem == ""
    check ofModels("--add", "x", "--base", "y").problem == ""
    check ofModels("--add", "x", "--decay", "1d").problem ==
      "`--add` needs `--base NAME` (the model to copy), or every value (missing `--impulse`)"
    check ofImpulses("--add", "x").problem ==
      "`--add` needs `--base NAME` (the impulse to copy), or every value (missing `--gamma`, `--zero`, `--one`)"
  test "a name is written as a tag is, an impulse's too":
    check ofModels("--add", "cycling:hard", "--base", "fitness").problem == ""
    check ofModels("--add", "a b").problem.contains("holds only")
    check ofModels("--edit", "x", "--impulse", "a b").problem.contains("holds only")
    check ofModels("--add", "x", "--names", "a").problem ==
      "`--names` and `--add` cannot be used together"
    check ofModels("--names", "a b").problem.contains("holds only")
  test "the values only with --add or --edit; one action at a time":
    check ofImpulses("--gamma", "3").problem ==
      "`--gamma` goes with `--add NAME` or `--edit NAME`"
    check ofModels("--add", "x", "--edit", "y").problem ==
      "`--add` and `--edit` cannot be used together"
    check ofModels("--base", "x").problem == "`--base` goes with `--add NAME`"
    check ofModels("--rename", "x").problem == "`--rename` goes with `--edit NAME`"
    check ofModels("--edit", "x").problem.startsWith(
      "`--edit` needs one of `--rename NEW`"
    )
    check ofModels("--edit", "x", "--decay", "2d", "--within").problem ==
      "`--within` does not go with `--edit`"
    check ofModels("--select").problem ==
      "`--select` goes with `--names PATTERN...` or `--all`"
    check ofModels("--names", "x", "--delete", "--also").problem ==
      "`--also` does not go with `--delete`"
    check ofModels("--within").problem == "`--within` goes with `--names PATTERN...`"
  test "problems":
    check ofModels("--add").problem.contains("needs a value")
    check ofImpulses("--add", "x", "--gamma", "a").problem.contains("is a number")
    check ofImpulses("--add", "x", "--gamma", "nan").problem.contains("is a number")
    check ofModels("--add", "x", "--decay", "9x").problem.contains(
      "a duration with its unit"
    )
    check ofModels("--add", "x", "--gamma", "2").problem.contains("unexpected option")
      # (the impulse's)
    check ofModels("--add", "x", "--tags", "a b").problem.contains("holds only")
    check ofModels("bob").problem == "unexpected argument bob"
    check ofImpulses("-x").problem.contains("unexpected option")
  test "help":
    check ofModels("-h").help and ofImpulses("-h").help
    check ofModels("--add", "x", "--decay", "q", "-h").problem != ""
      # (the first problem stops it)
  test "the heading of a column is its option's name in words":
    for a in kindOf(Model).attrs:
      check a.heading == a.opt.names[0][2 .. ^1].replace("-", " ")
    for a in kindOf(Impulse).attrs:
      check a.heading == a.opt.names[0][2 .. ^1].replace("-", " ")
