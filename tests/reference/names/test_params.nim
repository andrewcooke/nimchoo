import std/[options, strutils, unittest]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/library/editable/editable
import nimchoo/pkg/library/near/near
import nimchoo/pkg/reference/names/params

suite "landmark: the command line":
  test "no arguments lists":
    let p = parseArgs(@[])
    check p.problem.len == 0 and p.params.action == laChange and
      p.params.change.kind == akList and p.params.change.names.len == 0
  test "searches and suggestions":
    let s = parseArgs(@["--search", "yerba"]).params
    check s.action == laSuggest and s.suggest.kind == skSearch and
      s.suggest.text == "yerba"
    let n = parseArgs(@["--near", "-33.344,-70.364"]).params
    check n.action == laSuggest and n.suggest.kind == skNear
    check abs(n.suggest.near.locus.at.lon + 70.364) < 1e-9 and
      abs(n.suggest.near.locus.at.lat + 33.344) < 1e-9
  test "adding from a suggestion, or at a position":
    let a = parseArgs(
      @["--add", "Yerba Loca", "--search", "yerba", "--pick", "2", "--size", "1500m"]
    )
    check a.problem.len == 0 and a.params.action == laAddPicked
    check a.params.name == "Yerba Loca" and a.params.pick == 2 and
      a.params.radiusM == 1500.0 and a.params.suggestions.kind == skSearch
    let b = parseArgs(@["--add", "Casa", "--at", "-33.4,-70.6"])
    check b.problem.len == 0 and b.params.action == laChange and
      b.params.change.kind == akAdd and b.params.change.draft.radiusM == 1000.0 and
      b.params.change.draft.at.isSome
    let c = parseArgs(@["--add", "Calán", "--near", "-33.4,-70.6", "--pick", "1"])
    check c.problem.len == 0 and c.params.action == laAddPicked and
      c.params.suggestions.kind == skNear and c.params.pick == 1
  test "listing and deleting those named":
    let l = parseArgs(@["--names", "cerro*", "Casa"]).params
    check l.action == laChange and l.change.kind == akList and
      l.change.names == @["cerro*", "Casa"]
    let r = parseArgs(@["--names", "Casa", "--delete"])
    check r.problem.len == 0 and r.params.action == laChange and
      r.params.change.kind == akDelete and r.params.change.names == @["Casa"] and
      r.yOrN == ynAsk
    check parseArgs(@["--delete"]).problem.len > 0 # (deleting needs the names)
  test "editing: a new name, where it is, its size":
    let e = parseArgs(
      @[
        "--edit", "Curva 14", "--rename", "Curva Catorce", "--at", "return", "--size",
        "500m",
      ]
    )
    check e.problem.len == 0 and e.params.action == laChange
    let a = e.params.change
    check a.kind == akEdit and a.target == "Curva 14" and
      a.newName == some("Curva Catorce")
    check a.given == @["--at", "--size"] and a.draft.radiusM == 500.0 and
      a.draft.at.get.kind == ptReturn
    check parseArgs(@["--edit", "Curva 14"]).problem.len > 0
      # (a change: something to change)
    check parseArgs(@["--edit", "X", "--pick", "1"]).problem.len > 0
    check parseArgs(@["--add", "X", "--at", "1,2", "--base", "Y"]).problem.len > 0
      # (a landmark is not copied from another)
  test "the size has its unit: m or km; with none it is the question, m added":
    check parseArgs(@["--add", "X", "--at", "1,2", "--size", "1.5km"]).params.change.draft.radiusM ==
      1500.0
    let q = parseArgs(@["--add", "X", "--at", "1,2", "--size", "800"])
    check q.kind == pkUnit and
      q.fix.args == @["--add", "X", "--at", "1,2", "--size", "800m"]
    for bad in ["0m", "-5m", "nanm", "5mi", "x"]:
      check parseArgs(@["--add", "X", "--at", "1,2", "--size", bad]).problem.contains(
        "--size"
      )
  test "--near and --at take a place's name too":
    let a = parseArgs(@["--add", "X", "--at", "Providencia"]).params
    check a.change.draft.at.get.locus == Locus(kind: loName, name: "Providencia")
    check parseArgs(@["--near", "Farellones"]).params.suggest.near.locus.kind == loName
    check parseArgs(@["--near", "1x,2"]).problem.contains("--near")
    check parseArgs(@["--add", "X", "--at", "5"]).problem.contains("--at")
  test "return is the selected ride's point of return, for --near and --at":
    check parseArgs(@["--near", "Return"]).params.suggest.near.kind == ptReturn
    let a = parseArgs(@["--add", "Curva 14", "--at", "return"])
    check a.problem.len == 0 and a.params.change.draft.at.get.kind == ptReturn
    check parseArgs(@["--names", "X", "--delete", "--rename", "Y"]).problem.len > 0
  test "-y answers the question, as for every command":
    check parseArgs(@["--names", "Casa", "--delete", "-y"]).yOrN == ynYes
  test "mistakes":
    check parseArgs(@["--add", "X"]).problem ==
      "`--add` needs `--at LAT,LON|PLACE|return`"
      # (the shortest way: the usage under it shows the others)
    check parseArgs(@["--add", "X", "--search", "y"]).problem.contains("--pick")
    check parseArgs(@["--add", "X", "--at", "1,2", "--pick", "1"]).problem ==
      "`--at` and `--pick` cannot be used together"
    check parseArgs(@["--add", "X", "--search", "y", "--near", "1,2", "--pick", "1"]).problem ==
      "`--search` and `--near` cannot be used together"
    check parseArgs(@["--add", "", "--at", "1,2"]).problem ==
      "`--add` cannot take an empty value"
    check parseArgs(@["--add", "X", "--search", "", "--pick", "1"]).problem ==
      "`--search` cannot take an empty value" # (C1 of the fifth review: an UnpackDefect)
    check parseArgs(@["--add", "X", "--at", "1,2", "--size", "5m"]).problem ==
      "`--size` is from 100m to 20km, not 5m"
    check parseArgs(@["--add", "X", "--at", "1,2", "--size", "99999m"]).problem.contains(
      "`--size` is from"
    )
    # (a name is counted in letters: 40 accented letters are 80 bytes, and a name)
    check parseArgs(@["--add", "é".repeat(40), "--at", "1,2"]).kind == pkOk
    check parseArgs(@["--add", "é".repeat(61), "--at", "1,2"]).problem ==
      "a name has at most 60 characters"
    check parseArgs(@["--add", "X", "--at", "200,1"]).problem.contains("LAT,LON")
    check parseArgs(@["--at", "1,2"]).problem.contains("--add")
    check parseArgs(@["--pick", "1"]).problem.contains("--add")
    check parseArgs(@["--pick", "0"]).problem.contains("from 1")
    check parseArgs(@["--names", "X", "--delete", "--add", "Y"]).problem.contains(
      "cannot be used together"
    )
    check parseArgs(@["--names", "X", "--delete", "--search", "y"]).problem ==
      "`--search` and `--names --delete` cannot be used together"
    check parseArgs(@["--size", "500m"]).problem.contains("`--size` goes with")
    check parseArgs(@["--pick", "1"]).problem == "`--pick` goes with `--add NAME`"
    check parseArgs(@["--search", "a", "--near", "1,2"]).problem.contains(
      "cannot be used together"
    )
    check parseArgs(@["Yerba"]).problem == "unexpected argument Yerba"
