## A stored climb's route, read from the database: the one reader (`parseLineString` reads the text), and the one thing
## said when it cannot be read.

import std/[options, strformat]
import ../../../core/errors
import ../../resource/db/[statement, store]
import ./match

{.push raises: [].}

func damagedRoute*(which: string): string =
  ## What is said of a route that cannot be read: `which` is "climb 12", "a climb".
  fmt"{which} has a route that cannot be read (damaged data): run `nch climbs --all --delete` and ask for the climbs again"

proc tryRoute*(st: Store, id: int64): Option[Path] {.raises: [StoreError].} =
  ## The route of the climb; none if it cannot be read (damaged data: the caller says so and leaves the work undone, never
  ## treating it as an empty route).
  parseLineString(
    st.db.scalar(
      Option[string], "select AsText(route) from segment where id = :id", id = id
    )
  )

proc readRoute*(st: Store, id: int64): Path {.raises: [StoreError].} =
  ## The route of the climb; a route that cannot be read is an error (`damagedRoute`).
  let route = tryRoute(st, id)
  if route.isNone:
    raiseStore(damagedRoute(fmt"climb {id}"))
  route.get
