## Work that goes on after the command has returned: done by a copy of this process in a session of its own, so that
## neither the end of the command, nor Ctrl-C, nor the closing of the terminal, ends it.  It has no terminal: what it
## has to tell the command it says once (`detached`), and the rest goes in the log.

import std/[options, posix]

{.push raises: [].}

type Say* = proc(text: string) {.closure, raises: [].}
  ## Tell the command that is waiting; only the first is heard, and the command waits no more.

proc sendAll(fd: cint, text: string) =
  var sent = 0
  while sent < text.len:
    let n = write(fd, unsafeAddr text[sent], text.len - sent)
    if n > 0:
      sent += n
    elif errno != EINTR:
      return

proc readAll(fd: cint): string =
  var buf: array[1024, char]
  while true:
    let n = read(fd, addr buf[0], buf.len)
    if n > 0:
      for i in 0 ..< n:
        result.add buf[i]
    elif n == 0 or errno != EINTR:
      return

proc closeRange(
  first, last: cuint, flags: cint
): cint {.importc: "close_range", header: "<unistd.h>".}

proc leaveTerminal(answer: cint): cint =
  ## A session of its own, with nothing to read or write, and nothing open that whoever started the command may be
  ## waiting on (`nch map | cat`), but `answer`; what `answer` is now.
  const kept = cint(3)
  discard setsid()
  if answer != kept:
    discard dup2(answer, kept)
  discard fcntl(kept, F_SETFD, FD_CLOEXEC)
  let nowhere = open("/dev/null", O_RDWR)
  for fd in cint(0) .. cint(2):
    discard dup2(nowhere, fd)
  discard closeRange(cuint(kept + 1), high(cuint), 0)
  kept

proc detached*(work: proc(say: Say) {.closure, raises: [].}): Option[string] =
  ## Start `work`, and wait until it says something (what it said), or ends, or becomes another program (none).
  const cannotStart = "cannot start another process"
  var ends: array[2, cint]
  if pipe(ends) != 0:
    return some(cannotStart)
  for fd in ends:
    discard fcntl(fd, F_SETFD, FD_CLOEXEC)
  flushFile(stdout) # (or the copy would have it to write too)
  flushFile(stderr)
  let pid = fork()
  if pid == 0:
    let answer = leaveTerminal(ends[1])
    var said = false
    work(
      proc(text: string) =
        if not said:
          said = true
          sendAll(answer, text)
          discard close(answer)
    )
    exitnow(0)
  discard close(ends[1])
  let text = readAll(ends[0])
  discard close(ends[0])
  if pid < 0:
    some(cannotStart)
  elif text.len > 0:
    some(text)
  else:
    none(string)

proc runDetached*(program: string, args: openArray[string]): bool =
  ## Start a program (found on the path) that goes on by itself; whether there is such a program.
  let argv = allocCStringArray(@[program] & @args)
  defer:
    deallocCStringArray(argv)
  let problem = detached(
    proc(say: Say) =
      discard execvp(cstring(program), argv)
      say("cannot run it") # (it has not become the program)
  )
  problem.isNone
