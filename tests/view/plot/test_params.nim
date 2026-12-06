import std/[options, strutils, unittest]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/resource/web/webopts
import nimchoo/pkg/view/plot/params

suite "plot: the command line":
  test "the subject, the period, the frames of --file":
    let p = parseArgs(
      @[
        "ff", "--after", "2018-08-01", "--before", "2018-09-01", "--file", "--frames",
        "form",
      ]
    ).params
    check p.asked.subject == some("ff") and p.firstDay == some(1533081600'i64) and
      p.lastDay == some(1535673600'i64) and p.asked.frames == @["form"] and
      p.web.kind == wkFile
    check parseArgs(@[]).params.asked.subject.isNone
  test "problems":
    check parseArgs(@["a", "b"]).problem == "one subject at most"
    check parseArgs(@["ff", "--stop"]).problem == "`--stop` takes no subject"
    check parseArgs(@["--after", "2018-09-01", "--after", "2018-09-02"]).problem ==
      "`--after` is given twice"
    check parseArgs(@["--after", "2018-09-01", "--before", "2018-08-02"]).problem
      .contains("not before")
    check parseArgs(@["--after", "yesterday"]).problem.contains("is a day")
    check parseArgs(@["--frame", "x"]).problem ==
      "`--frame` is for programs (with `--worker`)"
    check parseArgs(@["--frames", "x"]).problem == "`--frames` goes with `--file`"
    check parseArgs(@["--frames", "x", "--stop"]).problem ==
      "`--frames` does not go with `--stop`"
    check parseArgs(@["--model", "x"]).problem.contains("unexpected option")
    check parseArgs(@["activity", "--worker", "--activity", "12"]).problem ==
      "`--activity` goes with `--frame FRAME`"
    check parseArgs(@["--worker", "--frame", "x", "--activity", "x"]).problem ==
      "`--activity` is the number of an activity (not 'x')"
    check parseArgs(@["activity", "--worker", "--frame", "x", "--activity", "1x"]).problem
      .contains("the number of an activity")
  test "--activity: the activity a frame is made for, by the page":
    let p = parseArgs(
      @["activity", "--worker", "--frame", "heartrate", "--activity", "12"]
    ).params
    check p.asked.frame == some("heartrate") and p.activity == some(12'i64)
    check parseArgs(@["activity", "--file"]).params.activity.isNone
