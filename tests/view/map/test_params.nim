import std/[options, sequtils, strformat, strutils, unittest]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/resource/web/[request, webopts]
import nimchoo/pkg/view/map/params
import ../../support/webpages

suite "map: the command line":
  test "no options: the page is served, of the default subject, with the frames that are shown":
    let p = parseArgs(@[])
    check p.problem == "" and p.params.web.kind == wkServe
    check p.params.web.port == defaultPort and not p.params.web.start
    check p.params.asked.subject.isNone and p.params.asked.frames.len == 0
  test "the subject is the one word that is not an option":
    check parseArgs(@["climbs"]).params.asked.subject == some("climbs")
    check parseArgs(@["--file", "activities"]).params.asked.subject == some(
      "activities"
    )
    check parseArgs(@["a", "b"]).problem == "one subject at most"
    check parseArgs(@["Activities"]).problem.contains("not a name of a subject")
    check parseArgs(@["a-b"]).problem.contains("not a name of a subject")
  test "--frames, with --file: words, separated by spaces, in the order given":
    check parseArgs(@["--file", "--frames", "heat"]).params.asked.frames == @["heat"]
    check parseArgs(@["--file", "--frames", "heat", "routes"]).params.asked.frames ==
      @["heat", "routes"]
    check parseArgs(@["--file", "--frames=heat"]).params.asked.frames == @["heat"]
    check parseArgs(@["climbs", "--file", "--frames", "gates", "efforts"]).params.asked.frames ==
      @["gates", "efforts"]
  test "--frames problems: a name that is not a word, or none; without --file (the page has its boxes)":
    check parseArgs(@["--file", "--frames", ""]).problem ==
      "`--frames` cannot take an empty value"
    for bad in ["Heat", "routes,", "heat,routes", "a-b"]:
      check parseArgs(@["--file", "--frames", bad]).problem ==
        fmt"`--frames` is the name of a frame (not '{bad}')"
    check parseArgs(@["--file", "--frames"]).problem == "`--frames` needs a value"
    check parseArgs(@["--frames", "heat"]).problem == "`--frames` goes with `--file`"
    check parseArgs(@["--worker", "--frames", "heat"]).problem ==
      "`--frames` does not go with `--worker`"
  test "--frame, for the page: one frame, with --worker only":
    check parseArgs(@["--worker", "--frame", "heat"]).params.asked.frame == some("heat")
    check parseArgs(@["--frame", "heat"]).problem ==
      "`--frame` is for programs (with `--worker`)"
    # (its value is checked in an address; on the command line the command says whether it is a frame)
  test "the pinning options and --layers are gone: the map is of the selection":
    for old in [
      @["--selection", "AWAnLmgGhgZI6JjZom"],
      @["--state", "c3eef5"],
      @["--web"],
      @["--layers", "heat"],
    ]:
      check parseArgs(old).problem.contains("unexpected")
  test "--file and --worker":
    check parseArgs(@["--file"]).params.web.kind == wkFile
    check parseArgs(@["--worker"]).params.web.kind == wkWorker
    check parseArgs(@["--file", "--worker"]).problem.contains("cannot be used together")
  test "serving and its options":
    let p = parseArgs(@["--start", "--port", "0", "--new-token"])
    check p.problem == "" and p.params.web.kind == wkServe
    check p.params.web.start and p.params.web.newToken and p.params.web.port == 0
    check parseArgs(@["--port", "8080"]).params.web.port == 8080
  test "serving problems":
    for opt in [@["--start"], @["--new-token"], @["--port", "8080"]]:
      for mode in ["--file", "--worker"]:
        check parseArgs(@[mode] & opt).problem.contains(
          "does not go with `" & mode & "`"
        )
    check parseArgs(@["--port", ""]).problem == "`--port` cannot take an empty value"
    for bad in ["x", "-1", "65536", "1.5"]:
      check parseArgs(@["--port", bad]).problem.contains("port number")
  test "problems":
    check parseArgs(@["--style", "lines"]).problem.contains("unexpected")
    check parseArgs(@["--tolerance", "5"]).problem.contains("unexpected")
    check parseArgs(@["--bogus"]).problem.contains("unexpected")
    check parseArgs(@["-h"]).help

  test "--things, for a frame of the page: those ticked":
    check parseArgs(@["--worker", "--frame", "heat", "--things", "12.15"]).params.things ==
      some(@[12'i64, 15])
    check parseArgs(@["--worker", "--frame", "heat"]).params.things.isNone
    for bad in ["", "x", "1,2", "1..2", ".1", "1.", "-1", "1234567890123456789"]:
      check parseArgs(@["--worker", "--frame", "heat", "--things", bad]).problem.len > 0
    check parseArgs(@["--worker", "--things", "12"]).problem.len > 0
    check parseArgs(@["--things", "12"]).problem.len > 0

suite "map: the page the server may run":
  test "it is made from the options marked as allowed in an address, and takes the subject":
    check mapPage.command == "map"
    check mapPage.options.mapIt(it.name) == @["frame", "things"]
    check mapPage.flags.len == 0
    check mapPage.word != nil
  test "what it accepts in an address is what the options accept":
    let frame = mapPage.options[0].valid
    check frame("routes") and frame("heat") and not frame("") and not frame("Routes") and
      not frame("heat,routes")
    check mapPage.word("climbs") and not mapPage.word("") and not mapPage.word("A") and
      not mapPage.word("a/b")
