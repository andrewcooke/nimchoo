import std/[options, sequtils, strutils, unittest]
import nimchoo/core/[globals, line, manifest, markup, modes, optdoc]
from nimchoo/registry import commands

func flag(names: varargs[string]): OptDoc =
  OptDoc(names: @names, arity: aFlag)

func one(name, metavar: string): OptDoc =
  OptDoc(names: @[name], metavar: some(metavar), arity: aOne)

func list(name, metavar: string): OptDoc =
  OptDoc(names: @[name], metavar: some(metavar), arity: aList)

let free = @[flag("-h", "--help"), flag("-y", "--yes", "--no")]

# (the modes of plot, climbs and activities, as they were written before they were the commands' own)

let plotDocs =
  @[
    one("--after", "DAY"),
    one("--before", "DAY"),
    list("--frames", "FRAME..."),
    one("--frame", "FRAME"),
    one("--activity", "N"),
    flag("--file"),
    flag("--worker"),
    one("--port", "N"),
    flag("--start"),
    flag("--stop"),
    flag("--new-token"),
  ] & free

let view = "[SUBJECT] [--after DAY] [--before DAY]"
let plot = grammarOf(
  plotDocs,
  "SUBJECT",
  @[
    mode(view & " [--start] [--port N] [--new-token]", ~"show the page"),
    mode(view & " --file [--frames FRAME...]", ~"make the files"),
    mode(view & " --worker [--frame FRAME [--activity N]]", ~"", hidden = true),
    mode("--stop [--port N]", ~"stop the server"),
  ],
)

let climbDocs =
  @[
    list("--names", "TEXT..."),
    flag("--ridden"),
    one("--from", "LAT,LON|PLACE"),
    one("--near", "LAT,LON|PLACE"),
    one("--radius", "DISTANCE"),
    list("--categories", "CAT..."),
    flag("--invert"),
    flag("--all"),
    flag("--select"),
    flag("--also"),
    flag("--within"),
    flag("-v", "--verbose"),
    flag("--everyone"),
    flag("--delete"),
    one("--edit", "NAME"),
    one("--rename", "NEW"),
    flag("--auto"),
    flag("--retire"),
    flag("--unretire"),
    flag("--retired"),
    flag("--duplicates"),
  ] & free

let climbs = grammarOf(
  climbDocs,
  "",
  @[
    mode("[-v] [--everyone]", ~"the climbs selection"),
    mode(
      "CRITERIA [--invert] [--within | --also] [--select] [-v] [--everyone]",
      ~"the climbs the criteria find",
    ),
    mode("--all [--select] [-v] [--everyone]", ~"every climb"),
    mode("--all --delete", ~"delete every climb"),
    mode(
      "--edit NAME (--rename NEW | --auto | --retire | --unretire)", ~"change one climb"
    ),
    mode("--retired", ~"the retired climbs"),
    mode("--duplicates", ~"the climbs that overlap"),
  ],
  @[
    piece(
      "PLACE", "[--from LAT,LON|PLACE] [--near LAT,LON|PLACE]", ~"`--from` or `--near`"
    ),
    piece(
      "CRITERIA",
      "[--names TEXT...] [--ridden] [PLACE [--radius DISTANCE]] [--categories CAT...]",
      ~"criteria",
    ),
  ],
)

let activityDocs =
  @[
    list("--names", "TEXT..."),
    list("--tags", "TAG..."),
    one("--distance", "RANGE"),
    list("--dates", "DATE..."),
    one("--after", "TIME"),
    one("--before", "TIME"),
    flag("--gps"),
    flag("--no-gps"),
    one("--from", "LAT,LON|PLACE|latest"),
    one("--near", "LAT,LON|PLACE|latest"),
    one("--radius", "DISTANCE"),
    flag("--invert"),
    OptDoc(names: @["-n", "--newest"], metavar: some("N"), arity: aOne),
    one("--oldest", "N"),
    flag("--all"),
    flag("--select"),
    flag("--also"),
    flag("--within"),
    flag("--rename"),
    flag("--delete"),
    flag("-v", "--verbose"),
  ] & free

let activities = grammarOf(
  activityDocs,
  "",
  @[
    mode("[-v]", ~"the selection"),
    mode("CRITERIA [--within | --also] [--select] [-v]", ~"what the criteria find"),
    mode("--all [LIMIT] [--select] [-v]", ~"every activity"),
    mode("[CRITERIA [--within] | --all [LIMIT]] --delete", ~"delete them"),
    mode("[CRITERIA [--within] | --all [LIMIT]] --rename", ~"name them again"),
  ],
  @[
    piece(
      "PLACE",
      "[--from LAT,LON|PLACE|latest] [--near LAT,LON|PLACE|latest]",
      ~"`--from` or `--near`",
    ),
    piece(
      "FILTERS",
      "[--names TEXT...] [--tags TAG...] [--distance RANGE] [--dates DATE... | [--after TIME] [--before TIME]] " &
        "[--gps | --no-gps] [PLACE] [--radius DISTANCE]",
      ~"a filter (`--names`, `--tags`, `--distance` ...)",
    ),
    piece("LIMIT", "-n N | --oldest N", ~"`-n` or `--oldest`"),
    piece("CRITERIA", "FILTERS [--invert] [LIMIT] | LIMIT", ~"criteria"),
  ],
)

func typed(docs: seq[OptDoc], line: string): Typed =
  readWords(docs, line.splitWhitespace).typed

proc said(g: Grammar, docs: seq[OptDoc], line: string): string =
  let m = g.match(typed(docs, line))
  if m.kind == mkFits:
    "fits " & $m.mode
  else:
    m.why.plainText

suite "modes":
  test "a command line that fits finds its mode":
    check plot.said(plotDocs, "ff --after 2026-01-01") == "fits 0"
    check plot.said(plotDocs, "--file --frames a b") == "fits 1"
    check plot.said(plotDocs, "ff --worker --frame x --activity 3") == "fits 2"
    check plot.said(plotDocs, "--stop --port 8") == "fits 3"
    check climbs.said(climbDocs, "") == "fits 0"
    check climbs.said(climbDocs, "--names x --radius 3km --from a --within --select") ==
      "fits 1"
    check climbs.said(climbDocs, "--all --delete") == "fits 3"
    check climbs.said(climbDocs, "--edit X --auto") == "fits 4"
    check activities.said(activityDocs, "-n 5") == "fits 1"
    check activities.said(activityDocs, "--radius 3km") == "fits 1"
    check activities.said(activityDocs, "--names x --invert --oldest 3 --also -v") ==
      "fits 1"
    check activities.said(activityDocs, "--all -n 3 --delete") == "fits 3"
    check activities.said(activityDocs, "--delete") == "fits 3"
    check activities.said(activityDocs, "--tags a --within --rename") == "fits 4"
    check activities.said(activityDocs, "--dates d -h -y") == "fits 1"

  test "each way of giving the wrong options has its message":
    const table = [
      (0, "ff --stop", "`--stop` takes no subject"),
      (0, "--frames heat", "`--frames` goes with `--file`"),
      (0, "--file --start", "`--start` does not go with `--file`"),
      (0, "--frames x --stop", "`--frames` does not go with `--stop`"),
      (0, "--frame x", "`--frame` is for programs (with `--worker`)"),
      (0, "a b", "one subject at most"),
      (0, "--stop --port 8 ff", "`--stop` takes no subject"),
      (0, "--worker --stop", "`--worker` and `--stop` cannot be used together"),
      (0, "--activity 3", "`--activity` is for programs (with `--worker`)"),
      (0, "--worker --activity 3", "`--activity` goes with `--frame FRAME`"),
      (1, "--rename X", "`--rename` goes with `--edit NAME`"),
      (
        1, "--edit X",
        "`--edit` needs one of `--rename NEW`, `--auto`, `--retire`, `--unretire`",
      ),
      (1, "--edit X --auto --retire", "`--auto` and `--retire` cannot be used together"),
      (1, "--edit X --rename Y --radius 3km", "`--radius` does not go with `--edit`"),
      (
        1, "--names x --within --also",
        "`--within` and `--also` cannot be used together",
      ),
      (1, "--select", "`--select` goes with criteria or `--all`"),
      (1, "--retired -v", "`-v` does not go with `--retired`"),
      (1, "--edit X --retire --delete", "`--delete` does not go with `--edit`"),
      (1, "--all --names x", "`--names` does not go with `--all`"),
      (1, "--invert", "`--invert` goes with criteria"),
      (1, "--radius 3km", "`--radius` goes with `--from` or `--near`"),
      (
        2, "-n 5 --invert",
        "`--invert` goes with a filter (`--names`, `--tags`, `--distance` ...)",
      ),
      (2, "--names x --delete --select", "`--select` does not go with `--delete`"),
      (2, "--dates d --after t", "`--dates` and `--after` cannot be used together"),
      (2, "--all --delete --select", "`--select` does not go with `--delete`"),
      (2, "--gps --no-gps", "`--gps` and `--no-gps` cannot be used together"),
      (2, "-n 3 --oldest 3", "`-n` and `--oldest` cannot be used together"),
      (2, "--delete --rename", "`--delete` and `--rename` cannot be used together"),
      (2, "--also", "`--also` goes with criteria"),
    ]
    for (command, line, message) in table:
      let got =
        case command
        of 0:
          plot.said(plotDocs, line)
        of 1:
          climbs.said(climbDocs, line)
        else:
          activities.said(activityDocs, line)
      checkpoint line
      check got == message

  test "an option of a mode whose key is not given goes with the key, not with each way of finishing the mode":
    let docs =
      @[
        one("--add", "NAME"),
        one("--search", "TEXT"),
        one("--pick", "N"),
        one("--at", "PLACE"),
        one("--size", "DISTANCE"),
      ] & free
    let g = grammarOf(
      docs,
      "",
      @[
        mode("", ~"list"),
        mode("--search TEXT", ~"suggest"),
        mode(
          "--add NAME (--search TEXT --pick N | --at PLACE) [--size DISTANCE]", ~"add"
        ),
      ],
    )
    check g.said(docs, "--size 1km") == "`--size` goes with `--add NAME`"
    check g.said(docs, "--pick 1") == "`--pick` goes with `--add NAME`"
    check g.said(docs, "--add x --pick 1") == "`--pick` goes with `--search TEXT`"

  test "a choice every form of a mode takes one of keys the mode by the one typed":
    let docs =
      @[flag("--all"), list("--names", "TEXT..."), flag("-v"), flag("--select")] &
      @[flag("--delete"), flag("--retire"), flag("--unretire")] & free
    let g = grammarOf(
      docs,
      "",
      @[
        mode("[--names TEXT...] [-v] [--select]", ~"list"),
        mode("--all [-v] [--select]", ~"every one"),
        mode("[--names TEXT... | --all] ACTION", ~"act"),
      ],
      @[piece("ACTION", "--delete | --retire | --unretire", ~"what to do")],
    )
    check g.said(docs, "--retire -v") == "`-v` does not go with `--retire`"
    check g.said(docs, "--all --delete --select") ==
      "`--select` does not go with `--delete`"
    check g.said(docs, "--retire --unretire") ==
      "`--retire` and `--unretire` cannot be used together"
    check g.said(docs, "--names x --retire") == "fits 2"

  test "the positionals, against the mode that comes closest; with options a mode takes, by the first of them":
    let docs = @[one("-U", "NAME"), flag("--points")] & free
    let g = grammarOf(
      docs,
      "PACKAGE",
      @[
        mode("[-U NAME]", ~"list"), mode("PACKAGE", ~"one"), mode("--points", ~"points")
      ],
    )
    check g.said(docs, "a b") == "one package at most"
    check g.said(docs, "-U db a") == "`-U` takes no package"
    check g.said(docs, "a --points") == "`--points` takes no package"

  test "no two modes overlap and every option can be given":
    for g in [plot, climbs, activities]:
      check g.overlaps.len == 0
      check g.unused.len == 0

  test "completion offers what can still fit a shown mode":
    let t = typed(climbDocs, "--edit X")
    check climbs.stillOpen(t, 16) # --auto
    check not climbs.stillOpen(t, 8) # --select
    check not plot.stillOpen(typed(plotDocs, "--stop"), 2) # --frames
    check not plot.stillOpen(typed(plotDocs, ""), 3) # --frame: only the hidden worker
    check not plot.positionalOpen(typed(plotDocs, "--stop"))
    check plot.positionalOpen(typed(plotDocs, "--file"))
    check not plot.positionalOpen(typed(plotDocs, "ff"))

  test "a line that names what is not there is a bug":
    expect AssertionDefect:
      discard grammarOf(free, "", @[mode("--nothing", ~"")])
    expect AssertionDefect:
      discard grammarOf(@[one("--after", "DAY")], "", @[mode("--after TIME", ~"")])
    expect AssertionDefect:
      discard grammarOf(free, "", @[mode("CRITERIA", ~"")])
    expect AssertionDefect:
      discard grammarOf(free, "", @[mode("[--help", ~"")])

suite "modes: one reader of a command line":
  test "what each word is: an option and its values, an unknown option, a positional":
    let docs = @[
      OptDoc(names: @["--names"], metavar: some("TEXT..."), arity: aList),
      OptDoc(names: @["--shell"], metavar: some("SHELL"), arity: aOptional),
      OptDoc(names: @["-n"], metavar: some("N"), arity: aOne),
      OptDoc(names: @["-v"], arity: aFlag),
    ]
    let r = readWords(
      docs,
      @[
        "x", "--names", "a", "-", "b", "-n", "-3", "--bogus", "--names=c", "-v",
        "--shell",
      ],
    )
    check r.given.mapIt(it.kind) ==
      @[gkPositional, gkOption, gkOption, gkUnknown, gkOption, gkOption, gkOption]
    check r.given[1].values == @["a", "-", "b"] # (a lone `-` is a word, not an option)
    check r.given[2].values == @["-3"] and r.given[2].at == 6
      # (one value: the next word, whatever it is)
    check r.given[4].values == @["c"] and r.given[4].inline
    check r.given[6].values.len == 0 and not r.given[6].missing
    check r.typed.options.mapIt(it[0]) == @[0, 2, 3, 1] and r.typed.positionals == 1
    check readWords(docs, @["-n"]).given[0].missing
  test "leading: the words up to the first that is not an option or its value":
    let docs = @[OptDoc(names: @["--db"], metavar: some("PATH"), arity: aOne)]
    check readWords(docs, @["--db", "x", "map", "--db"], leading = true).rest == 2
    check readWords(docs, @["--db", "x"], leading = true).rest == 2

suite "modes: every command has them":
  test "their lines name only their options, no two modes overlap, and every option can be given":
    for c in commands:
      if c.args.isNil:
        continue
      let args = c.args(Globals(offline: true))
      checkpoint c.name
      check args.modes.len > 0
      let g = grammarOf(args) # (a line that names what is not there fails here)
      check g.overlaps.len == 0
      check g.unused.len == 0
      check g.hiddenMode.isNone or args.modes.countIt(it.hidden) == 1

suite "modes: a line's words, for the usage":
  test "the options and names in order, without brackets, bars or the ellipsis":
    check lineWords(
      "[CRITERIA [--within | --also]] (--names PATTERN... | -n N) [--tags [PATTERN...]]"
    ) ==
      @[
        "CRITERIA", "--within", "--also", "--names", "PATTERN", "-n", "N", "--tags",
        "PATTERN",
      ]
