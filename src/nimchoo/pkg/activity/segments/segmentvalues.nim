## The segment's figures, as values of the subject `segments` (`subject/values`): its length, how often it was ridden,
## and by how many rides, each SQL over the segment's rows `s` (`sector`) and `c` (`segment`).  Each gives a range
## option (`--rides 10..`) and a key of `--sort` of `nch segments`.  The length is in every segment's description
## (`sectorkind.nim`), the efforts are always a column beside it (`sectors/listing.besideOf`), and the rides, which are
## nearly always as many, one when they are used.

import ../../../core/[extension, markup]
import ../../resource/db/sqltext
import ../../registry/subject/[sort, values]

{.push raises: [].}

func lengthValue(): Value =
  Value(
    subject: "segments",
    name: "length",
    tables: @["sector"],
    quantity: quDistance,
    descending: true,
    help: ~"the length",
    first: ~"the longest first",
    total: toNone,
    shown: true,
    sql: sqlOf("s.length_m"),
  )

func effortsValue(): Value =
  Value(
    subject: "segments",
    name: "efforts",
    tables: @["effort"],
    quantity: quCount,
    descending: true,
    help: ~"how often it was ridden (by everyone; a ride along it twice counts twice)",
    first: ~"the most efforts first",
    total: toSum,
    shown: true,
    sql: sqlOf("(select count(*) from effort e where e.sector_id = s.id)"),
  )

func ridesValue(): Value =
  ## How many rides went along it, which is what makes a segment: its default order.
  Value(
    subject: "segments",
    name: "rides",
    tables: @["effort"],
    quantity: quCount,
    descending: true,
    help: ~"how many rides went along it (by everyone)",
    first: ~"the most ridden first",
    total: toNone,
    shown: false,
    sql: sqlOf(
      "(select count(distinct e.activity_id) from effort e where e.sector_id = s.id)"
    ),
  )

proc contributions*(): seq[Contribution] =
  ## The segment's own values.
  @[
    contribute(valuePoint, lengthValue()),
    contribute(valuePoint, effortsValue()),
    contribute(valuePoint, ridesValue()),
  ]

const defaultSegmentOrder* = @[SortBy(key: ridesValue().key)] ## the most ridden first

func segmentValues*(all: seq[Value]): seq[Value] =
  ## The values of the segments, of those of every subject (`valuePoint`).
  valuesOf(all, "segments")
