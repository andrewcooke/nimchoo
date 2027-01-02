## What the pages share, each of which puts it in its own: the script of the panels of boxes to tick, of the keys, of
## what is done when something has changed, and of the axes of a drawing; the look of the panels; and the colours of
## what is drawn, which are the theme's.

import std/[sequtils, strutils]
import ../../../core/[line, theme]
import ./pages

{.push raises: [].}

const
  partsScript* = [
    fetchFrameJs,
    staticRead("changes.js"),
    staticRead("controls.js"),
    staticRead("keys.js"),
    staticRead("axes.js"),
  ].join("\n") ## before the page's own script, in one with it
  panelsCss* = staticRead("panels.css") ## before the page's own css (`{{{panels}}}`)
  pageText* = "#222222"
    ## the text of a page (its css), for a colour that the theme does not give

func hexOf(look: Look): string =
  ## The colour of text, `#rrggbb`; the page's own if the theme gives none that is exact (the terminal's own, or one of
  ## its palette).
  if look.fg.kind != ckRgb:
    return pageText
  "#" & toHex(int(look.fg.r), 2) & toHex(int(look.fg.g), 2) & toHex(int(look.fg.b), 2)

func drawnColour*(theme: Theme, page, style: string): string =
  ## The colour of a style of what is drawn on the page, "start": what the theme gives inside the page's own
  ## (`map+start`, or `start` if there is no such rule).
  hexOf(theme.lookOf((@[page] & style.split('+')).mapIt(anyStyle(it))))

func rankColours*(theme: Theme, page: string, n: int, otherwise: string): seq[string] =
  ## The colours of `n` things in their order, `#rrggbb`, along the scale `rank` of the theme, inside the page's style;
  ## with no such scale, all `otherwise`.
  if theme.rules.allIt("rank" notin it.names):
    return newSeqWith(n, otherwise)
  for k in 0 ..< n:
    result.add hexOf(
      theme.lookOf(@[anyStyle(page)] & shaded("rank", k / max(1, n - 1)))
    )
