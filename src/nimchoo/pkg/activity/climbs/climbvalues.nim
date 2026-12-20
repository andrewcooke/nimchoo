## The climb's figures, as values of the subject `climbs` (`subject/values`): its gain, length and gradient, and how
## often it was ridden, each SQL over the climb's rows `s` (`sector`) and `c` (`climb`).  Each gives a range option
## (`--gain 100m..`) and a key of `--sort` of `nch climbs`.  The gain, the length and the gradient are in every climb's
## description (`describe.nim`, the same in every view), so they are `shown`: the listing adds a column only for a value
## used that the description lacks (the efforts).

import ../../../core/[extension, markup]
import ../../resource/db/sqltext
import ../../spine/user/session
import ../../registry/subject/[sort, values]

{.push raises: [].}

func gainValue(): Value =
  ## The height gained, the size of a climb: its default order.
  Value(
    subject: "climbs",
    name: "gain",
    tables: @["climb"],
    quantity: quHeight,
    descending: true,
    help: ~"the height gained",
    first: ~"the most first",
    total: toNone,
    shown: true,
    sql: sqlOf("c.gain_m"),
  )

func lengthValue(): Value =
  Value(
    subject: "climbs",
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

func gradientValue(): Value =
  Value(
    subject: "climbs",
    name: "gradient",
    tables: @["climb"],
    quantity: quGradient,
    descending: true,
    help: ~"the average gradient, in per cent",
    first: ~"the steepest first",
    total: toNone,
    shown: true,
    sql: sqlOf("c.gradient_pct"),
  )

func effortsValue(): Value =
  Value(
    subject: "climbs",
    name: "efforts",
    tables: @["effort"],
    quantity: quCount,
    descending: true,
    help: ~"how often it was ridden (by everyone)",
    first: ~"the most ridden first",
    total: toSum,
    shown: false,
    sql: sqlOf("(select count(*) from effort e where e.sector_id = s.id)"),
  )

proc contributions*(): seq[Contribution] =
  ## The climb's own values.
  @[
    contribute(valuePoint, gainValue()),
    contribute(valuePoint, lengthValue()),
    contribute(valuePoint, gradientValue()),
    contribute(valuePoint, effortsValue()),
  ]

const defaultClimbOrder* = @[SortBy(key: gainValue().key)] ## the biggest first

func climbValues*(all: seq[Value]): seq[Value] =
  ## The values of the climbs, of those of every subject (`valuePoint`).
  valuesOf(all, "climbs")

proc climbValues*(st: Session): seq[Value] =
  ## The values of the climbs the session's registry has.
  climbValues(st.extensions.get(valuePoint))
