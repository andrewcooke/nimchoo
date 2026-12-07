## Whether an activity's route passes through a circle: the one condition for it (`nch activities --near`, and the rides
## whose names a landmark changes).

import ../../resource/db/[distance, sqltext]

{.push raises: [].}

func routePassesSql*(idColumn, name: string, lat, lon, metres: float): Sql =
  ## The condition that the route of the activity whose id is `idColumn` passes within `metres` of the point: the index
  ## of the routes (a route's row is its activity's id) finds those whose box meets the circle's, and the distance on the
  ## ground from the point to the line decides (quickly: `db/distance`).  Its values are named from `name`.
  sqlOf("(") & boxMeetsSql(idColumn, "route", "geom", name, lat, lon, metres) &
    " and exists (select 1 from route r where r.activity_id = " & idColumn & " and " &
    withinSql("r.geom", name, lat, metres) & "))"
