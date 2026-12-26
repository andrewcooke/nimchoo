import std/[options, sequtils, strutils, unittest]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/library/ui/units

func `==`(p: Problem, said: string): bool =
  ## (the tests say what a problem is, in words; no problem is "")
  (if p.isSome: p.get.plainText else: "") == said

type P = object
  verbose: bool
  name: string
  n: int
  x: float
  extra: seq[string]

func isLower(v: string): bool =
  v == v.toLowerAscii

let spec = Spec[P](
  opts: @[
    flag(P, ["-v", "--verbose"], verbose, ~"more"),
    text(P, ["--name"], name, "NAME", ~"the name"),
    whole(
      P, ["-n", "--count"], n, 1, 10, "a number of times, 1 to 10", "N", ~"how many"
    ),
    number(P, ["--x"], x, 0.0, 1.0, "a fraction", "X", ~"a fraction"),
  ],
  positional: proc(p: var P, arg: string): Problem {.nimcall, raises: [].} =
    if arg == "bad":
      return refuse(~"no 'bad' please")
    p.extra.add arg
    fine,
)

suite "cli args: one parser for the commands":
  test "flags, values and positional arguments, in any order":
    var p = P()
    check parseOptions(
      @["a", "-v", "--name", "bob", "b", "--count", "3", "--x", "0.5"], spec, p
    ) == ""
    check p.verbose and p.name == "bob" and p.n == 3 and p.x == 0.5 and
      p.extra == @["a", "b"]
  test "a missing value is named":
    var p = P()
    check parseOptions(@["--name"], spec, p) == "`--name` needs a value"
    check parseOptions(@["-n"], spec, p) == "`-n` needs a value"
  test "an empty value is no value: refused, however it is given":
    var p = P()
    check parseOptions(@["--name", ""], spec, p) == "`--name` cannot take an empty value"
    check parseOptions(@["--name="], spec, p) == "`--name` cannot take an empty value"
    check parseOptions(@["-n", ""], spec, p) == "`-n` cannot take an empty value"
    check p.name == ""
  test "a bad value says what is wanted, with the option as spelt":
    var p = P()
    check parseOptions(@["-n", "11"], spec, p) ==
      "`-n` is a number of times, 1 to 10 (not '11')"
    check parseOptions(@["--count", "x"], spec, p) ==
      "`--count` is a number of times, 1 to 10 (not 'x')"
    check parseOptions(@["--x", "nan"], spec, p) == "`--x` is a fraction (not 'nan')"
    check parseOptions(@["--x", "inf"], spec, p) == "`--x` is a fraction (not 'inf')"
    check parseOptions(@["--x", "1.5"], spec, p) == "`--x` is a fraction (not '1.5')"
  test "the first problem is the one reported":
    var p = P()
    check parseOptions(@["--bogus", "-n", "99"], spec, p) ==
      "unexpected option `--bogus`"
  test "an unknown option, and a positional argument that the command refuses":
    var p = P()
    check parseOptions(@["--bogus"], spec, p) == "unexpected option `--bogus`"
    check parseOptions(@["bad"], spec, p) == "no 'bad' please"
  test "a lone dash is an argument, not an option":
    var p = P()
    check parseOptions(@["-"], spec, p) == ""
    check p.extra == @["-"]
  test "without positional arguments they are unexpected":
    let bare = Spec[P](opts: @[flag(P, ["-v"], verbose, ~"more")])
    var p = P()
    check parseOptions(@["x"], bare, p) == "unexpected argument x"
  test "no arguments is fine":
    var p = P()
    check parseOptions(@[], spec, p) == ""

suite "cli args: --name=value, leading options, options with many values":
  test "--name=value is --name value":
    var p = P()
    check parseOptions(@["--name=bob", "--count=4"], spec, p) == ""
    check p.name == "bob" and p.n == 4
    check parseOptions(@["--count=11"], spec, p) ==
      "`--count` is a number of times, 1 to 10 (not '11')"
    check parseOptions(@["--verbose=1"], spec, p) == "`--verbose` does not take a value"
    check parseOptions(@["--bogus=1"], spec, p) == "unexpected option `--bogus=1`"
  test "leading options stop at the first argument that is not one":
    var p = P()
    var next = 0
    check parseLeading(@["-v", "--name", "bob", "cmd", "-n", "3"], spec, p, next) == ""
    check next == 3 and p.verbose and p.name == "bob" and p.n == 0
    check parseLeading(@["-v"], spec, p, next) == "" and next == 1 # (no command)
    check parseLeading(@["cmd"], spec, p, next) == "" and next == 0
    check parseLeading(@["--bogus", "cmd"], spec, p, next) ==
      "unexpected option `--bogus`"
  test "an option with many values takes the words up to the next option":
    let many = Spec[P](
      opts: @[
        listOption[P](
          ["--names"],
          proc(
              p: var P, name: string, values: seq[string]
          ): Problem {.nimcall, raises: [].} =
            doAssert values.len > 0, "the walk refuses a list with none"
            p.extra.add values
            fine,
          "NAME...",
          ~"names",
        ),
        flag(P, ["-v"], verbose, ~"more"),
      ]
    )
    var p = P()
    check parseOptions(@["--names", "a", "b", "-v", "--names", "c"], many, p) == ""
    check p.extra == @["a", "b", "c"] and p.verbose
    check parseOptions(@["--names"], many, p) == "`--names` needs a value"
    check parseOptions(@["--names", "-v"], many, p) == "`--names` needs a value"
    check parseOptions(@["--names=x"], many, p) == ""
    check p.extra == @["a", "b", "c", "x"]
    check parseOptions(@["--names", "a", ""], many, p) ==
      "`--names` cannot take an empty value"
    check parseOptions(@["--names="], many, p) == "`--names` cannot take an empty value"

suite "cli args: a list given twice, and what a value may be":
  test "a list given twice is one list: its option is given every value, once, after the others":
    let twice = Spec[P](
      opts: @[
        listOption[P](
          ["--names"],
          proc(
              p: var P, name: string, values: seq[string]
          ): Problem {.nimcall, raises: [].} =
            p.extra = values
              # (an option that replaces would lose the first time if called for each)
            p.n = p.n + 1
            fine,
          "NAME...",
          ~"names",
        ),
        text(P, ["--name"], name, "NAME", ~"the name"),
      ]
    )
    var p = P()
    check parseOptions(@["--names", "a", "--name", "x", "--names", "b", "c"], twice, p) ==
      ""
    check p.extra == @["a", "b", "c"] and p.n == 1
  test "a value its check refuses is refused before the option sees it, in the check's words, each of a list":
    let checked = Spec[P](
      opts: @[
        text(
          P, ["--name"], name, "NAME", ~"the name", valid = check(isLower, "lower case")
        ),
        listOption[P](
          ["--names"],
          proc(
              p: var P, name: string, values: seq[string]
          ): Problem {.nimcall, raises: [].} =
            p.extra.add values
            fine,
          "NAME...",
          ~"names",
          valid = check(isLower, "lower case"),
        ),
      ]
    )
    var p = P()
    check parseOptions(@["--name", "Bob"], checked, p) ==
      "`--name` is lower case (not 'Bob')"
    check p.name == ""
    check parseOptions(@["--names", "a", "B"], checked, p) ==
      "`--names` is lower case (not 'B')"
    check p.extra.len == 0
    check parseOptions(@["--name", "bob", "--names", "a", "b"], checked, p) == ""

suite "cli args: the options every command has":
  test "--user and --db after the command say where they go":
    var p = P()
    check parseOptions(@["-v", "--user", "bob"], spec, p) ==
      "unexpected option `--user` (it goes before the command: `nch --user NAME COMMAND ...`)"
    check parseOptions(@["--db=x.db"], spec, p) ==
      "unexpected option `--db=x.db` (it goes before the command: `nch --db PATH COMMAND ...`)"
    check parseOptions(@["--users"], spec, p) == "unexpected option `--users`"
      # (another option: no hint)

suite "cli args: what a command line comes to":
  type Q = object
    help: bool
    n: int

  type One = enum
    oneMode

  let qspec = Spec[Q](
    modes: @[mode("[-n N]", ~"")],
    opts: @[whole(Q, ["-n"], n, 1, 9, "a digit", "N", ~"a number"), helpFlag(Q)],
  )
  func finishQ(mode: One, raw: Q): Parsed[int] =
    if raw.n == 5:
      return problemWith[int](~"five is too many")
    parsedOk(raw.n)

  test "valid parameters, a request for help, or a problem":
    let ok = parseModes(@["-n", "3"], qspec, Q(), finishQ)
    check ok.kind == pkOk and ok.params == 3 and ok.problem == "" and not ok.help
    let help = parseModes(@["-h"], qspec, Q(), finishQ)
    check help.kind == pkHelp and help.help
    let bad = parseModes(@["-n", "x"], qspec, Q(), finishQ)
    check bad.kind == pkProblem and bad.problem == "`-n` is a digit (not 'x')"
    let combination = parseModes(@["-n", "5"], qspec, Q(), finishQ)
    check combination.problem == "five is too many"

suite "cli args: an option whose value may be left out":
  type O = object
    help: bool
    shell: string
    verbose: bool

  let ospec = Spec[O](
    opts: @[
      optionalValue(
        O,
        ["--shell"],
        "SHELL",
        ~"which shell",
        body = (p.shell = (if value.len == 0: "bash" else: value); fine),
      ),
      flag(O, ["-v"], verbose, ~"talk"),
      helpFlag(O),
    ]
  )

  test "the next word is the value; with none, or an option next, it is left out":
    var p = O()
    check parseOptions(@["--shell", "zsh"], ospec, p) == fine and p.shell == "zsh"
    p = O()
    check parseOptions(@["--shell"], ospec, p) == fine and p.shell == "bash"
    p = O()
    check parseOptions(@["--shell", "-v"], ospec, p) == fine
    check p.shell == "bash" and p.verbose
    p = O()
    check parseOptions(@["--shell=fish"], ospec, p) == fine and p.shell == "fish"
    p = O()
    check parseOptions(@["--shell", ""], ospec, p) ==
      "`--shell` cannot take an empty value"
    check parseOptions(@["--shell="], ospec, p) == "`--shell` cannot take an empty value"

  test "at the start of a command line the value is taken, and the rest is the command":
    var p = O()
    var next = 0
    check parseLeading(@["--shell", "zsh", "climbs"], ospec, p, next) == fine
    check p.shell == "zsh" and next == 2

  test "it describes itself as optional":
    check ospec.docs[0].arity == aOptional

type D = object
  help: bool
  far: float
  name: string

let dspec = Spec[D](
  modes: @[mode("[--far DISTANCE] [--name NAME]", ~"")],
  opts: @[
    custom(
      D,
      ["--far"],
      "DISTANCE",
      ~"a distance",
      body = (
        let d = parseDistance(value)
        if d.isNone:
          return refuse(~"a distance with its unit")
        p.far = d.get.inKm
        fine
      ),
    )
      .withUnit("km"),
    text(D, ["--name"], name, "NAME", ~"the name"),
    helpFlag(D),
  ],
)

type DMode = enum
  dmOnly

func finishD(mode: DMode, raw: D): Parsed[D] =
  parsedOk(raw)

suite "args: a number given without its unit":
  test "with its unit it is valid and nothing is corrected":
    let r = parseModes(@["--far", "3km"], dspec, D(), finishD)
    check r.kind == pkOk and r.params.far == 3.0
  test "without it is read with the default unit, and the corrected arguments are carried":
    let r = parseModes(@["--name", "a b", "--far", "3", "-h"], dspec, D(), finishD)
    check r.kind == pkHelp # (help wins, as for any other)
    let u = parseModes(@["--name", "a b", "--far", "3"], dspec, D(), finishD)
    check u.kind == pkUnit
    check u.fix.args == @["--name", "a b", "--far", "3km"]
    check u.fix.missing == @[Unitless(option: "--far", value: "3", unit: "km")]
  test "the --name=value form is corrected in place":
    let u = parseModes(@["--far=2.5", "--name", "x"], dspec, D(), finishD)
    check u.kind == pkUnit and u.fix.args == @["--far=2.5km", "--name", "x"]
  test "a problem is still a problem, with or without a unit":
    check parseModes(@["--far", "3", "--bogus"], dspec, D(), finishD).kind == pkProblem
    check parseModes(@["--far", "-3"], dspec, D(), finishD).kind == pkProblem
    check parseModes(@["--far", "0"], dspec, D(), finishD).kind == pkProblem
    check parseModes(@["--far", "nan"], dspec, D(), finishD).kind == pkProblem
    check parseModes(@["--far", "3mi"], dspec, D(), finishD).kind == pkProblem

type L = object
  help: bool
  fars: seq[string]

func takeFars(p: var L, name: string, values: seq[string]): Problem {.nimcall.} =
  p.fars = values
  fine

let lspec = Spec[L](
  modes: @[mode("[--fars DISTANCE...]", ~"")],
  opts: @[
    listOption[L](["--fars"], takeFars, "DISTANCE...", ~"distances").withUnit("km"),
    helpFlag(L),
  ],
)

func finishL(mode: DMode, raw: L): Parsed[L] =
  parsedOk(raw)

suite "args: a list with numbers given without their unit":
  test "each is corrected where it is, in every form and every time the option is given":
    let u = parseModes(
      @["--fars", "3", "4km", "5", "--fars=6", "--fars", "7km", "8"],
      lspec,
      L(),
      finishL,
    )
    check u.kind == pkUnit
    check u.fix.args ==
      @["--fars", "3km", "4km", "5km", "--fars=6km", "--fars", "7km", "8km"]
    check u.fix.missing.mapIt(it.value) == @["3", "5", "6", "8"]
    let r = parseModes(u.fix.args, lspec, L(), finishL)
    check r.kind == pkOk and r.params.fars == @[
      "3km", "4km", "5km", "6km", "7km", "8km"
    ]

type T = object
  help: bool
  climb: string
  within: string
  name: string

func takeTime(p: var T, name, first, second: string): Problem {.nimcall, raises: [].} =
  if parseTimeSpan(second.strip(trailing = false, chars = {'-'})).isNone:
    return refuse(~"a time with its unit")
  (p.climb, p.within) = (first, second)
  fine

let tspec = Spec[T](
  modes: @[mode("[--time CLIMB SPAN] [--name NAME]", ~"")],
  opts: @[
    Opt[T](
      names: @["--time"],
      arity: aPair,
      applyPair: takeTime,
      metavar: some("CLIMB SPAN"),
      help: ~"a time on a climb",
    ).withUnit("m"),
    text(T, ["--name"], name, "NAME", ~"the name"),
    helpFlag(T),
  ],
)

func finishT(mode: DMode, raw: T): Parsed[T] =
  parsedOk(raw)

suite "args: an option of two values":
  test "it takes the next two words, whatever they are":
    let r =
      parseModes(@["--time", "farellones", "-90m", "--name", "x"], tspec, T(), finishT)
    check r.kind == pkOk
    check r.params.climb == "farellones" and r.params.within == "-90m" and
      r.params.name == "x"

  test "a bare number in the second is given the unit, after asking; the first is left as it is":
    let u = parseModes(@["--time", "62", "20"], tspec, T(), finishT)
    check u.kind == pkUnit
    check u.fix.args == @["--time", "62", "20m"]

  test "one value, or the --name=value form, is a problem that shows the two":
    check parseModes(@["--time", "farellones"], tspec, T(), finishT).problem ==
      "`--time` needs two values: `--time CLIMB SPAN`"
    check parseModes(@["--time=farellones", "20m"], tspec, T(), finishT).problem ==
      "`--time` takes two values, after a space each: `--time CLIMB SPAN`"

  test "the synopsis writes it with its two placeholders":
    check tspec.docs[0].arity == aPair and tspec.docs[0].valueText == " CLIMB SPAN"

suite "args: an option's arity is one fact":
  test "each kind of option says its arity, and the description has the same":
    check spec.opts[0].arity == aFlag and spec.opts[1].arity == aOne
    let lst = listOption[P](
      ["--xs"],
      proc(
          p: var P, name: string, values: seq[string]
      ): Problem {.nimcall, raises: [].} =
        fine,
      "X...",
      ~"some",
    )
    check lst.arity == aList and lst.doc.arity == aList
    for o in spec.opts:
      check o.doc.arity == o.arity

suite "args: -y is accepted by every command":
  test "anywhere among the options, and the parse says so":
    let a = parseModes(@["--far", "3km", "-y"], dspec, D(), finishD)
    check a.kind == pkOk and a.yOrN == ynYes
    check parseModes(@["--yes", "--name", "x"], dspec, D(), finishD).yOrN == ynYes
    check parseModes(@["--no", "--name", "x"], dspec, D(), finishD).yOrN == ynNo
    check parseModes(@["-y", "--no", "--name", "x"], dspec, D(), finishD).kind ==
      pkProblem
    check parseModes(@["-y", "--yes", "--name", "x"], dspec, D(), finishD).yOrN == ynYes
    check parseModes(@["--name", "x"], dspec, D(), finishD).yOrN == ynAsk
    check parseModes(@["-y", "--far", "3"], dspec, D(), finishD).fix.yOrN == ynYes
  test "the spec describes it, so help and completion have it; the options before the command do not":
    check "-y" in dspec.docs[^1].names and "--yes" in dspec.docs[^1].names
    check dspec.docs[^1].arity == aFlag
    var head = dspec
    head.noYes = true
    check head.docs.len == dspec.docs.len - 1
    var n = 0
    var p: D
    check parseLeading(@["-y"], head, p, n).isSome # (not before the command)

suite "args: an option is given once, and the modes say what goes together":
  type
    M = enum
      mList
      mEdit

    R = object
      help: bool
      all: bool
      edit: string
      names: seq[string]

  proc takeNames(p: var R, name: string, values: seq[string]): Problem {.nimcall.} =
    p.names.add values
    fine

  let rspec = Spec[R](
    modes:
      @[mode("[--all] [--names TEXT...]", ~"list"), mode("--edit NAME", ~"change one")],
    opts: @[
      flag(R, ["--all"], all, ~"all"),
      listOption[R](["--names"], takeNames, "TEXT...", ~"names"),
      text(R, ["--edit"], edit, "NAME", ~"the one to change"),
      helpFlag(R),
    ],
  )
  func finishR(mode: M, raw: R): Parsed[(M, R)] =
    parsedOk((mode, raw))

  test "a flag or a value given twice is refused; a list given twice is one list":
    check parseModes(@["--all", "--all"], rspec, R(), finishR).problem ==
      "`--all` is given twice"
    check parseModes(@["--edit", "a", "--edit", "b"], rspec, R(), finishR).problem ==
      "`--edit` is given twice"
    let names = parseModes(@["--names", "a", "--names", "b"], rspec, R(), finishR)
    check names.kind == pkOk and names.params[1].names == @["a", "b"]

  test "the mode is found, or what does not go together is said":
    check parseModes(@["--all"], rspec, R(), finishR).params[0] == mList
    check parseModes(@["--edit", "x"], rspec, R(), finishR).params[0] == mEdit
    check parseModes(@["--edit", "x", "--all"], rspec, R(), finishR).problem ==
      "`--all` does not go with `--edit`"
    check parseModes(@["--edit", "x", "--all", "-h"], rspec, R(), finishR).kind == pkHelp
