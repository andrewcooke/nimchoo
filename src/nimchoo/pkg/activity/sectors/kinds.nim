## The kinds of sector: an extension point of this package, `sectors/kinds`.  A package whose table
## makes sectors a kind (`climbs`: `climb`) says how its sectors are described, so that what shows any sector (the
## efforts of a ride in the summary) shows each as its kind says, and needs nothing of the packages above.

import std/strutils
import ../../../core/[errors, extension, line]
import ../../resource/db/sqltext
import ../../spine/user/session
import ../altitude/marks
export marks.MarkSide

{.push raises: [].}

type
  Described* = object ## a sector as its kind describes it
    id*: int64
    cells*: seq[Line] ## under the kind's headings, name first
    selected*: bool ## in the user's selection of its kind

  DescribeKind* =
    proc(st: Session, ids: seq[int64]): seq[Described] {.nimcall, raises: [StoreError].}
    ## those of the sectors `ids` that are of the kind, described, in the order the kind shows them (its own: `natural`), each saying whether it is selected

  SectorKind* = object
    name*: string ## what the user calls them ("climbs")
    one*: string ## one of them ("climb")
    source*: Sql
      ## the sectors of the kind, as a query's `from`: `sector s` joined to its row `c` of the kind's own table, keyed
      ## by `sector_id` ("sector s join climb c on c.sector_id = s.id"), written by the kind's package (which may read
      ## its table)
    members*: Sql
      ## the ids of the sectors of the kind, as a query ("select sector_id from climb")
    natural*: seq[tuple[column: string, descending: bool]]
      ## its own order, the first of them first, columns of `s` and `c` (`("c.gain_m", true)`: the biggest climb)
    tables*: seq[string]
      ## the tables `describe` reads (which the frames that ask it read: `mapframes.nim`)
    headings*: seq[string] ## of the cells (each cell with its unit: "+89m")
    sortedBy*: seq[tuple[heading, key: string]]
      ## the headings that sort a table of the sectors, each by the key of the kind's subject that orders them so
      ## (a climb's gain: `nch climbs --sort gain`)
    describe*: DescribeKind
    marks*: MarkSide
      ## where its efforts are marked on the profile of a ride (`altitude/marks`: a climb above, a segment below), the
      ## number of each as its row in the efforts' table shows it

func naturalSql*(k: SectorKind): string =
  ## Its own order, as what follows `order by`, then the number (so the order is always the same).
  var parts: seq[string]
  for (column, descending) in k.natural:
    parts.add column & (if descending: " desc" else: "")
  parts.add "s.id"
  parts.join(", ")

const sectorKindPoint* = extensionPoint(SectorKind, "sectors/kinds")
  ## The kinds of sector, each from the package that makes them.
