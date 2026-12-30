## What the frames of the sectors of a kind (the climbs, the segments) on a map (`map/frames`) have in common: the
## sectors themselves, on the map of the activities as the parts of their routes that are on them (`riddenScript`: the
## page draws them) and on the kind's own as bands beside the road in the kind's colour (`sectorsScript`,
## `sectorsStyleKeys`), both with their gates; and the routes of the rides over them (`routesOver`, drawn as the
## activities' routes are).

import std/sequtils
import ../../../core/[errors, ids, line, markup]
import ../../resource/cache/unpack
import ../../resource/db/[sqltext, statement]
import ../../spine/user/session
import ../activities/mapfeatures as activityFeatures
import ../activities/mapframes as activityFrames
import ../../view/map/[frames, geojson]
import ./kinds

{.push raises: [].}

proc ridesOver(
    st: Session, sectors: seq[int64]
): seq[ActivityId] {.raises: [StoreError].} =
  ## The user's activities that have an effort on any of the sectors, oldest first.
  st.db.query(
    ActivityId,
    """select a.id from activity a join file f on f.id = a.file_id
        where f.user_id = :userId and exists (select 1 from effort e
          where e.activity_id = a.id and e.sector_id in (select value from json_each(:sectors)))
        order by a.start_epoch, a.id""",
    userId = st.userId,
    sectors = jsonList(sectors),
  )

proc routesOver*(
    st: Session, sectors: seq[int64], kind: SectorKind
): FrameData {.raises: [StoreError].} =
  ## The frame of the routes of the user's rides over the sectors (of a kind), drawn as the activities'
  ## routes are (`routesStyle`, `routesScript`), with a note when they rode none.
  let rides = ridesOver(st, sectors)
  if rides.len == 0:
    let what = kind.name
    result.warnings.add (
      if sectors.len == 1: ~"you have not ridden the {kind.one}"
      else: ~"you have ridden none of the selected {what}"
    )
  result.geojson = featureCollection(routesOf(st, rides).mapIt(routeFeature(it)))

const
  routesOverTables* = @["activity", "effort", "file", "route", "tagged"]
    ## what `routesOver` reads, besides what chose the sectors
  gatesColours* = @[(key: "start", style: "start"), (key: "finish", style: "finish")]
    ## of the gates, in the drawing of a kind's sectors
  riddenColours* = @[(key: "color", style: "route")] & gatesColours
    ## of the sectors on the map of the activities (the page draws them)
  riddenScript* = Bundle(
    name: "templates/activities-map-ridden.js", data: staticRead("map-ridden.js")
  )
    ## of a kind's sectors on the map of the activities: the page draws the parts of the rides on them
  sectorsScript* = Bundle(
    name: "templates/activities-map-sectors.js", data: staticRead("map-sectors.js")
  )
    ## the drawing of a kind's sectors, whose features have an id, a name, a length_m, facts (for the popup) and gates
  sectorsStyleKeys* = @["opacity", "width_m", "gap_m", "lane_m"]
    ## the keys of a kind's style that `sectorsScript` reads
