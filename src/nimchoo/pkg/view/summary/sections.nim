## The sections of a summary: what the packages that know a subject contribute for the summary to show of one of its
## things (an activity).  The summary is a view; a section says what to show, made by the package that knows it, so the
## summary needs nothing of the packages above it.  This is an extension point of this package (`summarySectionPoint`).
##
## A section's `read` takes what it needs of one thing from the database, once, and gives its block (`blocks`): its lines
## in the markup (a headline in `em`, plain text, a table in `th` and `tr`, an aside in `hide`), read into pieces, its
## tables with the things their rows show, if they are things the window can open (a climb in a ride's efforts).
## What is shown is the section's; how and where is the view's.

import ../../../core/[errors, extension, line]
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
    needs*: seq[string]
      ## the tasks of `upkeep/tasks` whose work it reads ("impulses"), brought up to date before the summary is shown
    read*: ReadSection

const summarySectionPoint* = extensionPoint(SummarySection, "summary/sections")
  ## The sections the packages that know a subject offer the summary.
