## The symbols to judge: each name says what the tool should find.

import std/macros

type
  Colour* = enum ## named nowhere else, but its values are used: a use of the type
    cRed
    cBlue

  UnusedType* = object

  Shown* = object ## shown by `echo`, which calls `$` where nimsuggest does not see it

const
  usedInGeneric* = ["a", "b"]
    ## nimsuggest misses `x in usedInGeneric` in a generic body (in main.nim)
  unusedConst* = 3

proc unusedProc*(): int =
  1

proc onlyInAComment*(): int =
  2

proc localOnly*(): int =
  3

proc testsOnly*(): int =
  4

proc localAndTests*(): int =
  5

proc usedByMain*(): int =
  localOnly() + localAndTests()

proc throughFmt*(): int =
  6

proc inTemplate*(): int =
  7

proc markedUsed*(): int {.used.} =
  8

proc `$`*(s: Shown): string =
  "shown"

template callIt*(): int =
  inTemplate()

proc generic*[T](x: T): bool =
  x == x

macro noop*(): untyped =
  newEmptyNode()
