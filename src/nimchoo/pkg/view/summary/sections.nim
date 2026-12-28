## The sections of a summary: what the packages that know a subject contribute for the summary to show of one of its
## things (an activity).  The summary is a view; a section says what to show, made by the package that knows it, so the
## summary needs nothing of the packages above it.  This is an extension point of this package (`summarySectionPoint`).
##
## A section's `read` takes what it needs of one thing from the database, once, and gives its block (`blocks`): its
## pieces (a headline in `em`, plain text, a table as a `tabular.Grid`, an aside in `hide`), its tables with the things
## their rows show, if they are things the window can open (a climb in a ride's efforts: each row's id).
## What is shown is the section's; how and where is the view's.

import ../../../core/[errors, extension, line]
import ../../library/ui/laidout
import ../../spine/user/session
import ./blocks

{.push raises: [].}

type
  ReadSection* = proc(st: Session, ext: Extensions, id: int64): seq[Piece] {.
    nimcall, raises: [StoreError]
  .}
    ## read what the section shows of the thing `id` (an activity), in a transaction that only reads (with what the
    ## packages contributed, for a section that has a point of its own): its block; none: it has nothing to show of it
    ## (no heart rate, no efforts)

  SummarySection* = object
    subject*: string ## the subject it is a section of ("activities")
    name*: string ## what the user calls it, in the order of the sections ("climbs")
    summary*: Line ## one line, markup (`~"..."`): what it shows
    tables*: seq[string]
      ## the tables it reads, whose work (`upkeep/tasks`) is brought up to date before the summary is shown
    read*: ReadSection

type SummaryInset* = object
  ## a picture of a thing (a small map), shown over its page while its key says so (`ui/inset`), and over a page whose
  ## own thing has none, with the cursor on a row that names it
  subject*: string ## the subject it is of ("activities")
  name*: string ## "map": the heading of its box
  key*: char ## none of the window's own keys
  does*: string ## what it is, for the list of keys: "a small map"
  tables*: seq[string] ## the tables it reads (as a section's)
  context*: string
    ## the subject of what it has behind the thing ("activities"), of which a page that lists some says which
    ## (`laidout.Behind`)
  draw*: proc(
    st: Session, id: int64, behind: Behind, wider: float, columns, rows: int
  ): Picture {.nimcall, raises: [StoreError].}
    ## read what it shows of the thing `id`, `wider` than its own by that factor, and draw it in so many columns and
    ## rows, or say why it cannot be (`inset.saying`)

const summaryInsetPoint* = extensionPoint(SummaryInset, "summary/insets")
  ## The pictures the packages that know a subject offer to show over a thing's page.

const summarySectionPoint* = extensionPoint(SummarySection, "summary/sections")
  ## The sections the packages that know a subject offer the summary.
