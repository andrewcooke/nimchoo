import ../../support/rooms
import std/[options, sequtils, strutils, unicode, unittest]
import nimchoo/packages/util/args/[args, usage]
import ../../support/styles

func doc(names: openArray[string], metavar, help: string): OptDoc =
  OptDoc(
    names: @names,
    metavar: (if metavar.len > 0: some(metavar) else: none(string)),
    help: plain(help),
    arity: (if metavar.len > 0: aOne else: aFlag),
  )

func tableLines(header: seq[string], rows: seq[seq[string]], width: int): seq[Line] =
  ## (the tests write cells as text)
  tableLines(header, rows.mapIt(it.mapIt(plain(it))), width)

proc shownOptionLines(docs: seq[OptDoc], width: int): seq[string] =
  ## The option lines as they are shown without colour.
  optionLines(docs, width).mapIt(it.text)

suite "usage: wrapping":
  test "lines are broken at spaces, not beyond the width":
    check wrap("one two three four", 9) == @["one two", "three", "four"]
    check wrap("a b", 80) == @["a b"]
    # (characters, not bytes: "farellones₂" and "Arrayán" are 11 and 7 wide)
    check wrap("farellones₂ cabra", 17) == @["farellones₂ cabra"]
    check wrap("El Arrayán sube", 15) == @["El Arrayán sube"]
    check wrap("El Arrayán sube", 14) == @["El Arrayán", "sube"]
  test "a word longer than the width has a line of its own":
    check wrap("a verylongword b", 5) == @["a", "verylongword", "b"]
  test "a newline starts a new line":
    check wrap("one\ntwo three", 80) == @["one", "two three"]
  test "two spaces after a full stop stay, unless the line ends there":
    check wrap("end.  Next one", 80) == @["end.  Next one"]
    check wrap("end.  Next one", 5) == @["end.", "Next", "one"]

suite "usage: prose":
  test "paragraphs have a blank line between them; the steps of a numbered list do not, and go on under their text":
    let lines = proseLines(
      @[
        ~"Found in these steps:",
        ~"1. Start with all your activities.",
        ~"2. If `--within`, keep only those in the current selection.",
        ~"After the steps.",
      ],
      30,
    )
    check lines.mapIt(it.text) ==
      @[
        "Found in these steps:", "", "1. Start with all your", "   activities.",
        "2. If --within, keep only", "   those in the current", "   selection.", "",
        "After the steps.",
      ]

  test "an indented step is a step inside the one before: in the list, and going on under its own text":
    let lines = proseLines(
      @[
        ~"5. For each place:",
        ~"   6. Apply the filters, combined with and.",
        ~"9. Invert.",
      ],
      30,
    )
    check lines.mapIt(it.text) ==
      @[
        "5. For each place:", "   6. Apply the filters,", "      combined with and.",
        "9. Invert.",
      ]

suite "usage: the option list":
  test "a value that may be left out is in brackets":
    check shownOptionLines(
      @[
        OptDoc(
          names: @["--shell"],
          metavar: some("SHELL"),
          help: plain("which"),
          arity: aOptional,
        )
      ],
      80,
    ) == @["  --shell [SHELL]  which"]
  test "names, the value, and the help in a column":
    check shownOptionLines(
      @[
        doc(["--all"], "", "every activity"),
        doc(["-n", "--newest"], "N", "only the N newest"),
      ],
      80,
    ) == @["  --all           every activity", "  -n, --newest N  only the N newest"]
  test "long help is wrapped under its own column":
    let lines = shownOptionLines(
      @[doc(["--sport"], "A B", "one two three four five six seven eight")], 36
    )
    check lines ==
      @["  --sport A B  one two three four five six", "               seven eight"]
  test "a label that is too long leaves the help for the next line":
    let lines = shownOptionLines(
      @[
        doc(["--a-very-long-option-name"], "SOMETHING", "text"),
        doc(["-x"], "", "short"),
      ],
      80,
    )
    check lines ==
      @["  --a-very-long-option-name SOMETHING", "      text", "  -x  short"]
  test "an option with no help is still listed":
    check shownOptionLines(@[doc(["--odd"], "", "")], 80) == @["  --odd"]
  test "the width of the help has a floor, so a narrow terminal does not make a line a word long":
    let lines = shownOptionLines(
      @[doc(["--x"], "", "aaa bbb ccc ddd eee fff ggg hhh iii jjj kkk lll")], 10
    )
    check lines.len < 12
    for l in lines:
      check l.len <= 40

suite "usage: from a spec":
  test "every option of a spec is in the usage, with its value and its help":
    type P = object
      yes: bool
      n: int

    let spec = Spec[P](
      opts: @[
        flag(P, ["-y", "--yes"], yes, ~"say yes"),
        whole(P, ["-n"], n, 1, 9, "a digit", "N", ~"a number"),
      ]
    )
    let shown = shownOptionLines(spec.docs, 80).join("\n")
    check "-y, --yes" in shown and "-n N" in shown and "say yes" in shown
    check spec.docs[1].arity == aOne and spec.docs[0].arity == aFlag

suite "wrap: documentation":
  test "paragraphs and lists keep their shape":
    check rst(
      "one two three\nfour\n\n* item one is long\n  and goes on\n* item two", 14
    ) == "one two three\nfour\n\n* item one is\n  long and\n  goes on\n* item two"

suite "usage: tables":
  test "the columns line up between lines, the headings over a rule, the last column wrapped under itself":
    let ls = tableLines(
        @["subject", "frame", "what it is"],
        @[
          @["activities", "routes*", "the route of each activity"],
          @[
            "activities", "heat",
            "how often each place was visited, in cells of about 100 m",
          ],
        ],
        60,
      )
      .mapIt(it.text)
    check ls[0] == "  subject    │ frame   │ what it is"
    check ls[1].startsWith(
      "  ───────────┼─────────┼────"
    )
    check ls[2] == "  activities │ routes* │ the route of each activity"
    check ls[3].startsWith("  activities │ heat    │ how often each place")
    check ls.len == 5 and ls[4].startsWith("             │         │ ") and
      not ls[4].runeAt(ls[4].runeOffset(25)).isWhiteSpace
    check ls.allIt(it.runeLen <= 60)
    check ls[1].runeLen == ls.mapIt(it.runeLen).max # (the rule as wide as the table)
  test "a name with an accent does not upset the columns":
    let ls =
      tableLines(@["a", "b"], @[@["Ñuñoa", "x"], @["ab", "y"]], 60).mapIt(it.text)
    let bar = "│".runeAt(0)
    check ls[2].toRunes.find(bar) == ls[3].toRunes.find(bar)
      # (counted in characters, not bytes)
    check ls[2].toRunes.find(bar) == 8
  test "a narrow width still leaves the last column room":
    let ls = tableLines(
        @["a", "b"], @[@["x", "one two three four five six seven eight"]], 10
      )
      .mapIt(it.text)
    check ls.allIt(it.runeLen <= 2 + 1 + 3 + 30)

suite "usage: what is typed is in cmd":
  test "the names and the value of an option":
    let ls = optionLines(@[doc(["-n", "--newest"], "N", "only the N newest")], 80)
    check ls[0] ==
      @[span("  "), span("-n, --newest N", "code"), span("  only the N newest")]

  test "each command line of the synopsis, not the indent; usage: in em":
    let ls = synopsisLines("usage: nch a [-v]\n       nch a --all")
    check ls[0] == @[span("usage:", "em"), span(" "), span("nch a [-v]", "code")]
    check ls[1] == @[span("       "), span("nch a --all", "code")]
    check ls.plainText == "usage: nch a [-v]\n       nch a --all"

  test "the parts of a usage come in one order, a blank line between each two, an empty part left out; a section under its heading, lower case":
    let ls = usageOf(
      "usage: nch a",
      80,
      notes = @[plain("the notes")],
      sections = @[("Kinds", @[plain("  x")])],
      intro = @[plain("the introduction")],
    )
    check ls.plainText == "usage: nch a\n\nthe introduction\n\nthe notes\n\nkinds:\n  x"
    check ls[^2] == @[span("kinds:", "em")]

suite "usage: laid out as it is drawn":
  test "the help of the options starts in one column without colour too, and no line is wider than the room":
    let docs = @[
      doc(["-n", "--newest"], "N", "only the N newest"),
      doc(
        ["--all"],
        "",
        "every one, and a help long enough to be wrapped at least once over the room given here",
      ),
    ]
    for marked in [false, true]:
      let drawn = optionLines(docs, room(60, marked)).mapIt(it.drawnText(marked))
      var starts: seq[int]
      for d in drawn:
        if d.startsWith("  `") or d.startsWith("  -"):
          starts.add d.runeLen - d.strip(trailing = false).runeLen
            # (not checked: the lead)
      let helpAt = drawn.filterIt("only the" in it)[0].find("only the")
      check drawn.filterIt("every one" in it)[0].find("every one") == helpAt
      for d in drawn:
        check d.runeLen <= 60

suite "usage: the synopsis made from the modes":
  let modes = @[
    mode("[SUBJECT] [--x N]", plain("show it")),
    mode("--file", plain("make its files")),
    mode("--worker", plain("for the server"), hidden = true),
    mode("--stop", plain("stop the server")),
  ]

  test "a line for each shown mode, the options before the command on the first, the summaries in a column":
    let lines = modeSynopsis("cmd", hoDbAndUser, modes, 100).mapIt(it.plainText)
    check lines.len == 3
    # (without colour, what is typed is between backticks)
    check lines[0].startsWith(
      "usage: `nch [--db PATH] [--user NAME] cmd [SUBJECT] [--x N]`"
    )
    check lines[1].startsWith("       `nch cmd --file`")
    check lines[2].startsWith("       `nch cmd --stop`")
    check not lines.anyIt("worker" in it or "for the server" in it)
    let column = lines[0].find("show it")
    check column > 0 and lines[1].find("make its files") == column and
      lines[2].find("stop the server") == column
    check lines.allIt(it.runeLen <= 100)

  test "a line too long for a column has its summary under it, and is broken between words":
    let lines = modeSynopsis("cmd", hoDbAndUser, modes, 50).mapIt(it.plainText)
    check lines.allIt(it.runeLen <= 50)
    check lines[0].startsWith("usage: `nch [--db PATH]")
    check lines[1].startsWith("           ") # (the rest of the first line, under it)
    check lines.anyIt(it.strip == "show it")

  test "a synopsis is never broken between an option and its value":
    let long = @[
      mode(
        "--add NAME (--at LAT,LON | --near PLACE) [--size DISTANCE]", plain("make one")
      )
    ]
    for width in 30 .. 90:
      for line in modeSynopsis("cmd", hoNone, long, width).mapIt(it.plainText):
        let l = line.strip(chars = Whitespace + {'`'})
        check not l.endsWith("--size") and not l.startsWith("DISTANCE")
        check not l.endsWith("--at") and not l.endsWith("--add")

  test "after the lines, what each piece they name stands for, outer first, broken between words under itself":
    let withPieces = @[
      mode("CRITERIA [--select]", plain("what they find")),
      mode("--worker [UNSEEN]", plain("for the server"), hidden = true),
    ]
    let pieces = @[
      piece("PLACE", "[--from LAT,LON] [--near LAT,LON]", plain("a place")),
      piece("UNSEEN", "--frame F", plain("a frame")),
      piece("CRITERIA", "[--names TEXT...] [PLACE]", plain("criteria")),
    ]
    let lines = modeSynopsis("cmd", hoNone, withPieces, 100, pieces).mapIt(it.plainText)
    check lines[1] == "where: `CRITERIA` is `[--names TEXT...] [PLACE]`"
    check lines[2] == "       `PLACE`    is `[--from LAT,LON] [--near LAT,LON]`"
    check lines.len == 3 # (UNSEEN is named only by the hidden mode)
    let narrow = modeSynopsis("cmd", hoNone, withPieces, 40, pieces).mapIt(it.plainText)
    check narrow.allIt(it.runeLen <= 40)
    # (in colour, the backticks are not drawn: the rest is under the definition's first word)
    let at = narrow[^1].len - narrow[^1].strip(trailing = false).len
    check at == "       PLACE    is ".len

suite "usage: the options in the synopsis's order, under the pieces":
  func o(name: string): OptDoc =
    OptDoc(names: @[name], arity: aFlag, help: plain("help of " & name))

  let pieces = @[
    piece("PLACE", "[--from] [--near]", plain("")),
    piece("CRITERIA", "[--names] [PLACE] [--radius] [LIMIT]", plain("")),
    piece("LIMIT", "-n | --oldest", plain("")),
  ]
  let docs = @[
    o("-h"),
    o("--select"),
    o("--oldest"),
    o("--radius"),
    o("--near"),
    o("--from"),
    o("--names"),
    o("-n"),
    o("--frame"),
    o("--all"),
  ]

  func names(ls: seq[ListedOption]): seq[string] =
    ls.mapIt(it.doc.names[0] & (if it.under.isSome: "@" & it.under.get
      else: ""))

  test "each where the synopsis first writes it; a piece whole where it is first named, under the outermost":
    let modes = @[
      mode("[--select]", plain("")),
      mode("--all [-n]", plain("")),
      mode("CRITERIA [--select]", plain("")),
      mode("--frame", plain(""), hidden = true),
    ]
    check names(listed(docs, modes, pieces)) ==
      @[
        "--select", "--all", "--names@CRITERIA", "--from@CRITERIA", "--near@CRITERIA",
        "--radius@CRITERIA", "-n@CRITERIA", "--oldest@CRITERIA", "--frame", "-h",
      ]
        # (`-n`, written by `--all` first, is listed with its piece; the hidden mode's after; `-h`, in no line, last)

  test "the lines: a heading for each run under a piece, the help in one column":
    let ls = listed(docs, @[mode("[--names] [PLACE] [--select]", plain(""))], pieces)
    check names(ls)[0 .. 3] == @["--names", "--from@PLACE", "--near@PLACE", "--select"]
    let lines = optionLines(ls, room(80, marked = true)).mapIt(it.plainText)
    check lines[0].startsWith("  `--names`")
    check lines[1] == "  `PLACE`:"
    check lines[2].startsWith("    `--from`")
    check lines[4].startsWith("  `--select`")
    let column = lines[0].find("help of")
    check lines.filterIt("help of" in it).allIt(it.find("help of") == column)
