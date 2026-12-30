## Work that goes on by itself (`child/detached`).

import std/[options, os, posix, strutils, unittest]
import nimchoo/pkg/library/child/detached

suite "detached work":
  test "the command hears the first thing that it says, whole, and does not wait for its end":
    let long = "x".repeat(200_000)
    let heard = detached(
      proc(say: Say) =
        say(long)
        say("more")
        sleep(1000)
    )
    check heard == some(long)
  test "work that ends without a word is heard as none":
    check detached(
      proc(say: Say) =
        discard
    ).isNone
  test "it is in a session of its own, with no terminal":
    let heard = detached(
      proc(say: Say) =
        say($(getsid(0) == getpid()) & " " & $isatty(1))
    )
    check heard == some("true 0")
  test "it keeps nothing open that was: who reads to the end of what the command wrote is not held up":
    var ends: array[2, cint]
    check pipe(ends) == 0
    let heard = detached(
      proc(say: Say) =
        say("started")
        sleep(5000)
    )
    check heard == some("started")
    discard close(ends[1])
    var waiting = TPollfd(fd: ends[0], events: POLLIN)
    check poll(addr waiting, 1, 1000) == 1 and (waiting.revents and POLLHUP) != 0
    discard close(ends[0])
  test "a program is started, or there is none of the name":
    check runDetached("true", [])
    check not runDetached("nch-no-such-program", ["x"])
