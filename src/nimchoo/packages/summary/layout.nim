## What a page of the summary holds: the title, then the sections at the levels that fit the window.  Pure: the forms and
## the size of the window are given.
##
## Fitting (dev/summary.md, F 5): every section starts out not shown; the level rises a step at a time, and at each level
## the sections are upgraded in the user's order (a section's form there replacing the one it had), until the next form
## would not fit.  The sections left out end the page in a line of their names ("... zones, impulse", in `bad`); room for
## it is kept while any is left out.  Every line is cut to the width.  `full` is every section at its highest level, for
## output that is read after (`--full`, a pipe).

import std/[options, strutils]
import ../../core/[line, markup]
import ./sections

{.push raises: [].}

type Shown* = object ## a section's forms for this page
  name*: string
  forms*: Forms

func height(forms: Forms, level: int): int =
  ## How many lines a section takes at `level` (0: not shown).
  if level == 0:
    0
  else:
    forms[level - 1].get.len

func highest(forms: Forms): Option[seq[Line]] =
  for k in countdown(levels - 1, 0):
    if forms[k].isSome:
      return forms[k]

func levelsFitting*(sections: seq[Shown], room: int): seq[int] =
  ## The level of each section (0: left out) on a page with `room` lines below the title.
  result = newSeq[int](sections.len)
  var used = 0
  proc waiting(levels: seq[int]): bool =
    ## whether a section that has something to show is left out (and so needs the last line)
    for i, s in sections:
      if levels[i] == 0 and highest(s.forms).isSome:
        return true

  for level in 1 .. levels:
    for i, s in sections:
      if s.forms[level - 1].isNone:
        continue
      var tried = result
      tried[i] = level
      let usedThen = used - height(s.forms, result[i]) + height(s.forms, level)
      if usedThen + (if waiting(tried): 1 else: 0) > room:
        return
      result = tried
      used = usedThen

func page*(title: Line, sections: seq[Shown], width, height: int): seq[Line] =
  ## The page for a window `width` columns wide and `height` lines high: the title, the sections that fit, and the names
  ## of those left out.
  result.add title.truncated(width)
  let chosen = levelsFitting(sections, height - 1)
  var left: seq[string]
  for i, s in sections:
    if chosen[i] > 0:
      for l in s.forms[chosen[i] - 1].get:
        result.add l.truncated(width)
    elif highest(s.forms).isSome:
      left.add s.name
  if left.len > 0:
    let names = left.join(", ")
    result.add (~"<bad ... {names}>").truncated(width)

func full*(title: Line, sections: seq[Shown]): seq[Line] =
  ## Every section at its highest level, under the title.
  result.add title
  for s in sections:
    let f = highest(s.forms)
    if f.isSome:
      result.add f.get
