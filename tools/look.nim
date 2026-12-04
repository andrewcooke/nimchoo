## What styled text looks like with a theme (a tool for trying themes: no part of nch).
##
##     nim c -d:release --hints:off -o:build/look tools/look.nim
##     build/look ~/.cache/nch/system/themes/dark.theme '<good imported> 3 files <hide (1.2s)>'
##     build/look THEME                  # a sample: every style of the theme, nested, lines like those of nch, its scales, and the ties met
##     build/look light                  # a theme by its name: NAME.theme in the cache's themes, else the system standard
##     build/look THEME - < lines.txt    # each line of stdin (read as markup)
##     build/look --plain THEME ...      # without colour, as NO_COLOR would show it
##     build/look --drop-outer THEME ... # a tie drops the outer style (as `nch --drop-on-tie outer`)
##
## The markup is that of `core/markup.nim`: `<NAME text>`, nesting, `\<` `\>` `\\`.  Each TEXT given is a line; a `\n` in one
## (as two characters, typed in the shell) is a newline too, so that a style running over lines can be tried.

import std/[options, os, sequtils, sets, strformat, strutils]
import nimchoo/core/errors
import nimchoo/core/theme
import nimchoo/packages/cache/cache
import nimchoo/packages/themes/choose
import nimchoo/core/markup
import nimchoo/packages/ui/style

const examples = [
  "<good imported> 3 files <hide (1.2s)>",
  "<bad failed> ride.fit: <em not a FIT file> (it ends at byte 12)",
  "<warn note:> the clock of ride.fit jumped back 3m, so the times after it are moved",
  "   id  date        name                  distance",
  "<select   737  2026-11-17  Camino a Farellones     36.7km>",
  "  738  2026-11-18  San Cristóbal            8.4km",
  "<select   739  2026-11-18  Pocuro                       <hide —>>",
  "<em what to read first <hide with a quiet aside> and more>",
]

proc ramp(t: Theme): seq[string] =
  ## For each scale of the theme (its stops: the calendar's `--shade`), a line of sixteen hex digits from stop 0 (0) to
  ## stop 1 (f), each drawn as the program draws a number inside the scale's style (`core/theme`, in HSV).
  var bases: seq[seq[string]]
  for r in t.rules:
    if r.at.isSome and r.names notin bases:
      bases.add r.names
  for base in bases:
    var line = "  "
    for i in 0 .. 15:
      var cell = fmt"<{i / 15:.2f} {i:x}>"
      for name in base:
        cell = fmt"<{name} {cell}>"
      line.add cell
    let name = (base & @["F"]).join("+")
    result.add [fmt"the scale {name}, from 0 to 1:", line, ""]

proc sample(t: Theme): tuple[every, like: seq[string]] =
  ## Made from the styles the theme names alone: each alone and in an alternate row, each inside each of the others, then
  ## each in a sentence; then lines like those of nch, if the theme has the styles nch uses.
  var names: seq[string]
  for r in t.rules:
    if r.names.len == 1 and r.at.isNone and r.names[0] != altStyle:
      names.add r.names[0]
  let width = max(names.mapIt(it.len)) + 2
  var every: seq[string]
  every.add "each style alone, and in an alternate row of a table (inside alt):"
  for name in names:
    every.add fmt"  <{name} {name.alignLeft(width)}> <alt <{name} alt+{name}>>"
  every.add ""
  every.add "each style inside each other style:"
  for name in names:
    var line = fmt"  <{name} {name.alignLeft(width)}>"
    for outer in names:
      if outer != name:
        line.add fmt" <{outer} <{name} {name}>>"
    every.add line
  every.add ""
  every.add "each style in a sentence:"
  for name in names:
    every.add fmt"  some text with <{name} a few words in {name}> in the middle of it"
  every.add ""
  every.add ramp(t)
  # (nch uses the styles of `baseStyles`, whatever a theme has: those it lacks change nothing)
  let lacking = baseStyles.filterIt(it notin names and it != altStyle)
  if lacking.len > 0:
    every.add "(lines like those of nch are shown when the theme has the styles nch uses; it has no " &
      lacking.join(", ") & ", which change nothing in nch)"
    return (every, @[])
  every.add "lines like those of nch:"
  (every, @examples)

proc show(t: Theme, text: string, colour: bool, ties: TieLog) =
  try:
    for line in parseMarkup(text):
      echo Paint(theme: t, colour: colour, ties: ties).shown(line)
  except MarkupError as e:
    echo fmt"({e.msg}) {text}"

proc whereThemesAre(): string =
  ## Where the themes are, to say with a usage or a file that cannot be read.
  let cache = cacheDir()
  result =
    "the built-in themes are in src/nimchoo/packages/ui/ (dark.theme, light.theme)"
  if cache.isSome:
    let names = themeNames(cache).mapIt(it & themeExtension).join(", ")
    result.add fmt"; nch uses those in {themesDir(cache.get)} ({names})"

proc main() =
  var args = commandLineParams()
  let colour = "--plain" notin args
  let dropOuter = "--drop-outer" in args
  args = args.filterIt(it notin ["--plain", "--drop-outer"])
  if args.len == 0:
    quit "usage: look [--plain] [--drop-outer] THEME|NAME [TEXT... | -]\n(" &
      whereThemesAre() & ")", 2
  # THEME is a file, else the name of a theme: the file of that name in the cache's themes (as nch would use it), else the
  # system standard of that name
  var path = args[0]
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
  var t: Theme
  try:
    t = parseTheme(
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
  if dropOuter:
    t.dropOnTie = tdOuter
  let ties = TieLog()
  let texts = args[1 ..^ 1]
  if texts.len > 0:
    for text in texts:
      if text == "-":
        for l in stdin.lines:
          show(t, l, colour, ties)
      else:
        show(t, text.replace("\\n", "\n"), colour, ties)
  else:
    # (the ties of the lines like nch's only: every pair of styles meets in the rest)
    let (every, like) = sample(t)
    for text in every:
      show(t, text, colour, nil)
    for text in like:
      show(t, text, colour, ties)
  if ties.found.len > 0:
    echo ""
    echo fmt"the ties met (each drops the {t.dropOnTie} style), where no one rule gives a property:"
    for tie in ties.found:
      echo "  " & tie

main()
