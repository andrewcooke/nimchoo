## The sections of a summary: what the packages that know a subject contribute for the summary to show of one of its
## things (an activity).  The summary is a view; a section says what to show, made by the package that knows it, so the
## summary needs nothing of the packages above it.  This is an extension point of this package (`summarySectionPoint`).
##
## A section is two steps (dev/summary.md, F 10 and 18).  Its `read` takes what it needs of one thing from the database,
## once (the slow part), and gives a closure that holds it, typed only inside the section.  Called with a width (a hint:
## the view cuts what is wider), the closure gives the section's *block*: lines in the markup, each ranked by its styles
## (a headline in `em`, plain text, a table in `th` and `tr`, an aside in `hide`: `blocks`), of which the view shows what
## fits, the most important first.  What is shown is the section's; how and where is the view's.

import std/options
import ../../core/[errors, extension, line]
import ../subject/subjects
import ../user/session

{.push raises: [].}

type
  Drawn* = proc(width: int): seq[Line] {.closure, raises: [].}
    ## the block of what was read, for a width (a hint)

  ReadSection* = proc(st: Session, ext: Extensions, id: int64): Option[Drawn] {.
    nimcall, raises: [StoreError]
  .}
    ## read what the section shows of the thing `id` (an activity), in a transaction that only reads (with what the
    ## packages contributed, for a section that has a point of its own); none: it has nothing to show of it (no heart
    ## rate, no efforts)

  SummarySection* = object
    subject*: string ## the subject it is a section of ("activities")
    name*: string ## what the user calls it, in the order of the sections ("climbs")
    summary*: string ## one line: what it shows
    prepare*: Option[Prepare]
      ## what it needs written before it is read, done once before the summary is shown (the impulses); none: nothing
    read*: ReadSection

const summarySectionPoint* = extensionPoint(SummarySection, "summary/sections")
  ## The sections the packages that know a subject offer the summary.
