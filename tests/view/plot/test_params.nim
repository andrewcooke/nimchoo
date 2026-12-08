import std/[options, strutils, unittest]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/resource/web/webopts
import nimchoo/pkg/view/plot/params

suite "plot: the command line":
  test "the subject, the period, the frames of --file":
    let p = parseArgs(@["ff", "--days", "2018-08", "--file", "--frames", "form"]).params
    check p.asked.subject == some("ff") and p.firstDay == some(1533081600'i64) and
      p.lastDay == some(1535673600'i64) and p.asked.frames == @["form"] and
      p.web.kind == wkFile
    check parseArgs(@[]).params.asked.subject.isNone
    let open = parseArgs(@["--days", "..2018-08-31"]).params
    check open.firstDay.isNone and open.lastDay == some(1535673600'i64)
    check parseArgs(@["--days", "2018-08-01.."]).params.lastDay.isNone
  test "problems":
    check parseArgs(@["a", "b"]).problem == "one subject at most"
    check parseArgs(@["ff", "--stop"]).problem == "`--stop` takes no subject"
    check parseArgs(@["--days", "2018-09", "--days", "2018-10"]).problem ==
      "`--days` is given twice"
    for bad in ["2018-09..2018-08", "yesterday", "14:00", "2018-09-01T10:00"]:
      check parseArgs(@["--days", bad]).problem.contains("is a day, a month or a year")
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
