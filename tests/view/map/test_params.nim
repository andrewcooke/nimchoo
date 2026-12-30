import std/[options, sequtils, strutils, unittest]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/resource/web/[request, webopts]
import nimchoo/pkg/view/map/params
import ../../support/webpages

suite "map: the command line":
  test "no options: the page is served, on the usual port":
    let p = parseArgs(@[])
    check p.problem == "" and p.params.web.kind == wkServe
    check p.params.web.port == defaultPort and not p.params.web.start
    check p.params.data.isNone and p.params.things.isNone
  test "it takes no word: there is one map":
    check parseArgs(@["climbs"]).problem.len > 0
    check parseArgs(@["--file", "--frames", "routes"]).problem.contains("unexpected")
  test "--data, for the page, with --worker only":
    check parseArgs(@["--worker", "--data", "path"]).params.data == some("path")
    check parseArgs(@["--data", "path"]).problem ==
      "`--data` is for programs (with `--worker`)"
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

  test "--things, with --data: those ticked":
    check parseArgs(@["--worker", "--data", "path", "--things", "12.15"]).params.things ==
      some(@[12'i64, 15])
    check parseArgs(@["--worker", "--data", "path"]).params.things.isNone
    for bad in ["", "x", "1,2", "1..2", ".1", "1.", "-1", "1234567890123456789"]:
      check parseArgs(@["--worker", "--data", "path", "--things", bad]).problem.len > 0
    check parseArgs(@["--worker", "--things", "12"]).problem.len > 0
    check parseArgs(@["--things", "12"]).problem.len > 0

suite "map: the page the server may run":
  test "it is made from the options marked as allowed in an address, which it checks as they do":
    check mapPage.command == "map" and mapPage.word == nil and mapPage.flags.len == 0
    check mapPage.options.mapIt(it.name) == @["data", "things"]
    let data = mapPage.options[0].valid
    check data("path") and not data("") and not data("Path") and not data("path,places")
