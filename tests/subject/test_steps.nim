import std/[options, sequtils, strutils, unittest]
import nimchoo/core/[line, optdoc]
import nimchoo/packages/util/args/args
import nimchoo/packages/subject/[steps, subjects]
import nimchoo/packages/activities/criteria as activityCriteria
import nimchoo/packages/climbs/params as climbParams

const things = Words(
  command: "things",
  things: "things",
  every: "every thing",
  selection: "things selection",
)

type Raw = object
  help, criteria: bool
  steps: Steps

type StepMode = enum
  smOnly

proc finish(mode: StepMode, raw: Raw): Parsed[Steps] {.nimcall, raises: [].} =
  parsedOk(raw.steps)

func spec(): Spec[Raw] =
  Spec[Raw](
    modes: @[mode("[--criterion] [--all] [--select] [--also] [--within]", plain(""))],
    opts:
      @[flag(Raw, ["--criterion"], criteria, plain("a criterion"))] &
      stepOptions(Raw, things) & @[helpFlag(Raw)],
  )

proc parse(args: varargs[string]): Parsed[Steps] =
  parseModes(@args, spec(), Raw(), finish)

suite "subject: the steps that involve the selection":
  test "each option sets its step; --within searches the selection":
    let p = parse("--criterion", "--within", "--select")
    check p.kind == pkOk and p.params.within and p.params.select
    check p.params.searchOf(criteria = true) ==
      Search(kind: seFound, select: true, among: amSelection)
    check parse("--criterion", "--also").params.searchOf(criteria = true) ==
      Search(kind: seFound, among: amEvery, also: true)
    check parse("--all", "--select").params == Steps(all: true, select: true)
  test "the help and the usage's steps name the subject":
    let helps = spec().docs.mapIt(it.help.text).join("\n")
    check "every thing, not just the things selection" in helps
    check stepLines(@[Step(line: plain("start.")), withinStep(things)])[1].text ==
      "2. if --within, keep only those in the current things selection."
  test "activities and climbs take the same options from here":
    for (names, docs) in [
      ("activities", activityCriteria.criteriaSpec().docs),
      ("climbs", climbParams.climbSpec().docs),
    ]:
      for o in ["--all", "--select", "--also", "--within"]:
        check docs.countIt(o in it.names) == 1

suite "subject: when the selection itself is meant":
  test "no criteria and no --all":
    check Steps().searchOf(criteria = false).kind == seSelection
    check Steps().searchOf(criteria = true).kind == seFound
    check Steps(all: true).searchOf(criteria = false).kind == seAll
    check Steps().searchOf(false).isSelection and
      Steps(select: true).searchOf(true).isSelection
    check not Steps(all: true).searchOf(false).isSelection

suite "subject: the steps as the usage says them":
  test "numbered in order, those inside a step indented under it, and referred to by key":
    let inner = @[
      Step(key: "a", line: plain("first inside.")),
      Step(line: plain("second.")),
      Step(key: "b", line: plain("third.")),
    ]
    let lines = stepLines(
        @[
          Step(line: plain("start.")),
          Step(key: "w", line: plain("within.")),
          Step(line: plain("for each, until " & leave(inner) & ":"), inner: inner),
          Step(line: plain("those of step #w# that #a# and #b# left out.")),
        ],
        @[plain("steps #w# to #b# are skipped.")],
      )
      .mapIt(it.plainText)
    check lines ==
      @[
        "1. start.", "2. within.", "3. for each, until steps 4 to 6 leave:",
        "   4. first inside.", "   5. second.", "   6. third.",
        "7. those of step 2 that 4 and 6 left out.", "steps 2 to 6 are skipped.",
      ]
    check leave(inner[0 .. 0]) == "step #a# leaves"
  test "a step referred to that is not in the list is a bug":
    expect AssertionDefect:
      discard stepLines(@[Step(line: plain("see step #nowhere#."))])
