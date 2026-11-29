import std/strformat
import ./src/lib

proc inGeneric[T](x: T): bool =
  x in usedInGeneric

# onlyInAComment is named here, in a comment: not a use
echo usedByMain(), callIt(), generic("a"), inGeneric("a"), cRed
echo fmt"{throughFmt()}"
noop()
echo Shown()
