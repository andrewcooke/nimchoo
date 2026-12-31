## The page of the map: Leaflet (from a CDN, with the integrity hashes of the exact files, so a changed file is refused
## by the browser) and the scripts here.  The page is made of templates, each built in and kept in the cache's
## `system/templates/` (see cache/unpack.nim), where the author can change them: `map.html` (the page),
## `map.css` (its look) and `map-style.json` (the widths and opacities of what is drawn).  **The colours of what is
## drawn are the theme's**, inside the style `map` (`map+route`; `mapColour`); the page is light in every theme, and its
## panels and text have their colours in the CSS.  The page fetches its data from its own address, and says what it
## could not load.

import std/[json, options, sequtils, strutils]
import ../../../core/[line, theme]
import ../../library/templating/templating
import ../../resource/cache/unpack
import ../../resource/web/[libraries, pages]
import ../../registry/subject/subjects
import ./lines

{.push raises: [].}

const pageTemplate* = staticRead("page.html")
const templateBundle* = Bundle(name: "templates/map.html", data: pageTemplate)
const cssBundle* = Bundle(name: "templates/map.css", data: staticRead("page.css"))
const mapScript* = [
  fetchFrameJs,
  controlsJs,
  staticRead("places.js"),
  staticRead("lines.js"),
  staticRead("state.js"),
  staticRead("plots.js"),
  staticRead("map.js"),
].join("\n")
  ## what the page runs (`{{{script}}}`), which is the program's: not a file to edit
const pageText* = "#222222"
  ## the text of the page (page.css), for a colour that the theme does not give
const styleBundle* =
  Bundle(name: "templates/map-style.json", data: staticRead("page-style.json"))
  ## the widths and opacities of what is drawn

const
  styleKeys = [
    "smooth_rounds", "route_weight", "picked_weight", "opacity", "others_opacity",
    "gate_weight",
  ] ## what `map-style.json` must have, which the page reads
  pageColours* = ["route", "route+ctxt", "focus", "start", "finish"]
    ## the styles of what is drawn, inside `map`: the routes, and where they are not what is picked out; the place
    ## compared at; and the gates

proc drawnStyle(): JsonNode {.raises: [TemplateError].} =
  ## `map-style.json`, as JSON (its comments taken out); a TemplateError says what is wrong with it.
  const name = "map-style.json"
  var text: string
  try:
    text = render(resolve(styleBundle).data, context(newSeq[(string, Value)]()))
  except TemplateError as e:
    raiseTemplate(name & ": " & e.msg)
  try:
    result = parseJson(text)
  except JsonParsingError, ValueError, IOError, OSError:
    raiseTemplate(name & " is not valid JSON: " & getCurrentExceptionMsg())
  if result.kind != JObject:
    raiseTemplate(name & " is not a JSON object")
  for key in styleKeys:
    if result{key}.isNil:
      raiseTemplate(name & " has no " & key)

func hexOf(look: Look): string =
  ## The colour of text, `#rrggbb`; the page's own if the theme gives none that is exact (the terminal's own, or one of
  ## its palette).
  if look.fg.kind != ckRgb:
    return pageText
  "#" & toHex(int(look.fg.r), 2) & toHex(int(look.fg.g), 2) & toHex(int(look.fg.b), 2)

func mapColour*(theme: Theme, style: string): string =
  ## The colour of a style of the map, "start": what the theme gives inside `map` (`map+start`, or `start` if there is
  ## no such rule).
  hexOf(theme.lookOf((@["map"] & style.split('+')).mapIt(anyStyle(it))))

func rankColours*(theme: Theme, n: int): seq[string] =
  ## The colours of `n` things in their order, `#rrggbb`, along the scale `rank` of the theme, inside `map`; with no
  ## such scale, all that of a route.
  if theme.rules.allIt("rank" notin it.names):
    return newSeqWith(n, theme.mapColour("route"))
  for k in 0 ..< n:
    result.add hexOf(
      theme.lookOf(@[anyStyle("map")] & shaded("rank", k / max(1, n - 1)))
    )

func pageData*(
    picks: seq[Pick],
    colours: seq[string] = @[],
    values: seq[MapLine] = @[],
    style = newJObject(),
    look: seq[(string, string)] = @[],
    selection = "",
    tiles = "",
): JsonNode =
  ## What the script of the page is given (`page` in it): `things`, the activities to tick, each with its colour (those
  ## past the end of `colours` have none); `values`, those that can be plotted; `style` (`map-style.json`) and `look`,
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
    "style": style,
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
    source: string, libs: seq[(string, Value)], css: string, page: JsonNode
): string {.raises: [TemplateError].} =
  ## The page from a template text, the libraries, the css, and what its script is given (`pageData`).  Pure.
  render(
    source,
    context(
      libs &
        @[
          ("title", text("Map of " & mappedSubject)),
          ("css", text(css)),
          ("controls-css", text(controlsCss)),
          ("page", text(scriptJson($page))),
          ("script", text(mapScript)),
        ]
    ),
  )

proc pageHtml*(
    lines: seq[MapLine], picks: seq[Pick], theme = Theme(), selection = ""
): string {.raises: [TemplateError].} =
  ## The page of the activities selected (`picks`), coloured in their order (`rankColours`), with the values that can be
  ## plotted, from the templates and the libraries in use (the author's if they have put their own in the cache's
  ## `system/` part).  `selection` is the mark of what is selected, which the page sees change
  ## (`command.selectionMark`).
  var css: string
  try:
    css = render(resolve(cssBundle).data, context(libraryValues()))
  except TemplateError as e:
    raiseTemplate("map.css: " & e.msg)
  let tiles = libraries().filterIt(it[0] == "tiles")
  if tiles.len == 0:
    raiseTemplate("libraries.cdn has no tiles")
  renderPage(
    resolve(templateBundle).data,
    libraryValues(),
    css,
    pageData(
      picks,
      rankColours(theme, picks.len),
      lines,
      drawnStyle(),
      pageColours.mapIt((it, theme.mapColour(it))),
      selection,
      tiles[0][1],
    ),
  )
