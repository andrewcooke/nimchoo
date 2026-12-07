## The landmarks: places the author has named, each a position and a radius (see 001-schema.sql).  Pure database
## code, used by the naming (a landmark comes before every other name) and by `nch landmarks`.  A landmark made or
## deleted takes the names of the rides through its circle with it (every user's: the landmarks are shared), so that the
## task `ride-names` (`kept.nim`) names them again from the landmarks as they are.

import std/[options, strformat, unicode]
import ../../../core/[errors, ids]
import ../../resource/db/[sqltext, statement, store]
import ../../spine/importer/[named, passes]

{.push raises: [].}

const
  defaultRadiusM* = 1000.0
  minRadiusM* = 100.0
  maxRadiusM* = 20000.0
  maxPlaceName* = 60
    ## the most characters a name given by hand has (a landmark's, a climb's)

type Landmark* = object
  id*: int64
  name*: string
  lon*, lat*: float
  radiusM*: float

proc listLandmarks*(st: Store): seq[Landmark] {.raises: [StoreError].} =
  ## All of them, by name.
  st.db.query(
    Landmark,
    "select id, name, lon_deg, lat_deg, radius_m from landmark order by fold(name)",
  )

func placeNameProblem*(name: string): Option[string] =
  ## What is wrong with a name given by hand to a place (a landmark, a climb); none if it can be one: not empty, at most
  ## `maxPlaceName` characters (letters, not bytes), no control characters.
  let t = name.strip
  if t.len == 0:
    return some("a name cannot be empty")
  if t.runeLen > maxPlaceName:
    return some(fmt"a name has at most {maxPlaceName} characters")
  for c in t:
    if c < ' ' or c == '\x7f':
      return some("a name cannot hold control characters")

func sizeProblem*(radiusM: float): Option[string] =
  ## What is wrong with the radius of a landmark's circle; none if it can be one.
  if radiusM < minRadiusM or radiusM > maxRadiusM:
    return
      some(fmt"`--size` is from {int(minRadiusM)}m to {int(maxRadiusM) div 1000}km")

func problem(name: string, lon, lat, radiusM: float): Option[string] =
  ## What is wrong with these as a landmark (the name, the size, the position); none if they can be one.
  result = placeNameProblem(name)
  if result.isNone:
    result = sizeProblem(radiusM)
  if result.isNone and (lon < -180.0 or lon > 180.0 or lat < -90.0 or lat > 90.0):
    result = some("a position is from -90 to 90 north and -180 to 180 east")

proc forgetNamesThrough(st: Store, lon, lat, radiusM: float) {.raises: [StoreError].} =
  ## The rides whose route passes through the circle lose their names (null: not named yet).
  forgetNames(
    st,
    st.db.query(
      ActivityId,
      sqlOf("select a.id from activity a where ") &
        routePassesSql("a.id", "circle", lat, lon, radiusM),
    ),
  )

proc addLandmark*(
    st: Store, name: string, lon, lat, radiusM: float
) {.raises: [StoreError].} =
  ## Make a landmark; the name must not be used already (without regard to case or accents).
  let why = problem(name, lon, lat, radiusM)
  if why.isSome:
    raiseStore(why.get)
  if st.db.scalar(
    int,
    "select count(*) from landmark where fold(name) = fold(:name)",
    name = name.strip,
  ) != 0:
    raiseStore("there is a landmark called '" & name.strip & "' already")
  st.db.execute(
    "insert into landmark(name, lon_deg, lat_deg, radius_m) values (:name, :lon, :lat, :radiusM)",
    name = name.strip,
    lon = lon,
    lat = lat,
    radiusM = radiusM,
  )
  forgetNamesThrough(st, lon, lat, radiusM)

proc findLandmark*(st: Store, name: string): Option[Landmark] {.raises: [StoreError].} =
  ## The landmark called `name`, without regard to case or accents.
  st.db.queryOne(
    Landmark,
    "select id, name, lon_deg, lat_deg, radius_m from landmark where fold(name) = fold(:name)",
    name = name.strip,
  )

proc deleteLandmark*(st: Store, l: Landmark) {.raises: [StoreError].} =
  ## Delete the landmark.
  st.db.execute("delete from landmark where id = :id", id = l.id)
  forgetNamesThrough(st, l.lon, l.lat, l.radiusM)

proc landmarkAt*(
    st: Store, lon, lat: float
): Option[tuple[landmark: Landmark, distanceM: float]] {.raises: [StoreError].} =
  ## The landmark whose circle holds the position; if several do, the one whose centre is nearest.
  let found = st.db.queryOne(
    tuple[id: int64, name: string, lon, lat, radiusM, distanceM: float],
    """select id, name, lon_deg, lat_deg, radius_m, haversine_m(:lon, :lat, lon_deg, lat_deg) as d
      from landmark where d <= radius_m order by d limit 1""",
    lon = lon,
    lat = lat,
  )
  if found.isSome:
    let f = found.get
    result = some(
      (
        Landmark(id: f.id, name: f.name, lon: f.lon, lat: f.lat, radiusM: f.radiusM),
        f.distanceM,
      )
    )
