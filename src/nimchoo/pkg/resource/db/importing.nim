## Whether an import is running on a database, so that no other `nch` starts work beside it: it would wait for the
## import's writes, one after another, with nothing to show, and do the same work.  The import holds a lock of the
## system's on a file beside the database (`nch.db-import`, empty, and left there), which goes when the import ends,
## however it ends: there is nothing to clean up after one that was killed.  (Not on the database itself, whose locks
## are SQLite's.)  Where there are no such locks (not POSIX), no import is ever seen.

import std/os
when defined(posix):
  import std/posix

{.push raises: [].}

type Importing* = object ## an import running, until `finish`
  fd: cint

func lockPath(db: string): string =
  db & "-import"

when defined(posix):
  func wholeFile(kind: cshort): Tflock =
    Tflock(l_type: kind, l_whence: cshort(SEEK_SET))

  proc importRunning*(db: string): bool =
    ## Whether another process is importing into the database at the path.
    if db == ":memory:":
      return false
    let fd = posix.open(cstring(db.lockPath), O_RDWR or O_CLOEXEC)
    if fd < 0:
      return false # (none ever has)
    var lock = wholeFile(cshort(F_WRLCK))
    result = fcntl(fd, F_GETLK, addr lock) == 0 and lock.l_type != cshort(F_UNLCK)
    discard close(fd)

  proc startImport*(db: string): tuple[alone: bool, importing: Importing] =
    ## Say that this process is importing into the database at the path (whose directory is there); not `alone`: another
    ## is, and this one must not.  If the file cannot be made the import goes on, unseen.
    if db == ":memory:":
      return (true, Importing(fd: -1))
    let fd = posix.open(cstring(db.lockPath), O_RDWR or O_CREAT or O_CLOEXEC, 0o644)
    if fd < 0:
      return (true, Importing(fd: -1))
    var lock = wholeFile(cshort(F_WRLCK))
    if fcntl(fd, F_SETLK, addr lock) != 0 and errno in [EACCES, EAGAIN]:
      discard close(fd)
      return (false, Importing(fd: -1))
    (true, Importing(fd: fd))

  proc finish*(i: Importing) =
    ## The import has ended.
    if i.fd >= 0:
      discard close(i.fd)

else:
  proc importRunning*(db: string): bool =
    false

  proc startImport*(db: string): tuple[alone: bool, importing: Importing] =
    (true, Importing(fd: -1))

  proc finish*(i: Importing) =
    discard

proc waitForImport*(db: string) =
  ## Return when no other process is importing into the database at the path.  (It looks again and again: to be woken by
  ## the system it would have to take the lock, and others would see that as an import.)
  while importRunning(db):
    sleep(200)

const
  importRunningText* = "an import is running: try again when it has finished"
    ## said by any other command
  importWaitText* = "an import is running: waiting for it to finish"
    ## said by one that waits (`nch --wait`)
