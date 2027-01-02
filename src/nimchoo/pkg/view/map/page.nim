## The page of the map: Leaflet (from a CDN, with the integrity hashes of the exact files, so a changed file is refused
## by the browser) and the scripts here.  The page is made of templates, each built in and kept in the cache's
## `system/templates/` (see cache/unpack.nim), where the author can change them: `map.html` (the page) and `map.css`
## (its look).  **The colours of what is drawn on the map are the theme's**, inside the style `map` (`map+route`;
## `mapColour`); the page is light in every theme, and its panels and text have their colours in the CSS.  The page
## fetches its data from its own address, and says what it could not load.

import std/[json, options, sequtils, strutils]
import ../../../core/[line, theme]
import ../../library/templating/templating
import ../../resource/cache/unpack
import ../../resource/web/[libraries, pages, parts]
import ../../registry/subject/subjects
import ./lines

{.push raises: [].}

const pageTemplate* = staticRead("page.html")
const templateBundle* = Bundle(name: "templates/map.html", data: pageTemplate)
const cssBundle* = Bundle(name: "templates/map.css", data: staticRead("page.css"))
const mapScript* = [
  partsScript,
  staticRead("places.js"),
  staticRead("lines.js"),
  staticRead("state.js"),
  staticRead("plots.js"),
  staticRead("player.js"),
  staticRead("map.js"),
].join("\n")
  ## what the page runs (`{{{script}}}`), which is the program's: not a file to edit
const pageColours* = ["route", "route+ctxt", "focus", "start", "finish"]
  ## the styles of what is drawn, inside `map`: the routes, and where they are not what is picked out; the place
  ## compared at; and the gates

func mapColour*(theme: Theme, style: string): string =
  ## The colour of a style of the map, "start".
  theme.drawnColour("map", style)

func pageData*(
    picks: seq[Pick],
    colours: seq[string] = @[],
    values: seq[MapValue] = @[],
    look: seq[(string, string)] = @[],
    selection = "",
    tiles = "",
): JsonNode =
  ## What the script of the page is given (`page` in it): `things`, the activities to tick, each with its colour (those
  ## past the end of `colours` have none); `values`, those that can be plotted; `look`,
  ## the colours of what is drawn (`pageColours`); `selection`, the mark of what is selected; `tiles`, the address of
  ## the background; `finest`, the finest step of the values; and `data`, the names that its data are asked for by.
  var things, plotted = newJArray()
  let colourOf = newJObject()
  for (name, colour) in look:
    colourOf[name] = %colour
  for k, p in picks:
    let thing = %*{"id": p.id, "name": p.short.get(p.name), "label": p.label}
    if k < colours.len:
      thing["colour"] = %colours[k]
    things.add thing
  for l in values:
    plotted.add %*{
      "name": l.name,
      "title": l.title,
      "summary": l.summary.text,
      "unit": l.unit,
      "shown": l.shown,
      "fromPlace": l.fromPlace,
    }
  %*{
    "things": things,
    "values": plotted,
    "look": colourOf,
    "selection": selection,
    "tiles": tiles,
    "finest": finestKm,
    "data": {
      "path": pathName,
      "places": placesName,
      "selection": selectionName,
      "time": timeName,
    },
  }

proc renderPage*(
    source: string, libs: seq[(string, string)], css: string, page: JsonNode
): string {.raises: [TemplateError].} =
  ## The page from a template text, the libraries, the css, and what its script is given (`pageData`).  Pure.
  render(
    source,
    context(
      libs &
        @[
          ("title", "Map of " & mappedSubject),
          ("panels", panelsCss),
          ("css", css),
          ("page", scriptJson($page)),
          ("script", mapScript),
        ]
    ),
  )

proc pageHtml*(
    lines: seq[MapValue], picks: seq[Pick], theme = Theme(), selection = ""
): string {.raises: [TemplateError].} =
  ## The page of the activities selected (`picks`), coloured in their order (`rankColours`), with the values that can be
  ## plotted, from the templates and the libraries in use (the author's if they have put their own in the cache's
  ## `system/` part).  `selection` is the mark of what is selected, which the page sees change
  ## (`command.selectionMark`).
  let libs = libraries()
  var css: string
  try:
    css = render(resolve(cssBundle).data, context(libs))
  except TemplateError as e:
    raiseTemplate("map.css: " & e.msg)
  let tiles = libs.filterIt(it[0] == "tiles")
  if tiles.len == 0:
    raiseTemplate("libraries.cdn has no tiles")
  renderPage(
    resolve(templateBundle).data,
    libs,
    css,
    pageData(
      picks,
      rankColours(theme, "map", picks.len, theme.mapColour("route")),
      lines,
      pageColours.mapIt((it, theme.mapColour(it))),
      selection,
      tiles[0][1],
    ),
  )
