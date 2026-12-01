## Rules about the layout of the source that the compiler does not check.

import std/[os, unittest]
import ./support/importgraph
import ./support/sources

suite "structure":
  test "only nch.nim and a package.nim import a command module":
    # (a command is the command-line front of a module: nothing else may
    # depend on it; other code uses the module's library files.  A command package's own package.nim
    # imports its command, to declare it.)
    var offenders: seq[string]
    for s in sources("src"):
      if s.path == "src/nch.nim" or s.path.extractFilename == "package.nim":
        continue
      for name in importedNames(s.text):
        if name.lastPathPart == "command":
          offenders.add s.path & ": " & name
    check offenders == newSeq[string]()
