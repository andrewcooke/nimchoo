## Which activity a row of a query is about: the columns that say it (`whichSql`) and the description made of them
## (`infoOf`: an `ActivityInfo`, which `importer/describe` says the standard way).  Here, as the sport is a tag.

import std/options
import ../../library/time/time
import ../../spine/importer/describe
import ./sport

{.push raises: [].}

type Which* = tuple[startT, endT: int64, sport: string, place, name: Option[string]]
  ## what `whichSql` selects, in its order (a longer row has fields of the same names)

func whichSql*(): string =
  ## The columns, of the activity `a`: its place and name are null if it is not named yet or there is nothing to say.
  "a.start_epoch as start_epoch, a.end_epoch as end_epoch, " & sportSql() &
    " as sport, nullif(a.start_place, '') as pname, nullif(a.name, '') as aname"

func infoOf*[R: tuple](r: R): ActivityInfo =
  ## The description of the activity of a row that has the fields of `Which`.
  let (sport, subSport) = sportParts(r.sport)
  ActivityInfo(
    startT: UnixTime(r.startT),
    endT: UnixTime(r.endT),
    sport: sport,
    subSport: subSport,
    place: r.place,
    name: r.name,
  )
