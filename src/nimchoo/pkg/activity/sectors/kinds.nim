## The kinds of sector: an extension point of this package, `sectors/kinds`.  A package whose table
## makes sectors a kind (`climbs`: `climb`) says how its sectors are described, so that what shows any sector (the
## efforts of a ride in the summary) shows each as its kind says, and needs nothing of the packages above.

import ../../../core/[errors, extension]
import ../../spine/user/session

{.push raises: [].}

type
  Described* = object ## a sector as its kind describes it
    id*: int64
    cells*: seq[string] ## under the kind's headings, name first
    selected*: bool ## in the user's selection of its kind

  DescribeKind* =
    proc(st: Session, ids: seq[int64]): seq[Described] {.nimcall, raises: [StoreError].}
    ## those of the sectors `ids` that are of the kind, described, in the order the kind shows them (the selected first)

  SectorKind* = object
    name*: string ## what the user calls them ("climbs")
    one*: string ## one of them ("climb")
    tables*: seq[string]
      ## the tables `describe` reads (which the frames that ask it read: `mapframes.nim`)
    headings*: seq[string] ## of the cells (each cell with its unit: "+89m")
    describe*: DescribeKind

const sectorKindPoint* = extensionPoint(SectorKind, "sectors/kinds")
  ## The kinds of sector, each from the package that makes them.
