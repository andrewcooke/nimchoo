## The tags an import gives an activity: its sport, from what its file says, `sport:SPORT:SUB-SPORT`
## (`sport:cycling:road`), or `sport:SPORT` when the sub-sport is not said (no sport, no tag; the words are the reader's, `ride/sport.nim`);
## what recorded it, as its file names them (`ride/recording.Devices`): the head unit, `unit:edge_130_plus`, and each kind
## of sensor outside it, `sensor:bike_speed`; and what
## the template of the import path caught (`importer/paths.nim`): `{bike}` that caught "cotic" is `bike:cotic`, `{}` that
## caught "foo" is `foo`.  What cannot be a tag (a space, a dot) is a warning, and no tag.  An import step
## (`importer/steps`): the importer calls `write` for each activity, inside the transaction that imports it, after the
## activity's row is written.

import std/[options, sequtils, strformat]
import ../../../core/[errors, ids]
import ../../library/ride/recording
import ../../library/warnings/warnings
import ../../resource/db/statement
import ../../spine/importer/steps
import ./[devices, sport, tag]

{.push raises: [].}

func sportTag*(sport, subSport: Option[string]): Option[Tag] =
  ## The sport as a tag, `sport:SPORT:SUB-SPORT` or `sport:SPORT`, or none if there is no sport.  A name that cannot be a
  ## tag gives none too.
  if sport.isNone:
    return none(Tag)
  let text =
    if subSport.isNone:
      fmt"{sportKey}{sport.get}"
    else:
      fmt"{sportKey}{sport.get}:{subSport.get}"
  parseTag(text).tag

func deviceTags*(d: Devices): seq[Tag] =
  ## What recorded an activity, as tags: `unit:UNIT` and `sensor:KIND` for each kind (a name that cannot be a tag gives
  ## none).
  var texts = d.sensors.mapIt(sensorKey & it)
  if d.unit.isSome:
    texts.insert unitKey & d.unit.get
  for text in texts:
    let t = parseTag(text).tag
    if t.isSome:
      result.add t.get

func labelTag*(l: PathLabel): tuple[tag: Option[Tag], problem: Option[string]] =
  ## What a template caught, as a tag (`key:value`, or the value alone), or what is wrong with it.
  let text =
    if l.key.isSome:
      fmt"{l.key.get}:{l.value}"
    else:
      l.value
  let r = parseTag(text)
  (r.tag, r.problem)

proc write(
    db: DbConn, activity: ActivityId, input: StepInput, warnings: var seq[Warning]
): int {.nimcall, raises: [StoreError].} =
  var tags: seq[Tag]
  let t = sportTag(input.sport, input.subSport)
  if t.isSome:
    tags.add t.get
  tags.add deviceTags(input.devices)
  for l in input.labels:
    let lt = labelTag(l)
    if lt.tag.isSome:
      tags.add lt.tag.get
    else:
      warnings.add wkPathTag, 0, fmt"the path gave no tag: {lt.problem.get}"
  result = db.addTags(activity, tags)

let tagsStep* = ImportStep(label: "tag", labels: "tags", write: write)
  ## The import step of this package (`package.nim` contributes it).
