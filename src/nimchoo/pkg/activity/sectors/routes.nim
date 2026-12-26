## A stored sector's route, read from the database: the one reader (`parseLineString` reads the text), and the one thing
## said when it cannot be read.

import std/[options, strformat, tables]
import ../../../core/errors
import ../../resource/db/[statement, store]
import ./[display, match, shown]

{.push raises: [].}

proc damagedRoute*(st: Store, id: int64): string {.raises: [StoreError].} =
  ## What is said of the sector's route when it cannot be read, by its name as it is shown.
  let name = shownNames(st).getOrDefault(id, notYetNamed)
  let which = if name == notYetNamed: "a climb or segment not yet named" else: name
  fmt"{which} has a route that cannot be read (damaged data): run `nch db --delete` and import again"

proc tryRoute*(st: Store, id: int64): Option[Path] {.raises: [StoreError].} =
  ## The route of the sector; none if it cannot be read (damaged data: the caller says so and leaves the work undone,
  ## never treating it as an empty route).
  parseLineString(
    st.db.scalar(
      Option[string], "select AsText(route) from sector where id = :id", id = id
    )
  )

proc readRoute*(st: Store, id: int64): Path {.raises: [StoreError].} =
  ## The route of the sector; a route that cannot be read is an error (`damagedRoute`).
  let route = tryRoute(st, id)
  if route.isNone:
    raiseStore(damagedRoute(st, id))
  route.get
