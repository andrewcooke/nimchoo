import std/[options, os, sets, strutils, unittest]
import nimchoo/core/[line, markup]
import nimchoo/pkg/library/ui/[style, units, vocabulary]
import ../../support/sources

suite "vocabulary: the events":
  test "each has its own word, and the word finds it again":
    var words: HashSet[string]
    for e in LogEvent:
      check ($e).len > 0
      check $e notin words
      words.incl $e
      check parseEvent($e) == some(e)
  test "an unknown word is none":
    for w in ["", "warning", "Failed", "failed ", "imports"]:
      check parseEvent(w).isNone

suite "vocabulary: the styles":
  test "the ones that matter":
    check $style(leImported) == "good"
    check style(leSaved) == style(leImported)
    check $style(leFailed) == "bad"
    check $style(leAdvisory) == "warn"
    check $style(leDuplicate) == "hide"
    check style(leUnchanged) == style(leDuplicate)
  test "the server's words: served is hidden, denied is bad":
    check $style(leServed) == "hide"
    check $style(leDenied) == "bad"
    check $style(leTheme) == "warn"
  test "bookkeeping words are hidden":
    for e in [leStart, leRun, leExit, leDone, leNote]:
      check $style(e) == "hide"
  test "a span takes the style of its event":
    check span("x", leFailed).styles == @[style(leFailed)]
    check span("x", leFailed).text == "x"
  test "no two of the words that carry a meaning have the same style":
    check style(leImported) != style(leFailed)
    check style(leFailed) != style(leAdvisory)
    check style(leAdvisory) != style(leDuplicate)
  test "the selection has a style of its own":
    check $selectedStyle == "select"

suite "vocabulary: the last line of a list":
  test "how many, of how many if known, the noun agreeing with the last number":
    check listDone(11, some 1113, "activity", "activities").plainText ==
      "11 of 1,113 activities"
    check listDone(1, some 1, "climb", "climbs").plainText == "1 of 1 climb"
    check listDone(3, none(int), "user", "users").plainText == "3 users"
    check listDone(1, none(int), "user", "users").plainText == "1 user"
    check listDone(0, some 30, "package", "packages").plainText == "0 of 30 packages"
    check listDone(2, none(int), "activity", "activities", extra = ~", {km(1000.0)}").markupOf ==
      "2 activities, 1.0<unit km>"
  test "the count is in the selection's style when the list is the selection":
    check listDone(2, none(int), "x", "xs", selected = true)[0].styles ==
      @[selectedStyle]
    check listDone(2, none(int), "x", "xs")[0].styles.len == 0
  test "every list command ends with it":
    # (a source check, as the rule is one of the helpers: a list that builds its own last line is the next drift)
    for (file, lister) in [
      ("pkg/spine/user/command.nim", "userLines"),
      ("pkg/reference/names/command.nim", "table(k, shown"),
      ("pkg/reference/names/command.nim", "suggestionLines"),
      ("introspect.nim", "summaryOf"),
      ("pkg/activity/sectors/kindcommand.nim", "countLive"),
      ("pkg/activity/activities/table.nim", "footerLine"),
    ]:
      let text = readFile(repository / "src" / "nimchoo" / file)
      check lister in text
      check "listDone" in text

suite "vocabulary: the lines that follow a step":
  test "how far it has got, plain, the noun agreeing with the total":
    check progressLine("naming", 120, 1114, "activity", "activities") ==
      plain("naming 120 / 1,114 activities")
    check progressLine("deleting", 1, 1, "activity", "activities").text ==
      "deleting 1 / 1 activity"
  test "what it has made, its parts joined by dots only a drawing without colour shows":
    let l = tallyLine(~"<good climbs 12>", ~"<good efforts 40>")
    check l.text == "climbs 12 · efforts 40"
    check l[1].text == " · " and $l[1].styles[0] == "hide"
  test "every progress line is made by `progressLine`: none written by hand (`N / TOTAL` in markup)":
    var found: seq[string]
    for s in sources("src"):
      if s.path.endsWith("ui/vocabulary.nim"):
        continue
      let lines = s.text.split('\n')
      for k, line in lines:
        if "~\"" in line and ("} / {" in line or "> / {" in line):
          found.add s.path & ":" & $(k + 1)
    check found.len == 0
    if found.len > 0:
      echo found.join("\n")

suite "vocabulary: the log's words":
  test "`done` is only a command's totals: what a step did its runner logs, once (`saved`)":
    var found: seq[string]
    for s in sources("src"):
      if s.path.endsWith("core/logfile.nim") or s.path.endsWith("ui/vocabulary.nim") or
          s.path.endsWith("importer/logsink.nim"):
        continue
      let lines = s.text.split('\n')
      for k, line in lines:
        let at = line.find("leDone")
        if at >= 0 and (at == 0 or line[at - 1] notin IdentChars) and
            (at + 6 >= line.len or line[at + 6] notin IdentChars):
          found.add s.path & ":" & $(k + 1)
    check found.len == 0
    if found.len > 0:
      echo found.join("\n")
