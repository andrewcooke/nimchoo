## In tests, a proc run in a process of its own (a copy of this one), for what depends on which process does it.

import std/posix

{.push raises: [].}

proc forked*(work: proc(): int {.closure, raises: [].}): int =
  ## The number (0 to 255) that `work` gives, run in a child.
  let pid = fork()
  doAssert pid >= 0, "a child process"
  if pid == 0:
    let status = work()
    flushFile(stdout)
    flushFile(stderr)
    exitnow(cint(status))
  var status: cint
  doAssert waitpid(pid, status, 0) == pid and WIFEXITED(status), "the child ended"
  int(WEXITSTATUS(status))
