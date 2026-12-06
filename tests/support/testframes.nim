## A subject and some map frames that belong to no package: what the map is tested with, to show that it needs nothing of the
## packages above it (the real ones are tested with their providers: tests/activity/activities/test_mapframes.nim and
## tests/activity/climbs/test_mapframes.nim).

import nimchoo/core/[line, markup]
import std/[options, strutils]
import nimchoo/core/[errors, extension]
import nimchoo/pkg/resource/bundle/unpack
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/view/map/frames
import nimchoo/pkg/registry/subject/subjects
import nimchoo/pkg/spine/user/session

proc selectedCount(st: Session): int {.raises: [StoreError].} =
  st.db.scalar(
    int,
    "select count(*) from activity_selection where user_id = :userId",
    userId = st.userId,
  )

proc makeAlpha(st: Session): FrameData {.raises: [StoreError].} =
  ## One point for each activity in the selection.
  var fs: seq[string]
  for i in 0 ..< selectedCount(st):
    fs.add "{\"type\":\"Feature\",\"properties\":{\"kind\":\"alpha\",\"n\":" & $i &
      "},\"geometry\":{\"type\":\"Point\",\"coordinates\":[" & $i & ",0]}}"
  FrameData(
    geojson: "{\"type\":\"FeatureCollection\",\"features\":[" & fs.join(",") & "]}\n",
    warnings: @[~"a warning from alpha"],
  )

proc makeBeta(st: Session): FrameData {.raises: [StoreError].} =
  FrameData(geojson: "{\"type\":\"FeatureCollection\",\"features\":[]}\n")

proc makeGlobal(st: Session): FrameData {.raises: [StoreError].} =
  ## A frame that reads no selection.
  FrameData(geojson: "{\"type\":\"FeatureCollection\",\"features\":[]}\n")

proc makeBroken(st: Session): FrameData {.raises: [StoreError].} =
  raiseStore("the broken frame cannot be made")

proc frame(name: string, shown: bool, make: MakeFrame): MapFrame =
  MapFrame(
    subject: "things",
    name: name,
    summary: "the " & name & " frame",
    shown: shown,
    readsSelection: true,
    tables: @["activity_selection"],
    make: make,
    style: Bundle(
      name: "templates/test-map-" & name & ".json", data: "{ \"color\": \"#e03131\" }"
    ),
    styleKeys: @["color"],
    script:
      if name == "beta":
        some(
          Bundle(
            name: "templates/test-map-beta.js",
            data: "(features, ctx) => ({ caption: features.length + ' betas' })",
          )
        )
      else:
        none(Bundle),
  )

proc globalFrame(): MapFrame =
  result = frame("global", false, makeGlobal)
  result.readsSelection = false
  result.tables = @[]

proc testExtensions*(): Extensions =
  ## The subject `things` (the default) with the frames `alpha` (shown; drawn generically), `beta` (with a drawing of its own)
  ## and `broken`.
  result.add contribute(
    subjectPoint,
    Subject(
      name: "things",
      summary: ~"the things",
      selected: selectedCount,
      emptyHint: ~"select some things",
    ),
  )
  result.add contribute(mapFramePoint, frame("alpha", true, makeAlpha))
  result.add contribute(mapFramePoint, frame("beta", false, makeBeta))
  result.add contribute(mapFramePoint, frame("broken", false, makeBroken))
  result.add contribute(mapFramePoint, globalFrame())
