import std/[asyncdispatch, unittest]
import nimchoo/packages/util/child/child
import nimchoo/packages/util/childasync/childasync

suite "child, waited for without blocking":
  test "what it said and how it ended, as the blocking runner says them":
    let r = waitFor runChildAsync(
      "/bin/sh", @["-c", "echo out; echo err >&2; exit 3"], 10_000
    )
    check r.stdout == "out\n" and r.stderr == "err\n" and r.code == 3 and not r.timedOut
  test "a child that hangs is ended at the time limit":
    let r = waitFor runChildAsync("/bin/sh", @["-c", "sleep 30"], 300)
    check r.timedOut
