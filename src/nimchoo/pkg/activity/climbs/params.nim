## What the command line of `nch climbs` has of its own (the rest is every kind's: `sectors/params`): the criteria of
## categories and of near copies.  Pure.

import std/[math, options, strutils]
import ../../library/args/args
import ../altitude/rules
import ../sectors/[match, overlap, params]

{.push raises: [].}

type
  ClimbOwn* = object ## the criteria that are the climbs' own
    categories*: seq[Category] ## of these categories
    duplicates*: bool ## that are near copies of another (`overlap.nearCopies`)

  ClimbCriteria* = Criteria[ClimbOwn]

proc takeCategories(
    p: var Raw[ClimbOwn], name: string, values: seq[string]
): Problem {.nimcall.} =
  for v in values:
    let c = categoryNamed(v)
    if c.isNone:
      return refuse(~"'{v}' is not a category (they are {categoryNames().join(\" \")})")
    p.own.categories.add c.get
  fine

func addCategoryUnit(value, unit: string): Option[string] =
  ## "3cat" for "3": the unit after the number of a category; none for anything else.
  if categoryNamed(value & unit).isSome:
    some(value & unit)
  else:
    none(string)

func climbOptions*(): seq[Opt[Raw[ClimbOwn]]] =
  ## The options of the climbs' own criteria.
  @[
    customFlag(
      Raw[ClimbOwn],
      ["--duplicates"],
      ~"the climbs that are nearly the same as another (more than {int(round((1 - nearCopyLimit) * 100))}% of each lies within {int(gateRadius)}m of the other): a ride that stops a little short of a climb's top makes a climb of its own",
      (
        block:
          p.own.duplicates = true
          fine
      ),
    ),
    listOption[Raw[ClimbOwn]](
      ["--categories"],
      takeCategories,
      "CAT...",
      ~"the climbs of these categories ({categoryNames().join(\" \")}, by the height gained); a unit left out is filled in, after asking",
      Completion(kind: ckWords, words: categoryNames()),
    )
      .withUnit(categoryUnit, addCategoryUnit),
  ]

func ownGiven*(own: ClimbOwn): bool =
  ## Whether any of the climbs' own criteria is given.
  own.duplicates or own.categories.len > 0

func used*(own: ClimbOwn): seq[string] =
  ## The values the climbs' own criteria use, which the list shows: of near copies, the more ridden is the one to keep.
  if own.duplicates:
    @["efforts"]
  else:
    @[]
