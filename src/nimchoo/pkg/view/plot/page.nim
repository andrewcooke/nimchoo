## The web page that shows a plot: Observable Plot and d3 (from a CDN, with the integrity hashes of the exact files, so
## a changed file is refused by the browser) drawing the frames of a subject, each a CSV file that the server gives it,
## in a panel of its own.  The page is a template (`page.html`, built in and kept in the cache's `system/templates/` as
## `plot.html`, see cache/unpack.nim, where the author can change it) filled in with the title, the list of the frames
## (each with what it is, its unit, how it is drawn and whether it is ticked at first), the axis they share and, for
## frames of one activity, the things to tick (each with its number, start and label), and the libraries.  The plot has
## the whole window; what is ticked is in a panel over it, which folds (`web/controls.js`).  The page knows no frame: it
## draws lines or bars, by what each frame says.

import std/[json, options]
import ../../../core/line
import ../../library/templating/templating
import ../../resource/cache/unpack
import ../../resource/web/[libraries, pages]
import ../../registry/subject/subjects
import ./frames

{.push raises: [].}

const templateBundle* =
  Bundle(name: "templates/plot.html", data: staticRead("page.html"))

func markName(m: Mark): string =
  case m
  of mkLine: "line"
  of mkBar: "bar"
  of mkRule: "rule"

func axisName(a: Axis): string =
  case a
  of axDays: "days"
  of axActivity: "activity"

func stylesJson(styles: seq[RuleStyle]): JsonNode =
  result = newJArray()
  for s in styles:
    result.add %*{
      "series": s.series,
      "colour": s.colour,
      "band": s.band,
      "fadeToS": (if s.fadeToS.isSome: %s.fadeToS.get else: newJNull()),
      "alone": s.alone,
    }

func linesJson(lines: seq[LineStyle]): JsonNode =
  result = newJArray()
  for l in lines:
    result.add %*{"series": l.series, "opacity": l.opacity, "alone": l.alone}

proc renderPage*(
    source: string,
    libs: seq[(string, Value)],
    listed: seq[PlotFrame],
    axis: Axis,
    picks: seq[Pick],
    title: string,
): string {.raises: [TemplateError].} =
  ## The page from a template text, the libraries, the frames, their axis and the things to tick.  Pure.
  var list = newJArray()
  for f in listed:
    list.add %*{
      "name": f.name,
      "summary": f.summary.text,
      "shown": f.shown,
      "unit": f.unit,
      "mark": markName(f.mark),
      "along": f.axis == axActivity and f.along,
      "several": f.axis == axActivity and f.several,
      "styles": stylesJson(f.styles),
      "lines": linesJson(f.lines),
    }
  var things = newJArray()
  for p in picks:
    things.add %*{"id": p.id, "start": p.start, "label": p.label}
  render(
    source,
    context(
      libs &
        @[
          ("title", text(title)),
          ("frames", text(scriptJson($list))),
          ("axis", text(axisName(axis))),
          ("picks", text(scriptJson($things))),
          ("fetch-frame", text(fetchFrameJs)),
          ("controls", text(controlsJs)),
          ("controls-css", text(controlsCss)),
        ]
    ),
  )

proc pageHtml*(
    listed: seq[PlotFrame], axis: Axis, picks: seq[Pick], title: string
): string {.raises: [TemplateError].} =
  ## The page of a subject: every frame of it (`listed`, those that are `shown` ticked at first, all over `axis`) and
  ## the things to tick (`picks`, for frames of one activity), from the template and the libraries in use (the author's
  ## if they have put their own in the cache's `system/` part).
  renderPage(resolve(templateBundle).data, libraryValues(), listed, axis, picks, title)
