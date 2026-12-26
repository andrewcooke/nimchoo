## What a row of a table is about on the pictures of the thing (a ride's profile, its map): one stretch of it (a climb's
## effort, when it was ridden), or a band of what it varies in (a heart-rate zone), which it goes in and out of.
##
## A picture shows a band by its characters, each of which has a while of the ride: **a character is of the band that most
## of its time was in** (`mostIn`), so that each is of one band at most, and the bands take about as much of a picture as
## they did of the time.  (With every character that a band touches, one with half of the time took four fifths of a
## map.)  Pure.

import std/[algorithm, sequtils, tables]
import ../../../core/line

{.push raises: [].}

type
  Extent* = object ## a stretch of a thing from end to end (of a ride: Unix seconds)
    start*, finish*: float

  Bands* = seq[tuple[extent: Extent, band: int]]
    ## which band a thing was in, and when: in order, none over another; what is between two is in none

  AboutKind* = enum
    abStretch
    abBand

  About* = object
    case kind*: AboutKind
    of abStretch:
      ride*: int64
        ## the ride it is of: two may have been ridden at once (one recorded by two devices)
      extent*: Extent
    of abBand:
      bands*: Bands ## every band's, as a character is of the one that has the most of it
      band*: int
      styles*: seq[StyleName] ## its colour

func stretch*(ride: int64, e: Extent): About =
  ## One stretch of a ride.
  About(kind: abStretch, ride: ride, extent: e)

func stretch*(ride: int64, start, finish: float): About =
  stretch(ride, Extent(start: start, finish: finish))

func `==`*(a, b: About): bool =
  if a.kind != b.kind:
    return false
  case a.kind
  of abStretch:
    a.ride == b.ride and a.extent == b.extent
  of abBand:
    a.band == b.band and a.styles == b.styles and a.bands == b.bands

func mostIn*[T](
    bands: Bands, pieces: openArray[tuple[cell: T, extent: Extent]]
): Table[T, int] =
  ## The band each cell is of, the pieces of the thing (in order, none over another) being each in a cell: the one with
  ## the most of the cell's time (the lowest of two with as much); a cell with no time in any is left out.
  var spent: Table[T, OrderedTable[int, float]]
  var next = 0
  for (cell, e) in pieces:
    while next < bands.len and bands[next].extent.finish <= e.start:
      inc next
    for k in next ..< bands.len:
      let (within, band) = bands[k]
      if within.start >= e.finish:
        break
      let shared = min(within.finish, e.finish) - max(within.start, e.start)
      if shared > 0:
        spent.mgetOrPut(cell).mgetOrPut(band, 0.0) += shared
  for cell, by in spent:
    let bands = toSeq(by.keys).sorted
    let times = bands.mapIt(by.getOrDefault(it))
    result[cell] = bands[times.maxIndex]
