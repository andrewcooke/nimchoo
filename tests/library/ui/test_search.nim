import std/[options, sequtils, strutils, tables, unittest]
import nimchoo/core/[keys, line, markup, tabular]
import
  nimchoo/pkg/library/ui/[bindings, laidout, matches, pages, search, vocabulary, window]
import ../../support/rooms

const r: Room = (60, 12)

func key(c: char): Key =
  Key(kind: kkChar, c: c)

suite "search: the text typed":
  test "characters are added, a letter with an accent byte by byte; Backspace takes the last; with none left it cancels":
    var text = ""
    for c in "Peñ":
      let after = text.edited(key(c))
      check after.what == tyText
      text = after.text
    check text == "Peñ"
    check "Pe\xc3".searchable == "" # (half a letter: nothing to look for yet)
    check "Peñ".searchable == "pen"
    check "Peñ".edited(key('\x7f')) == (tyText, "Pe")
    check "".edited(key('\x7f')).what == tyCancel

  test "Enter keeps, Esc cancels, an arrow keeps and is the window's, a resize does nothing":
    check "a".edited(key('\r')).what == tyKeep
    check "a".edited(key('\e')).what == tyCancel
    check "a".edited(key('\x03')).what == tyOther
    check "a".edited(Key(kind: kkDown)).what == tyOther
    check "a".edited(Key(kind: kkInterrupted)).what == tyStay
    check "q".edited(key('n')) == (tyText, "qn") # (letters that are keys are text)

  test "every match in a place, without case or accents, by its columns; none across places":
    let d = plain("El Arrayán arrayan").asDrawn(dwColour)
    check d.matchesIn(Place(first: 0, last: 18), "arrayan").mapIt((it.first, it.last)) ==
      @[(3, 10), (11, 18)]
    check d.matchesIn(Place(first: 0, last: 8), "arrayan").len == 0
    check d.matchesIn(Place(first: 0, last: 18), "").len == 0

func table(names: seq[string], number: int, all: bool): Laid =
  ## A table of names, every other one selected (the others only with `all`).
  var g = grid(@["name"])
  var keys: seq[int]
  for k, n in names:
    if all or k mod 2 == 0:
      g.rows.add row(@[plain(n)], selectedIf(k mod 2 == 0))
      keys.add k
  tableOf(ruledRows(g, r.boundless), r, keys = some(keys), number = some(number))

func text(room: Room, folds: Choices): Laid =
  ## Two sections; the first of two tables that show no things.
  func section(name: string, tables: seq[seq[string]]): Laid =
    var t = textOf(@[plain(""), ~"<em {name}>"], r)
    let all = folds.foldOf(name, true) == fdAll
    for k, names in tables:
      if all or k > 0: # (nothing selected in the first)
        t = t & table(names, k, all)
    t.section(name, @[1], heads = @[Headed(title: 0 .. 0)], selectable = true)

  section("rides", @[@["Farellones", "Peñalolén"], @["Peñaflor", "Lo Curro"]]) &
    section("climbs", @[@[], @["Cuesta Barriga", "Cerro Los Peñones"]])

func under(v: View): string =
  ## The line the cursor is on.
  v.showing.folded.lines[v.cursor.get.line].line.text

func typing(v: View, typed: string): tuple[search: Option[Search], view: View] =
  var (s, now) = (some(v.searching(r)), v)
  for c in typed:
    let after = s.get.keyed(now, key(c), "", r)
    (s, now) = (after.search, after.view)
  (s, now)

suite "search: in the window":
  let folded =
    opened(text, Choices(folds: {"rides": fdFolded, "climbs": fdFolded}.toTable), r)

  test "the cursor goes to the first match as it is typed, its section opened as far as it takes":
    let (s, v) = folded.typing("pen")
    check s.get.typing
    check v.under == "Peñalolén" # (not selected: its section shows all)
    check v.showing.choices.foldOf("rides", true) == fdAll
    check v.showing.choices.foldOf("climbs", true) == fdFolded # (no more than it takes)
    let (_, w) = folded.typing("penaf")
    check w.under == "Peñaflor"
    check w.showing.choices.foldOf("rides", true) == fdSelected
      # (from where it began: what "pen" opened is not kept)

  test "n and p go to the next and the one before, opening sections, round the ends":
    let (typed, v) = folded.typing("pen")
    let kept = typed.get.keyed(v, key('\r'), "", r)
    check kept.done and not kept.search.get.typing
    let s = kept.search.get
    var now = kept.view
    var seen: seq[string]
    for k in 1 .. 4:
      now = now.matched(s, mvMatchNext, r)
      seen.add now.under
    check seen == @["Peñaflor", "Cerro Los Peñones", "Peñalolén", "Peñaflor"]
    check now.matched(s, mvMatchPrevious, r).under == "Peñalolén"
    check now.showing.choices.foldOf("climbs", true) == fdAll

  test "two tables of a section that show no things are told apart":
    let (_, v) = folded.typing("curro")
    check v.under == "Lo Curro" # (not Peñalolén, the same row of the table before it)

  test "Esc goes back to where it began, its folds too; so does Enter with no match":
    let (s, v) = folded.typing("pen")
    let after = s.get.keyed(v, key('\e'), "", r)
    check after.search.isNone and after.done
    check after.view.cursor == folded.cursor
    check after.view.showing.choices == folded.showing.choices
    let (none0, w) = folded.typing("zzz")
    check w.cursor == folded.cursor
    check none0.get.keyed(w, key('\r'), "", r).search.isNone

  test "Enter with nothing typed looks for the last text again, from the next place on; an arrow keeps the search and is not used up":
    let (_, v) = folded.typing("pen")
    let again = v.searching(r).keyed(v, key('\r'), "pen", r)
    check again.search.get.text == "pen"
    check again.view.under == "Peñaflor"
    let (s, w) = folded.typing("pen")
    let arrow = s.get.keyed(w, Key(kind: kkDown), "", r)
    check not arrow.done and arrow.search.isSome and arrow.view.under == "Peñalolén"

  test "the match is in `match`, and the status line says which it is of how many":
    let (s, v) = folded.typing("pen")
    let p = page(v.showing, v.at, Around(), r, v.cursor, s)
    check p.mapIt(it.spans).concat.filterIt(styleName"match" in it.styles).mapIt(
      it.text
    ) == @["Peñ", "Peñ"]
    check p[^1].text == "/pen_ 1 of 3 · Enter: keep it · Esc: back"
    let (z, w) = folded.typing("zzz")
    check "/zzz_ not found" in page(w.showing, w.at, Around(), r, w.cursor, z)[^1].text

  test "n and p are the search's only while there is one; / begins one":
    check moveOf(key('n'), paging = true, searching = true) == mvMatchNext
    check moveOf(key('p'), searching = true) == mvMatchPrevious
    check moveOf(key('n'), paging = true) == mvNext
    check moveOf(key('/')) == mvSearch
    check moveOf(Key(kind: kkRight, shift: true), paging = true, searching = true) ==
      mvNext
