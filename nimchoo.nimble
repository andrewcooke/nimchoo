# Package

version = "0.1.0"
author = "andrew cooke"
description = "lightweight tools for fitness data (rework of choochoo)"
license = "AGPL-3.0-or-later"
srcDir = "src"
bin = @["nch"]

# Dependencies

requires "nim >= 2.2.0"
requires "zippy >= 0.10.4"
requires "db_connector"
requires "checksums"

# The version of nph is part of the format (its output changes between releases): this is the tag v0.7.0, which
# reports the string below; `nimble fmt` and the check in `nimble test` refuse any other.
const nphVersion = "prerelease-0-g2cacf6c-dirty"
const formatted = "src tests tools"

proc requireNph() =
  let (found, code) = gorgeEx("nph --version")
  if code != 0:
    quit "nph is not installed (nimble install nph@0.7.0)"
  if found.strip != nphVersion:
    quit "nph is '" & found.strip & "' but the format is that of '" & nphVersion & "' (v0.7.0)"

task fmt, "Put the imports in order (tools/importorder.nim), then format the sources with nph":
  requireNph()
  exec "nim c -r --hints:off -o:build/importorder tools/importorder.nim " & formatted
  exec "nph " & formatted

task fmtcheck,
  "Stop if a file is not in nph's format (the git hook checks what is committed) or its imports are not in order (as nimble test does)":
  requireNph()
  exec "nim c -r --hints:off -o:build/importorder tools/importorder.nim --check " & formatted
  exec "nph --check " & formatted

task registry,
  "Write src/nimchoo/registry.nim: the packages found under src/nimchoo/pkg (the other tasks run this first)":
  exec "nim c -r --hints:off -o:tools/genregistry tools/genregistry.nim"

task docs, "Write the generated documentation to doc/ (git-ignored); it must end without warnings":
  # (from the registry as it is committed: a test fails if it is stale, and making it again needs nph, which the build
  # of the documentation on GitHub does not have)
  exec "nim doc --project --index:on --hints:off --warningAsError:BrokenLink:on --outdir:doc src/nch.nim"
  # the front page is the list of packages, which the registry generator writes
  writeFile "doc/index.html", "<meta http-equiv=\"refresh\" content=\"0; url=nimchoo/registry.html\">\n"

task test,
  "Run all tests (optimised, with run-time checks on; in parallel shards: about 40 s on 4 cores)":
  # (some tests run a program: built like the tests, and kept apart from ./nch so that a test build never
  # replaces the one you use)
  # (not the format: the git hook, .githooks/pre-commit, refuses to commit an unformatted file; the author, 2026-11-30)
  exec "nimble registry"
  # (both builds at once, then the tests in parallel shards, each with a temporary directory of its own:
  # tools/testrun.nim)
  exec "nim c --hints:off -o:build/testrun tools/testrun.nim"
  exec "build/testrun"

task prod,
  "Build ./nch for use: optimised (-d:release); this is the build the author runs":
  # The git commit is handed to the compiler as a define, so that only src/nimchoo/pkg/library/version/version.nim changes between
  # builds and the rest comes from Nim's cache (no --forceBuild: about 4 to 6 s for a typical edit, not 18).
  exec "nimble registry"
  let (hash, hashCode) = gorgeEx("git rev-parse --short HEAD")
  let (changes, changesCode) = gorgeEx("git status --porcelain --untracked-files=no")
  let commit =
    if hashCode == 0:
      " -d:nchCommit=" & hash.strip
    else:
      ""
  let dirty = if changesCode == 0 and changes.strip.len > 0: " -d:nchDirty" else: ""
  exec "nim c -d:release -d:ssl" & commit & dirty & " --hints:off -o:nch src/nch.nim"

proc inTestDir(body: proc()) =
  ## `body` with a temporary directory of its own, `$TMPDIR/nch-test-run` (what the tests write is under it: about a
  ## hundred folders, and the temporary directory is in memory), cleared first and removed if it passes; a failure keeps
  ## it, to be looked at.
  let was = getEnv("TMPDIR")
  let dir = (if was.len > 0: was else: "/tmp/") & "/nch-test-run"
  rmDir(dir)
  mkDir(dir)
  putEnv("TMPDIR", dir & "/")
  body()
  putEnv("TMPDIR", was)
  rmDir(dir)

task testdebug, "Run all tests as a debug build (slower; for tracking down a failure)":
  exec "nimble registry"
  exec "nim c -d:ssl --hints:off -o:build/nch-test src/nch.nim"
  inTestDir(
    proc() =
      exec "nim c -r -d:ssl --hints:off tests/all.nim"
  )

task fuzzlong,
  "Long fuzz run of the readers of outside input (NCH_FUZZ_ROUNDS mutations per file, default 1500: a few minutes); not part of nimble test":
  # (the quick run in nimble test is 60 rounds; this is where rare bugs are found, and what it finds is saved
  # under tests/data/fuzz/ so that the quick run replays it)
  if getEnv("NCH_FUZZ_ROUNDS") == "":
    putEnv("NCH_FUZZ_ROUNDS", "1500")
  inTestDir(
    proc() =
      exec "nim c -r -d:release --checks:on --hints:off tests/format/fit/test_fuzz.nim"
      exec "nim c -r -d:release --checks:on --hints:off tests/spine/importer/test_fuzz.nim"
      exec "nim c -r -d:release --checks:on --hints:off tests/library/zip/test_fuzz.nim"
      exec "nim c -r -d:release --checks:on --hints:off tests/library/xlsx/test_fuzz.nim"
      exec "nim c -r -d:release --checks:on --hints:off tests/format/fit/test_profilefuzz.nim"
      exec "nim c -r -d:release --checks:on --hints:off tests/resource/web/test_fuzz.nim"
  )

task fuzz,
  "Level-2 fuzzing, coverage-guided (needs clang): nimble fuzz TARGET [SECONDS] (fit importer zip xlsx profile request); not part of nimble test":
  var args: seq[string]
  var seen = false
  for i in 1 .. paramCount():
    if seen:
      args.add paramStr(i)
    elif paramStr(i) == "fuzz":
      seen = true
  exec "nim c -r --hints:off -o:tools/fuzz tools/fuzz.nim " & args.join(" ")

task pages,
  "Run the page of the map in Firefox, scene by scene (tools/pages.nim): nimble pages, or how long it takes with every ride: nimble pages times; not part of nimble test":
  exec "nimble registry"
  # (the program and the tool at the same time)
  exec "nim c -d:release -d:ssl --checks:on --hints:off -o:build/nch-test src/nch.nim & first=$!; " &
    "nim c -d:release -d:ssl --hints:off -o:build/pages-run tools/pages.nim && wait $first"
  exec "build/pages-run" & (if paramStr(paramCount()) == "times": " times" else: "")

task csvreport, "Compare our CSV output with the SDK CSVs (differences by group)":
  exec "nim c -r -d:release --hints:off -o:tests/csvreport tests/csvreport.nim"

task unused,
  "List the exported symbols nothing outside their module uses (tools/unused.nim, about 3 minutes): nimble unused [JOBS]; not part of nimble test":
  var args: seq[string]
  var seen = false
  for i in 1 .. paramCount():
    if seen:
      args.add paramStr(i)
    elif paramStr(i) == "unused":
      seen = true
  exec "nim c -d:release --hints:off -o:build/unused tools/unused.nim"
  # (nimble puts an option after the plain arguments, so the number of jobs is given alone)
  exec "build/unused " & (if args.len > 0: "--jobs " & args[0] else: "")

task invariants, "Check the invariants over the author's database (or the path given), read only":
  var args: seq[string]
  var seen = false
  for i in 1 .. paramCount():
    if seen:
      args.add paramStr(i)
    elif paramStr(i) == "invariants":
      seen = true
  exec "nim c -r -d:release --hints:off -o:tests/invariants tests/invariants.nim " &
    args.join(" ")
