## The kinds of segment (dev/segments.md): an extension point of this package, `segments/kinds`.  A package whose table
## makes segments a kind (`climbs`: `climb`) says how its segments are described, so that what shows any segment (the
## efforts of a ride in the summary) shows each as its kind says, and needs nothing of the packages above.

import ../../../core/[errors, extension]
import ../../spine/user/session

{.push raises: [].}

type
  Described* = object ## a segment as its kind describes it
    id*: int64
    cells*: seq[string] ## under the kind's headings, name first
    compact*: seq[string]
      ## the same for a table with no headings (each number with its unit), name first
    selected*: bool ## in the user's selection of its kind

  DescribeKind* =
    proc(st: Session, ids: seq[int64]): seq[Described] {.nimcall, raises: [StoreError].}
    ## those of the segments `ids` that are of the kind, described, in the order the kind shows them (the selected first)

  SegmentKind* = object
    name*: string ## what the user calls them ("climbs")
    one*: string ## one of them ("climb")
    tables*: seq[string]
      ## the tables `describe` reads (which the frames that ask it read: `mapframes.nim`)
    headings*: seq[string] ## of the cells, units after a slash ("gain/m")
    describe*: DescribeKind

const segmentKindPoint* = extensionPoint(SegmentKind, "segments/kinds")
  ## The kinds of segment, each from the package that makes them.
