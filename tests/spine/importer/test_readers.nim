import std/[options, unittest]
import nimchoo/core/errors
import nimchoo/pkg/library/warnings/warnings
import nimchoo/pkg/format/fit/model
import nimchoo/pkg/spine/importer/readers
import ../../support/fitbuilder

suite "import: the formats and their readers":
  test "a format is its extension, in any case; another is none":
    check formatOf("a/b.fit") == some(fmFit)
    check formatOf("a/B.FIT") == some(fmFit)
    check formatOf("a/b.gpx").isNone and formatOf("a/fit").isNone
    check patterns() == "*.fit"

  test "a file named by hand is tried as FIT whatever it is called":
    check formatNamed("ride.bin") == fmFit and formatNamed("ride.fit") == fmFit

  test "the profile is asked for once, when a file is first read, and only the default is shared":
    var asked = 0
    let r = newReaders(
      some[ProfileSource](
        proc(): Profile {.closure, raises: [].} =
          inc asked
          Profile()
      )
    )
    check asked == 0 and not r.canShare
    var ws: seq[Warning]
    for _ in 0 ..< 2:
      expect FitError:
        discard r.read(fmFit, b(1, 2, 3), ws)
    check asked == 1
    check newReaders().canShare

  test "a worker's readers load the spreadsheet they are given; one that cannot be loaded fails each file":
    let r = newReaders(Shared(fitProfile: "not a spreadsheet"))
    var ws: seq[Warning]
    for _ in 0 ..< 2:
      expect XlsxError:
        discard r.read(fmFit, b(1, 2, 3), ws)
