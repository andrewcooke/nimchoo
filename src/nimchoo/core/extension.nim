## Extension points: where a low package calls code that a higher package supplies (dev/PACKAGES.md, "Extension
## points").  The package that defines a point owns its type and declares the point as a constant; a later
## package lists a contribution in its `package.nim`.  `core` knows no domain type, so a contribution holds
## its value type-erased; `get` gives the typed list back.
##
## A point takes any number of contributions, none included, and gives them in **dependency order**: a package's after
## those of the packages it depends on (on the same level, in the order the registry lists them).  That is the one order
## of every point; a point whose readers rely on it says so in its summary, and `depends` is what makes it hold.  A
## reader that wants another order sorts (a view; `upkeep/tasks`, whose tasks each run after those they need).
##
## All in memory: the registry collects the contributions when `nch` starts and `nch` puts them in `Globals`.
## Nothing here touches the database or the disk.

import std/[algorithm, options, os, strutils, tables]

{.push raises: [].}

type
  ExtensionPoint*[T] = object
    ## A place that packages can contribute values of type `T` to.
    name*: string
      ## unique among points: the package, then what is contributed, `"importer/steps"`
    module*: string
      ## where it is declared, from the packages' directory: "spine/importer/steps.nim"

  Contribution* = ref object of RootObj
    ## One value offered to a point, its type erased (see `contribute`).
    point*: string
    typeName*: string ## `$T`, to notice two points that share a name but not a type
    source*: string ## the package that made it (the registry puts it in)
    module*: string
      ## the file of the call to `contribute`, from the packages' directory: "activity/activities/mapframes.nim"
    line*: int ## and its line
    name*: Option[string]
      ## what is contributed, when it says: the value's `name` (a frame's, a subject's), or the expression given to
      ## `contribute` when that is one identifier (a procedure: `selectNewActivities`)

  Boxed[T] = ref object of Contribution
    value: T

  Extensions* = object ## What the packages contributed, by the name of the point.
    byPoint: Table[string, seq[Contribution]]

func moduleOf(file: string): string =
  ## A source file's path from the packages' directory ("spine/importer/steps.nim"), or its name if it is not in one.
  const marker = "/pkg/"
  let at = file.rfind(marker)
  if at >= 0:
    file[at + marker.len .. ^1]
  else:
    file.extractFilename

template extensionPoint*(T: typedesc, pointName: string): ExtensionPoint[T] =
  ## The point `pointName` of values `T`, declared in this module.
  ExtensionPoint[T](
    name: pointName,
    module: (
      block:
        const module = moduleOf(instantiationInfo(-1, true).filename)
        module
    ),
  )

func isIdentifier(text: string): bool =
  text.len > 0 and text[0] in IdentStartChars and text.allCharsInSet(IdentChars)

func contributed*[T](
    point: ExtensionPoint[T], value: T, module: string, line: int, expression: string
): Contribution =
  ## What `contribute` makes; called only by it, which knows where it is called from.
  var name = none(string)
  when compiles(value.name):
    when value.name is string:
      name = some(value.name)
  if name.isNone and expression.isIdentifier:
    name = some(expression)
  Boxed[T](
    point: point.name,
    typeName: $T,
    module: module,
    line: line,
    name: name,
    value: value,
  )

template contribute*[T](point: ExtensionPoint[T], value: T): Contribution =
  ## Offer `value` to `point`.  The type is checked here, by the compiler; where the call is, and what is contributed,
  ## are kept for `nch packages --point`.
  contributed(
    point,
    value,
    (
      block:
        const module = moduleOf(instantiationInfo(-1, true).filename)
        module
    ),
    instantiationInfo(-1).line,
    astToStr(value),
  )

func add*(e: var Extensions, c: Contribution) =
  ## Add a contribution.  The registry calls this in dependency order.
  e.byPoint.mgetOrPut(c.point, @[]).add c

func get*[T](e: Extensions, point: ExtensionPoint[T]): seq[T] =
  ## The values contributed to `point`, in the order they were added: dependency order, the one order of every point.
  ## Two points of one name but different types are a bug (the registry refuses them when it is built).
  for c in e.byPoint.getOrDefault(point.name):
    doAssert c of Boxed[T], "extension point '" & point.name & "' holds a " & c.typeName
    result.add Boxed[T](c).value

func points*(e: Extensions): seq[string] =
  ## The names of the points that have contributions, in order.
  for name in e.byPoint.keys:
    result.add name
  result.sort

func contributions*(e: Extensions, point: string): seq[Contribution] =
  ## What was contributed to the point, in the order `get` gives it (dependency order).
  e.byPoint.getOrDefault(point)
