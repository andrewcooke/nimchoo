import std/[asyncdispatch, monotimes, os, strutils, times, unittest]
import nimchoo/pkg/resource/web/handler
import nimchoo/pkg/resource/web/workers
import ../../support/patience

# (the program run is /bin/sh, and its "arguments" are `-c SCRIPT`: the workers do not care what the program is)

let dir = getTempDir() / "nch-test-serve-workers"

proc script(w: Workers, text: string): Future[WorkerResult] =
  w.run(@["-c", text])

proc ms(since: MonoTime): int64 =
  (getMonoTime() - since).inMilliseconds

suite "serve workers":
  test "a worker's output, error and exit code":
    let w = newWorkers("/bin/sh")
    let r = waitFor w.script("echo out; echo err >&2; exit 3")
    check r.stdout == "out\n" and r.stderr == "err\n" and r.code == 3
  test "different pages are made at the same time":
    # (each waits until all three have started: one after another, the first would wait until it was stopped)
    let w = newWorkers("/bin/sh", timeoutMs = 10_000)
    let d = freshDir(getTempDir() / "nch-test-workers-together")
    let rs = waitFor all(
      @[
        w.script(barrier(d, "a", 3)),
        w.script(barrier(d, "b", 3)),
        w.script(barrier(d, "c", 3)),
      ]
    )
    check rs[0].stdout == "a\n" and rs[1].stdout == "b\n" and rs[2].stdout == "c\n"
  test "requests for the same page share one run":
    removeDir(dir)
    createDir(dir)
    let w = newWorkers("/bin/sh")
    # (each run adds a line to a file)
    let s = "echo x >> " & (dir / "runs") & "; sleep 0.3; echo page"
    let rs = waitFor all(@[w.script(s), w.script(s), w.script(s)])
    check rs[0].stdout == "page\n" and rs[1].stdout == "page\n" and
      rs[2].stdout == "page\n"
    check readFile(dir / "runs").splitLines.len == 2 # one line and the end
    # and when it is over, a new request runs again
    discard waitFor w.script(s)
    check readFile(dir / "runs").splitLines.len == 3
  test "no more than the limit run at once; the others wait their turn":
    # (each says how many are running when it starts: never more than the limit, whatever the machine's speed)
    let w = newWorkers("/bin/sh", limit = 2)
    let d = freshDir(getTempDir() / "nch-test-workers-limit")
    let running = freshDir(d / "running")
    proc counted(n: int): string =
      "touch '" & running & "/" & $n & "'; ls '" & running & "' | wc -l >> '" & d &
        "/counts'; sleep 0.2; rm '" & running & "/" & $n & "'; echo " & $n

    let rs = waitFor all(
      @[
        w.script(counted(1)),
        w.script(counted(2)),
        w.script(counted(3)),
        w.script(counted(4)),
      ]
    )
    for k in 0 .. 3:
      check rs[k].stdout == $(k + 1) & "\n"
    var most = 0
    for line in readFile(d / "counts").splitLines:
      if line.strip.len > 0:
        most = max(most, parseInt(line.strip))
    check most in 1 .. 2
  test "a worker that takes too long is killed, and the page says so":
    let w = newWorkers("/bin/sh", timeoutMs = 400)
    let r = waitFor w.script("echo before; sleep 30")
    check r.code != 0 and "stopped after" in r.stderr
  test "a program that is not there":
    let w = newWorkers("/nonexistent/nch")
    let r = waitFor w.run(@["map"])
    check r.code != 0 and "cannot run" in r.stderr
