## `nch fit`: the command line (src/nimchoo/pkg/format/fit/params.nim).

import std/[options, unittest]
import nimchoo/pkg/library/args/args
import nimchoo/pkg/format/fit/params

suite "nch fit: the command line":
  test "one file, with --csv and --profile":
    let p = parseArgs(@["--csv", "a.fit", "--profile", "p.xlsx"]).params
    check p.file == "a.fit" and p.csv and p.profile == some("p.xlsx")
    check parseArgs(@["a.fit"]).params.profile.isNone

  test "exactly one file":
    check parseArgs(@[]).problem == "a file is needed"
    check parseArgs(@["a.fit", "b.fit"]).problem == "one file at most"
