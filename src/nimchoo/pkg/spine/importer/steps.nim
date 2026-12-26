## What a module needs to add its own data to what `nch import` reads from a file, without the importer knowing about
## it: the importer is older than such modules, so they hand it an `ImportStep`.  The importer reads every reading (the
## `readings` package) in the one pass over the file and, for each activity, calls each step's `write` with them in time
## order.

import std/options
import ../../../core/[errors, extension, ids]
import ../../library/ride/[coord, recording]
import ../../library/warnings/warnings
import ../../resource/db/statement

{.push raises: [].}

type
  PathLabel* = object
    ## What a template of an import path caught from a file's path (`paths.nim`): `{bike}` caught "cotic" is the key
    ## "bike" and the value "cotic"; `{}` has no key.
    key*: Option[string]
    value*: string

  StepInput* = object ## What a step is given of an activity, besides its id.
    sport*, subSport*: Option[string]
      ## what the file says it was, in the program's words where the reader knows them (`ride/sport.nim`): kept by no
      ## table of the importer (the `tags` step makes it a tag)
    devices*: Devices
      ## what recorded its file (the head unit, the sensors outside it), in the words of the file's format: kept by no
      ## table of the importer (the `tags` step makes them tags)
    samples*: Samples ## the readings
    coords*: seq[Coord]
      ## the positions, in time order, after the cleaning (`ride/clean.nim`)
    labels*: seq[PathLabel]
      ## what the template of the path caught (none for a plain path)

  ImportStep* = object
    label*, labels*: string ## what it writes, one and many: "reading(s)"
    write*: proc(
      db: DbConn, activityId: ActivityId, input: StepInput, warnings: var seq[Warning]
    ): int {.nimcall, raises: [StoreError].}
      ## write the rows for an activity (inside the transaction that imports it); returns how many, and adds to
      ## `warnings` what it noticed (the file's advisories)

  ExtraCount* = object ## How much of what a step wrote.
    n*: int
    one*, many*: string

const importStepPoint* = extensionPoint(ImportStep, "importer/steps")
  ## What other packages add to an import: `series` contributes the readings, `tags` the tags (dev/PACKAGES.md).
