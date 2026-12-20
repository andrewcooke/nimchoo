## What the styles of the summaries look like with a theme (a tool for trying themes: no part of nch).
##
##     nim c -d:release --hints:off -o:build/look tools/look.nim
##     build/look dark                   # the combinations of styles the summaries use, and the window's marks over them
##     build/look THEME                  # a theme file; a NAME is NAME.theme in the cache's themes, else the built-in one
##     build/look THEME TEXT...          # each TEXT as markup (`<good imported> 3 files <hide (1.2s)>`)
##     build/look THEME - < lines.txt    # each line of stdin as markup (`nch --no-style ...` writes it)
##     build/look --plain THEME ...      # without colour, as NO_COLOR would show it
##     build/look dark | less -r         # in a pager: `less -r` (`-R` drops the clearing to the edge in the base's
##                                       # background; `more` counts colour codes as text, and breaks lines in them)
##
## The combinations are those of every summary nch prints (`nch --no-window --no-style summary SUBJECT`, for each subject
## that has one: about a minute, for the activities of the selection), kept in build/look-summary.txt and made again only
## when nch has been built since (the `nch` beside this directory, else the one on the path).  The window draws its marks
## (`cursor`, `jump`, `sort`, `sorted`, `fold`) inside the styles of the cell they are on, and a row opened from (`source`)
## outside them: they are shown so.  A TEXT is markup as in `core/markup.nim`: `<NAME text>`, nesting, `\<` `\>` `\\`; a
## `\n` in one (two characters, typed in the shell) is a newline.

import
  std/[
    algorithm, options, os, osproc, sequtils, sets, strformat, strutils, tables, times,
    unicode,
  ]
import nimchoo/core/[errors, line, markup, theme]
import nimchoo/pkg/library/ui/style
import nimchoo/pkg/resource/cache/cache
import nimchoo/pkg/resource/themes/choose

const
  repository = currentSourcePath().parentDir.parentDir
  stored = repository / "build" / "look-summary.txt"
  exampleRunes = 24 ## the most of a combination's example shown
  rows = [@[], @["alt"], @["select"], @["alt", "select"]]
    ## the styles a row of a table may be in (the alternate rows, the selection), outermost first
  sourceRows = [
    @["source"], @["alt", "source"], @["source", "select"], @["alt", "source", "select"]
  ]
    ## those of the row of the thing a summary was opened from (`source`: inside `alt`, outside `select`)

type
  Summary = tuple[subject, markup: string] ## what nch printed of a subject

  Combination = object ## styles met nested, outermost first, in the summaries
    styles: seq[string]
    example: string ## the first text met in them that is not blank
    subjects: seq[string]

func styled(text: string, styles: seq[string]): Span =
  Span(text: text, styles: styles.mapIt(StyleName(it)))

func padded(text: string, width: int): string =
  ## Padded with spaces to `width` characters (not bytes: the names of places have accents).
  text & spaces(max(0, width - text.runeLen))

proc nchPath(): string =
  result = repository / "nch"
  if not fileExists(result):
    result = findExe("nch")
  if result.len == 0:
    quit "look: no nch, beside tools/ or on the path, to print the summaries", 1

proc stampOf(nch: string): string =
  ## What says which build of nch printed the summaries kept.
  fmt"{nch} {getFileSize(nch)} {getLastModificationTime(nch).toUnix}"

proc run(nch: string, args: varargs[string]): Option[string] =
  ## What nch writes for programs with these arguments; none if it fails (its complaint is not wanted).
  let (output, code) =
    execCmdEx(quoteShellCommand(@[nch, "--no-window"] & @args) & " 2>/dev/null")
  if code == 0:
    some(output)
  else:
    none(string)

proc subjectsOf(nch: string): seq[string] =
  ## The subjects, as nch lists those contributed to `subject/subjects`: "  `climbs`   `climbs`   activity/...".
  let listed = run(nch, "packages", "--point", "subject/subjects")
  if listed.isNone:
    quit "look: nch did not list its subjects (nch packages --point subject/subjects)",
      1
  for line in listed.get.splitLines:
    let cells = line.split('`')
    if line.startsWith("  `") and cells.len >= 5:
      result.add cells[3]

proc printed(nch: string): seq[Summary] =
  ## The summaries of every subject that has one, as markup.
  for subject in subjectsOf(nch):
    let markup = run(nch, "--no-style", "summary", subject)
    if markup.isSome: # (otherwise it has no summary)
      result.add (subject, markup.get)

proc summaries(): seq[Summary] =
  ## The summaries kept, if nch has not been built since they were printed; otherwise printed again, and kept.
  let nch = nchPath()
  let stamp = stampOf(nch)
  if fileExists(stored):
    let parts = readFile(stored).split("\n\x1e")
    if parts[0] == stamp:
      for part in parts[1 ..^ 1]:
        let (subject, markup) = (part.split('\n', 1)[0], part.split('\n', 1)[1])
        result.add (subject, markup)
      return
  stderr.writeLine fmt"look: printing the summaries with {nch} (once for each build of it: a minute or so)"
  result = printed(nch)
  createDir(stored.parentDir)
  writeFile(stored, stamp & result.mapIt("\n\x1e" & it.subject & "\n" & it.markup).join)

proc combinations(printed: seq[Summary]): seq[Combination] =
  ## Every nesting of styles a span is in, in the summaries, by name.
  var found = initOrderedTable[string, Combination]()
  for (subject, markup) in printed:
    let lines =
      try:
        parseMarkup(markup)
      except MarkupError as e:
        quit fmt"look: the summary of {subject} is not markup: {e.msg}", 1
    for line in lines:
      for span in line:
        if span.styles.len == 0:
          continue
        let styles = span.styles.mapIt($it)
        let key = styles.join("+")
        var c = found.getOrDefault(key, Combination(styles: styles))
        if c.example.len == 0 and span.text.strip.len > 0:
          let text = span.text.strip
          c.example =
            if text.runeLen > exampleRunes:
              $text.toRunes[0 ..< exampleRunes] & "…"
            else:
              text
        if subject notin c.subjects:
          c.subjects.add subject
        found[key] = c
  result = toSeq(found.values)
  result.sort(
    proc(a, b: Combination): int =
      cmp(a.styles.join("+"), b.styles.join("+"))
  )

proc sample(printed: seq[Summary]): seq[Line] =
  ## The base, then each combination as printed and under the cursor (which may be on any cell); the window's marks,
  ## each where the window puts it, alone and under the cursor; then the styles nch uses that the summaries do not.
  let found = combinations(printed)
  let width = max(found.mapIt(it.styles.join("+").runeLen)) + 2
  result.add plain(
    fmt"the {found.len} combinations of styles in the summaries of " &
      printed.mapIt(it.subject).join(", ") &
      ": as printed, and under the window's cursor"
  )
  result.add @[
    span("  " & padded("(base)", width)),
    span("plain text"),
    span("  "),
    styled("plain text", @["cursor"]),
    span("  "),
    styled(
      "(the rest of every row is cleared to the window's edge in the base's background: no spaces)",
      @["hide"],
    ),
  ]
  for c in found:
    let text = (if c.example.len > 0: c.example else: c.styles.join("+"))
    var line = @[span("  " & padded(c.styles.join("+"), width))]
    for mark in [@[], @["cursor"]]:
      line.add styled(text, c.styles & mark)
      line.add span("  ")
    result.add line
  result.add plain("")
  result.add plain(
    "the window's marks, each where it puts them, alone and under the cursor:"
  )
  let marks = [
    ("sort", "a heading that sorts", @[@["em", "sort"]], "gain"),
    ("sorted", "the one sorted by", @[@["em", "sorted", "sort"]], "gain"),
    ("fold", "a section's mark", @[@["fold"]], "+ - ="),
    (
      "jump",
      "a name that opens, in each kind of row",
      rows.mapIt(it & @["jump"]),
      "a name",
    ),
    (
      "source",
      "the row opened from, its name",
      sourceRows.mapIt(it & @["jump"]),
      "a name",
    ),
  ]
  let markWidth = max(marks.mapIt(it[0].len + it[1].len)) + 4
  for (name, what, nestings, text) in marks:
    var line = @[span("  " & padded(fmt"{name} ({what})", markWidth))]
    for styles in nestings:
      line.add styled(text, styles)
      line.add span(" ")
      line.add styled(text, styles & @["cursor"])
      line.add span("  ")
    result.add line
  result.add plain(
    "(the cursor is inside the styles of the cell it is on; a header's mark and name are under it together)"
  )
  let met = found.mapIt(it.styles).concat
  let shown = marks.mapIt(it[2]).concat.concat & @["cursor", "source"]
  let others = baseStyles.filterIt(it notin met and it notin shown)
  if others.len > 0:
    result.add plain("")
    result.add plain(
      "the other styles nch uses (in messages, listings and the rest), alone, in a sentence, and in an alternate row:"
    )
    let otherWidth = max(others.mapIt(it.len)) + 2
    for name in others:
      result.add @[
        span("  " & padded(name, otherWidth)),
        styled(name, @[name]),
        span("  some text with "),
        styled("a few words in " & name, @[name]),
        span(" in the middle  "),
        styled("alt+" & name, @["alt", name]),
      ]

proc whereThemesAre(): string =
  ## Where the themes are, to say with a usage or a file that cannot be read.
  let cache = cacheDir()
  result =
    "the built-in themes are in src/nimchoo/pkg/library/ui/ (dark.theme, light.theme)"
  if cache.isSome:
    let names = themeNames(cache).mapIt(it & themeExtension).join(", ")
    result.add fmt"; nch uses those in {themesDir(cache.get)} ({names})"

proc themeOf(given: string): Theme =
  ## The theme in the file `given`, else the theme of that name: the file of that name in the cache's themes (as nch
  ## would use it), else the built-in one.
  var path = given
  var text = none(string)
  let cache = cacheDir()
  if not fileExists(path) and isThemeName(path):
    if cache.isSome and fileExists(themesDir(cache.get) / (path & themeExtension)):
      path = themesDir(cache.get) / (path & themeExtension)
    else:
      for b in builtInThemes:
        if b.name == path:
          text = some(b.text)
          path = fmt"the built-in {b.name}"
  try:
    parseTheme(
      if text.isSome:
        text.get
      else:
        readFile(path)
    )
  except IOError as e:
    let why =
      if fileExists(path):
        fmt"cannot read {path}: {e.msg}"
      else:
        fmt"no file or theme is called {path}"
    quit fmt"look: {why}" & "\n(" & whereThemesAre() & ")", 1
  except ThemeError as e:
    quit fmt"look: {path}: {e.msg}", 1

proc showMarkup(paint: Paint, text: string) =
  try:
    for line in parseMarkup(text):
      echo paint.shown(line) & paint.toEdge
  except MarkupError as e:
    echo fmt"({e.msg}) {text}"

proc main() =
  var args = commandLineParams()
  let painting = (if "--plain" in args: pnPlain else: pnColour)
  args = args.filterIt(it != "--plain")
  if args.len == 0:
    quit "usage: look [--plain] THEME|NAME [TEXT... | -]\n(" & whereThemesAre() & ")", 2
  let paint = Paint(theme: themeOf(args[0]), painting: painting, ties: TieLog())
  let texts = args[1 ..^ 1]
  if texts.len == 0:
    for line in sample(summaries()):
      echo paint.shown(line) & paint.toEdge
  for text in texts:
    if text == "-":
      for l in stdin.lines:
        showMarkup(paint, l)
    else:
      showMarkup(paint, text.replace("\\n", "\n"))
  if paint.ties.found.len > 0:
    echo ""
    echo "the ties met (each drops the outer style), where no one rule gives a property:"
    for tie in paint.ties.found:
      echo "  " & tie

main()
