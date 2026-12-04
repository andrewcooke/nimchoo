## The sections of a summary: what the packages that know a subject contribute for the summary to show of one of its
## things (an activity).  The summary is a view; a section says what to show, made by the package that knows it, so the
## summary needs nothing of the packages above it.  This is an extension point of this package (`summarySectionPoint`).
##
## A section is two steps (dev/summary.md, F 10 and 18).  Its `read` takes what it needs of one thing from the database,
## once (the slow part), and gives the *forms* of its block, widest first: closures that hold what was read, typed only
## inside the section, each making the block when called (most sections have one form; the efforts have a compact one
## too).  A block is lines in the markup, each ranked by its styles (a headline in `em`, plain text, a table in `th` and
## `tr`, or a compact one in `tc`, an aside in `hide`: `blocks`).  The view shows the first form that is narrow enough
## for the window (`layout.chosen`, asking for the next only when one is too wide: again when the window is resized),
## and of it what fits, the most important first.  What is shown is the section's; which form, how and where is the
## view's.

import std/options
import ../../core/[errors, extension, line]
import ../subject/subjects
import ../user/session

{.push raises: [].}

type
  Form* = proc(): seq[Line] {.closure, raises: [].}
    ## a form of the block of what was read

  ReadSection* = proc(st: Session, ext: Extensions, id: int64): seq[Form] {.
    nimcall, raises: [StoreError]
  .}
    ## read what the section shows of the thing `id` (an activity), in a transaction that only reads (with what the
    ## packages contributed, for a section that has a point of its own): the forms of its block, widest first; none: it
    ## has nothing to show of it (no heart rate, no efforts)

  SummarySection* = object
    subject*: string ## the subject it is a section of ("activities")
    name*: string ## what the user calls it, in the order of the sections ("climbs")
    summary*: string ## one line: what it shows
    prepare*: Option[Prepare]
      ## what it needs written before it is read, done once before the summary is shown (the impulses); none: nothing
    read*: ReadSection

const summarySectionPoint* = extensionPoint(SummarySection, "summary/sections")
  ## The sections the packages that know a subject offer the summary.
