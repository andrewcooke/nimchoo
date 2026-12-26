## What `nch plot ff --file` says about the latest value of each curve, a line each: the value, and the share
## of the earlier days on which it was higher ("top 1%" means only 1% of earlier days were higher:
## nearly the highest it has been), emphasised in the curve's style.
## Pure: lines of styled spans (see pkg/library/ui/style.nim), drawn with or without colour by the caller.

import std/[options, sequtils, strutils]
import ../../../core/[line, markup]
import ../../library/ui/[style, units]

{.push raises: [].}

type Standing* = object ## A value of a curve, and how it compares with the days before.
  value*: float
  earlier*: int ## days before (with a value) to compare with
  higher*: int ## how many of those had a higher value

func standing*(value: float, earlier: openArray[float]): Standing =
  ## A value, and how many of the earlier days' values (each at the end of its day) were higher.
  result = Standing(value: value, earlier: earlier.len)
  for e in earlier:
    if e > value:
      inc result.higher

func top*(s: Standing): Line =
  ## The share of the earlier days that were higher, as "top 4%": the smaller, the nearer the
  ## highest the curve has been.  "top <1%" if some were higher but fewer than 1 in 200; "top 0%" if
  ## none were.
  if s.earlier == 0:
    return ~"top {share(0)}"
  ~"top {share(100.0 * float(s.higher) / float(s.earlier))}"

func curve(name: string, style: StyleName, standing: Option[Standing]): Line =
  result.add ~"{name}: "
  if standing.isNone:
    result.add ~"-"
    return
  let s = standing.get
  let value = formatFloat(s.value, ffDecimal, 1)
  let shown = (if s.earlier == 0: plain(value)
  else: ~"{value} (" & top(s) & ~")")
  result.add shown.mapIt(
    Span(text: it.text, styles: @[style, styleName"em"] & it.styles)
  )

func noteLine*(
    label, model, what: string, style: StyleName, standing: Option[Standing]
): Line =
  ## One curve of one model, as `nch plot ff --file` says it: "2026-11-23 15:33  default  fitness: 1254.1 (top 78%)"
  ## (the values already scaled).
  result = plain(label & "  " & model & "  ")
  result.add curve(what, style, standing)
