## What a module needs to add its own data to what `nch import` reads from a FIT file,
## without the importer knowing about it: the importer is older than such modules, so
## they hand it an `ImportStep`.  A step names the `record` fields it wants (say
## `heart_rate`); the importer collects them in the one pass over the file and, for each
## activity, calls the step's `write` with the values in time order.

import std/[options, tables]
import ../../../core/[errors, extension]
import ../../../core/ids
import ../../resource/db/statement
import ../../format/fit/time
import ../../library/warnings/warnings

{.push raises: [].}

type
  Sample* = object ## One reading of one field.
    t*: UnixTime
    v*: float

  Samples* = Table[string, seq[Sample]]
    ## The readings of an activity, by FIT field name: in time order, one per second at most.

  PathLabel* = object
    ## What a template of an import path caught from a file's path (`paths.nim`): `{bike}` caught "cotic" is the key
    ## "bike" and the value "cotic"; `{}` has no key.
    key*: Option[string]
    value*: string

  StepInput* = object ## What a step is given of an activity, besides its id.
    sport*, subSport*: string
      ## what the file says it was (the FIT profile's names; "" if it does not say): kept by no table of the importer
      ## (the `tags` step makes it a tag)
    samples*: Samples ## the `record` fields the steps asked for
    labels*: seq[PathLabel]
      ## what the template of the path caught (none for a plain path)

  ImportStep* = object
    label*, labels*: string ## what it writes, one and many: "channel reading(s)"
    channels*: seq[string] ## the `record` fields it wants
    write*: proc(
      db: DbConn, activityId: ActivityId, input: StepInput, warnings: var seq[Warning]
    ): int {.nimcall, raises: [StoreError].}
      ## write the rows for an activity (inside the transaction that imports it); returns how many, and adds to
      ## `warnings` what it noticed (the file's advisories)

  ExtraCount* = object ## How much of what a step wrote.
    n*: int
    one*, many*: string

const importStepPoint* = extensionPoint(ImportStep, "importer/steps")
  ## What other packages add to an import: `channels` contributes its step to this (dev/PACKAGES.md).
