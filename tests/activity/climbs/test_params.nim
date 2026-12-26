import std/[options, strutils, unittest]
import nimchoo/core/extension
import nimchoo/pkg/library/args/args
import nimchoo/pkg/library/near/near
import nimchoo/pkg/library/ui/units
import nimchoo/pkg/registry/subject/[steps, values]
import nimchoo/pkg/activity/altitude/rules
import nimchoo/pkg/activity/climbs/[climbvalues, command, params]
import nimchoo/pkg/activity/sectors/[found, params]
from nimchoo/registry import extensions

let climbsValues = climbValues(extensions.get(valuePoint)) ## (as the command has them)

proc parseArgs(args: seq[string]): Parsed[Params[ClimbOwn]] =
  climbCommand.parseArgs(args, climbsValues)

suite "climbs: the command line":
  test "no arguments: the climbs selection; --all: every climb":
    let p = parseArgs(@[])
    check p.problem.len == 0 and p.params.action == saList and
      p.params.list.search.kind == seSelection
    let a = parseArgs(@["--all"])
    check a.problem.len == 0 and a.params.action == saList and
      a.params.list.search == Search(kind: seAll) and
      not climbCommand.given(a.params.list.criteria)
  test "rename and auto":
    let r = parseArgs(@["--names", "Morro La Cabra₁", "--rename", "  La Cabra  "])
    check r.problem.len == 0 and r.params.action == saAct and
      r.params.scope.criteria.sector.names == @["Morro La Cabra₁"]
    check r.params.act.kind == akRename and r.params.act.newName == "La Cabra"
    let a = parseArgs(@["--names", "X", "--auto"])
    check a.problem.len == 0 and a.params.act.kind == akAuto
  test "mistakes":
    check parseArgs(@["--names", "X", "--rename", "Y", "--auto"]).problem.contains(
      "cannot be used together"
    )
    check parseArgs(@["--rename", "Y"]).problem == "`--rename` needs criteria"
    check parseArgs(@["--all", "--rename", "Y"]).problem.len > 0
    check parseArgs(@["--names", "X", "--rename", "  "]).problem ==
      "a name cannot be empty" # (not taken for `--auto`)
    check parseArgs(@["Cerro"]).problem == "unexpected argument Cerro"
  test "--ends takes two positions for each climb":
    let c = parseArgs(@["--ends", "1,2", "3,4", "5,6", "7,8"])
    check c.problem.len == 0
    check c.params.list.criteria.sector.ends ==
      @[
        (start: (lon: 2.0, lat: 1.0), finish: (lon: 4.0, lat: 3.0)),
        (start: (lon: 6.0, lat: 5.0), finish: (lon: 8.0, lat: 7.0)),
      ]
    check parseArgs(@["--ends", "1,2"]).problem.contains("two positions")
    check parseArgs(@["--ends", "1,2", "here"]).problem.contains("cannot read")
  test "names that are refused":
    check nameProblem("Cerro Calán", "climbs").isNone
    check nameProblem("  ", "climbs").get.contains("empty")
    check nameProblem("x".repeat(61), "climbs").get.contains("at most")
    check nameProblem("a\nb", "climbs").get.contains("control")
    check nameProblem("Cuesta₂", "climbs").get.contains("subscript")
    check nameProblem("Cuesta (the 2/3 one)", "climbs").isNone
    check parseArgs(@["--names", "X", "--rename", "Cuesta₂"]).problem.contains(
      "subscript"
    )
  test "an old-style (n/m) at the end is just text now":
    check nameProblem("Cuesta (2/3)", "climbs").isNone

suite "climbs: retiring":
  test "--retired and --duplicates are criteria; --retire and --unretire act on what a search finds":
    let found = parseArgs(@["--retired", "--duplicates"])
    check found.problem.len == 0 and found.params.action == saList and
      found.params.list.criteria.sector.retired and
      found.params.list.criteria.own.duplicates
    let act = parseArgs(@["--duplicates", "--names", "X", "--retire"])
    check act.problem.len == 0 and act.params.action == saAct and
      act.params.act.kind == akRetire and act.params.scope.criteria.own.duplicates
    check parseArgs(@["--retired", "--unretire"]).params.act.kind == akUnretire
    let own = parseArgs(@["--duplicates", "--distinct"]).params.act
    check own.kind == akOwn and own.own.name == "--distinct"
    check parseArgs(@["--retire"]).params.scope.search.kind == seSelection
      # (no criteria: the selection)
    check parseArgs(@["--all", "--retire"]).params.scope.search.kind == seAll
    check parseArgs(@["--retire", "--unretire"]).problem.contains(
      "cannot be used together"
    )
    check parseArgs(@["--names", "X", "--rename", "Y", "--retire"]).problem.contains(
      "cannot be used together"
    )
    check parseArgs(@["--retire", "--select"]).problem ==
      "`--select` does not go with `--retire`"
    check parseArgs(@["--retired", "--select"]).problem ==
      "`--retired` does not go with `--select` (a selection never holds a retired climb)"
    check parseArgs(@["--retired", "--all", "--select"]).problem.len > 0
    check parseArgs(@["--retired"]).problem == ""

suite "climbs params: --delete":
  test "--delete needs --all, and -y answers it":
    let c = parseArgs(@["--all", "--delete", "-y"])
    check c.problem == "" and c.params.action == saDeleteAll and c.yOrN == ynYes
      # (twice: no pause)
    check parseArgs(@["--delete"]).problem == "`--delete` goes with `--all`"
    check parseArgs(@["--all", "--delete", "--retired"]).problem.len > 0
    check parseArgs(@["--all", "--delete", "--retire"]).problem.len > 0

suite "climbs params: --names":
  test "names":
    let c = parseArgs(@["--names", "farellones", "cuesta"])
    check c.problem == "" and c.params.action == saList and
      c.params.list.search.kind == seFound
    check c.params.list.criteria.sector.names == @["farellones", "cuesta"]
  test "--names needs text and goes with the other criteria, not with the delete":
    check parseArgs(@["--names"]).problem.len > 0
    check parseArgs(@["--names", "x", "--delete", "--all"]).problem.len > 0
    for o in [
      @["--retired"], @["--duplicates"], @["--retire"], @["--auto"], @["--rename", "Y"]
    ]:
      check parseArgs(@["--names", "x"] & o).problem.len == 0
  test "-v and --everyone are gone (each attempt is in a climb's summary)":
    check parseArgs(@["-v"]).problem.len > 0
    check parseArgs(@["--everyone"]).problem.len > 0

suite "climbs params: criteria":
  test "each criterion is read, and they go together":
    let p = parseArgs(
      @[
        "--names", "Farellones", "62", "--ridden", "--from", "-33.42,-70.63",
        "--radius", "5km", "--categories", "hc", "1CAT", "--select",
      ]
    )
    check p.problem == ""
    let l = p.params.list
    check l.search.kind == seFound and l.search.select
    let c = l.criteria.sector
    check c.names == @["Farellones", "62"] and c.ridden and
      l.criteria.own.categories == @[catHC, cat1]
    check c.start == some(Locus(kind: loPoint, at: (lon: -70.63, lat: -33.42))) and
      c.startKm == 5.0 and c.passes.isNone

  test "--near takes a place's name, and the radius has a default":
    let c = parseArgs(@["--near", "Providencia"]).params.list.criteria.sector
    check c.passes == some(Locus(kind: loName, name: "Providencia")) and
      c.passKm == defaultPassRadius.inKm and c.start.isNone
    check parseArgs(@["--from", "0,0"]).params.list.criteria.sector.startKm ==
      defaultStartRadius.inKm

  test "the radius has its unit; with none it is the question, km added":
    let q = parseArgs(@["--near", "0,0", "--radius", "3"])
    check q.kind == pkUnit and q.fix.args == @["--near", "0,0", "--radius", "3km"]
    check parseArgs(@["--near", "0,0", "--radius", "500m"]).params.list.criteria.sector.passKm ==
      0.5
    for bad in ["-1km", "nan", "3mi", "infkm"]:
      check parseArgs(@["--near", "0,0", "--radius", bad]).problem.contains("radius")

  test "a category is typed as it is written, or HC; with no unit it is the question, cat added":
    let q = parseArgs(@["--categories", "3", "Hcat", "1", "--ridden"])
    check q.kind == pkUnit and
      q.fix.args == @["--categories", "3cat", "Hcat", "1cat", "--ridden"]
    for bad in ["5", "5cat", "+160m", "cat", "3cats"]:
      check parseArgs(@["--categories", bad]).problem.contains(
        "is not a category (they are Hcat 1cat 2cat 3cat 4cat)"
      )

  test "--all --radius is refused, and --radius alone":
    check parseArgs(@["--all", "--radius", "3km"]).problem ==
      "`--radius` does not go with `--all`"
    check parseArgs(@["--radius", "3km"]).problem ==
      "`--radius` goes with `--from` or `--near`"
  test "--select keeps what --all finds too; --save is gone":
    check parseArgs(@["--all", "--select"]).params.list.search.select
    check parseArgs(@["--ridden", "--save"]).problem.len > 0

  test "--also adds the climbs selection to what is found, --within searches only it":
    let a = parseArgs(@["--ridden", "--also"]).params.list
    check a.search == Search(kind: seFound, among: amEvery, also: true)
    let w = parseArgs(@["--categories", "1cat", "--within", "--select"]).params.list
    check w.search == Search(kind: seFound, select: true, among: amSelection)
    check parseArgs(@["--ridden", "--also", "--select"]).problem == ""
    check parseArgs(@["--also"]).problem == "`--also` goes with criteria"
    check parseArgs(@["--within"]).problem == "`--within` goes with criteria"
    check parseArgs(@["--within", "--all"]).problem ==
      "`--within` does not go with `--all`"
    check parseArgs(@["--ridden", "--within", "--also"]).problem ==
      "`--within` and `--also` cannot be used together"

  test "mistakes":
    check parseArgs(@["--select"]).problem ==
      "`--select` goes with `--sort KEY...`, criteria or `--all`"
    check parseArgs(@["--invert"]).problem == "`--invert` goes with criteria"
    check parseArgs(@["--radius", "3"]).problem.contains(
      "goes with `--from` or `--near`"
    )
    check parseArgs(@["--near", "1x,2"]).problem.contains("cannot read the position")
    check parseArgs(@["--near", "0,0", "--radius", "0km"]).problem.contains(
      "more than 0"
    )
    check parseArgs(@["--near", "0,0", "--radius", "0"]).problem.contains("radius")
      # (a bare 0 is read as 0km, and refused: there is no use asking)
    check parseArgs(@["--ridden", "--retired"]).problem == "" # (criteria together)
    check parseArgs(@["--all", "--names", "x"]).problem ==
      "`--names` does not go with `--all`"
