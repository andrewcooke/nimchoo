## `except CatchableError` and `except Exception` only where CLAUDE.md allows them (error handling: the top of a thread or
## server loop, and round a third-party call declared to raise anything), each `Exception` with a comment that says why.
## A test over the whole source for the class: a new one fails until it is added here, and said why in CLAUDE.md.

import std/[strutils, unittest]
import ../support/sources

const allowed = [
  "src/nimchoo/pkg/resource/web/server.nim", # (the top of a request, and of the server)
  "src/nimchoo/pkg/resource/download/fetch.nim",
    # (std/httpclient is declared to raise anything)
]

suite "catching everything":
  test "only in the places allowed, and `Exception` with a comment":
    var found = 0
    for s in sources("src"):
      let lines = s.text.splitLines
      for k, line in lines:
        let code = line.strip
        if code.startsWith("except") and
            (" CatchableError" in code or " Exception" in code or ",Exception" in code):
          checkpoint s.path & ":" & $(k + 1) & ": " & code
          inc found
          check s.path in allowed
          if " Exception" in code:
            # (the comment on the line, or on the next: the formatter moves a long one)
            check "#" in code or k + 1 < lines.len and lines[k + 1].strip.startsWith(
              "#"
            )
    check found >= 5 # (the scan sees the ones there are)
