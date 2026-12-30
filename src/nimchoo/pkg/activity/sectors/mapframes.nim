## The frames of sectors on the map of the activities (`map/frames`): the gates of the sectors the activities have
## efforts on (the lines a ride has to cross), and the part of each ride that is an effort.  Each sector's kind
## (`sectors/kinds`) says what it is called; the frames only read.  The gates are drawn by the frames of a kind too
## (`gatesOf`, `gatesStyle`, `gatesScript`: the climbs subject's), and so are the routes of the rides over a kind's
## sectors (`routesOver`, drawn as the activities' routes are) and the sectors themselves: on the map of the activities
## as the parts of their routes that are on them (`riddenScript`), and on a kind's own as bands beside the road in the
## kind's colour (`sectorsScript`, `sectorsStyleKeys`).  The style of each is shipped here, next to the frame.

import std/[options, sequtils, tables]
import ../../../core/[errors, extension, ids, line, markup]
import ../../resource/cache/unpack
import ../../resource/db/[sqltext, statement]
import ../../spine/user/session
import ../activities/mapfeatures as activityFeatures
import ../activities/mapframes as activityFrames
import ../../view/map/[frames, geojson]
import ./[chosen, kinds, mapfeatures, match, routes]

{.push raises: [].}

proc kinded(
    st: Session, ids: seq[int64], kinds: seq[SectorKind]
): Table[int64, Kinded] {.raises: [StoreError].} =
  ## The sectors that are of one of the kinds, each named as shown, with its kind's names.
  for kind in kinds:
    for d in kind.describe(st, ids):
      result[d.id] =
        Kinded(id: d.id, name: d.cells[0].plainText, one: kind.one, many: kind.name)

proc gatesOf*(
    st: Session, sectors: seq[int64], kinds: seq[SectorKind]
): seq[GateLine] {.raises: [StoreError].} =
  ## The two gates of each of the sectors that is of one of the kinds (the lines `overPaths` counts a pass across): a
  ## subject of one kind asks only its own, so reads only its tables.
  let known = kinded(st, sectors, kinds)
  for id in sectors:
    if id in known:
      let (s, g) = (known.getOrDefault(id), gateLines(readRoute(st, id)))
      if g.isSome:
        result.add GateLine(sector: s, start: true, ends: g.get.start)
        result.add GateLine(sector: s, start: false, ends: g.get.finish)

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

proc makeGates(st: Session, things: seq[int64]): FrameData {.raises: [StoreError].} =
  let (ids, kinds) = (things.mapIt(ActivityId(it)), st.extensions.get(sectorKindPoint))
  var chosen: seq[int64]
  for kind in kinds:
    chosen.add chosenOfActivities(st, kind, ids)
  result.geojson = featureCollection(gatesOf(st, chosen, kinds).mapIt(gateFeature(it)))

const
  gatesTables = @["activity", "effort", "sector", "sector_selection"]
    ## what the gates read, besides the tables of each kind (`SectorKind.tables`)
  routesOverTables* = @["activity", "effort", "file", "route", "tagged"]
    ## what `routesOver` reads, besides what chose the sectors
  gatesStyle* = Bundle(
    name: "templates/activities-map-gates.json", data: staticRead("map-gates.json")
  )
  gatesScript* =
    Bundle(name: "templates/activities-map-gates.js", data: staticRead("map-gates.js"))
  gatesStyleKeys* = @["weight", "opacity"]
  gatesColours* = @[(key: "start", style: "start"), (key: "finish", style: "finish")]
  riddenScript* = Bundle(
    name: "templates/activities-map-ridden.js", data: staticRead("map-ridden.js")
  )
    ## the drawing of a kind's sectors on the map of the activities, the parts of the rides on them, with the style of
    ## the routes (`routesStyle`)
  sectorsScript* = Bundle(
    name: "templates/activities-map-sectors.js", data: staticRead("map-sectors.js")
  )
    ## the drawing of a kind's sectors, whose features have an id, a name, a length_m and facts (for the popup)
  sectorsStyleKeys* = @["opacity", "width_m", "gap_m", "lane_m"]
    ## the keys of a kind's style that `sectorsScript` reads

func riddenColours*(one: string): seq[MapColour] =
  ## Of `riddenScript`, for a kind ("climb"): the parts of the routes are in the routes' colour, and the one that the
  ## mouse is on in its list in `map+climb+cursor`.
  @[(key: "color", style: "route"), (key: "cursor", style: one & "+cursor")]

proc contributions*(): seq[Contribution] =
  ## The frames of the sectors, offered to the map for the activities.
  @[
    contribute(
      mapFramePoint,
      MapFrame(
        subject: "activities",
        name: "gates",
        summary: ~"the start and finish line of each climb and segment that is drawn",
        shown: false,
        tables: gatesTables,
        make: makeGates,
        style: gatesStyle,
        styleKeys: gatesStyleKeys,
        colours: gatesColours,
        script: some(gatesScript),
      ),
    )
  ]
