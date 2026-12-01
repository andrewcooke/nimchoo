## The project's own files, for the tests that read the whole source for a class of bug.  Found from this file, not from
## the directory the tests run in, and never empty: a walk of a directory that is not there finds nothing, and a test that
## refuses what it finds would pass having read nothing (F4 of the fifth review).

import std/[algorithm, os, sequtils, strutils]

const repository* = currentSourcePath().parentDir.parentDir.parentDir
  ## the top of the repository

type Source* = object ## a file of the project, read
  path*: string ## from the top of the repository, `/` between its parts
  text*: string

proc sources*(dir: string, extensions: openArray[string] = [".nim"]): seq[Source] =
  ## The files under `dir` (a path from the top of the repository) whose names end with one of `extensions`, read, in a
  ## fixed order.  A `dir` that is not there, or holds none, is a bug of the test.
  let top = repository / dir
  doAssert dirExists(top), "no directory " & top
  for path in walkDirRec(top, relative = true):
    if extensions.anyIt(path.endsWith(it)):
      result.add Source(
        path: (dir / path).replace('\\', '/'), text: readFile(top / path)
      )
  result.sort(
    proc(a, b: Source): int =
      cmp(a.path, b.path)
  )
  doAssert result.len > 0, "no " & extensions.join(" or ") & " file under " & top
