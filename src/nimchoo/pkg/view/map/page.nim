## The web page that shows the map: Leaflet (from a CDN, with the integrity hashes of the exact files, so a changed
## file is refused by the browser) drawing the frames of a GeoJSON file each that the server gives it.  The page is
## made of templates, each built in and kept in the cache's `system/templates/` (see cache/unpack.nim), where the
## author can change them: `map.html` (the page and its script, which knows no frame), `map.css` (the look of the
## page), `map-style.json` (what is common to all: the corner cutting) and, **for each frame, a style and perhaps a
## drawing that its provider ships** (`activities-map-routes.json`: widths, opacities ...; `activities-map-routes.js`:
## how they are drawn; see `frames.nim`).  **The colours of what is drawn are the theme's**, inside the style `map`
## (`map+climb`; `mapColours`), as the frames declare them; the page is light in every theme, and its panels and text
## have their colours in the CSS.  The CSS and the styles are read first, then put into the page with the drawings of
## the frames drawn, which also gets the title, the list of the frames (each with its file, its style and the name of
## its drawing) and the libraries (serve/libraries.nim).  The page fetches each file, and if one cannot be read or
## drawn it says so and draws the rest.

import std/[json, options, sequtils, strformat, strutils]
import ../../../core/[line, theme]
import ../../library/templating/templating
import ../../resource/cache/unpack
import ../../resource/web/[libraries, pages]
import ../../registry/subject/[subjects, views]
import ./[frames, lines]

{.push raises: [].}

const pageTemplate* = staticRead("page.html")
const templateBundle* = Bundle(name: "templates/map.html", data: pageTemplate)
const cssBundle* = Bundle(name: "templates/map.css", data: staticRead("page.css"))
const placesJs = staticRead("places.js") ## the places along the paths (`{{{places}}}`)
const plotsJs = staticRead("plots.js") ## the plots under the map (`{{{plots}}}`)
const
  pageText* = "#222222"
    ## the text of the page (page.css), for a colour that the theme does not give
  scaleSteps = 11 ## how many colours stand for a scale of the theme
const styleBundle* =
  Bundle(name: "templates/map-style.json", data: staticRead("page-style.json"))
  ## what is common to all the frames

func nameOf(b: Bundle): string =
  ## "activities-map-routes.json": what the user sees in `system/templates/`.
  b.name.rsplit('/', maxsplit = 1)[^1]

proc parsed(bundle: Bundle): JsonNode {.raises: [TemplateError].} =
  ## A style template, as JSON (an object; its comments taken out); a TemplateError that says what is wrong otherwise.
  var text: string
  try:
    text = render(resolve(bundle).data, context(newSeq[(string, Value)]()))
  except TemplateError as e:
    raiseTemplate(bundle.nameOf & ": " & e.msg)
  try:
    result = parseJson(text)
  except JsonParsingError, ValueError, IOError, OSError:
    raiseTemplate(bundle.nameOf & " is not valid JSON: " & getCurrentExceptionMsg())
  if result.kind != JObject:
    raiseTemplate(bundle.nameOf & " is not a JSON object")

type PageFrame* = object ## A frame as the page gets it.
  name*: string
    ## "routes": the page fetches its data from its own address with `?frame=routes`
  summary*: string ## what it is, beside its box in the list of frames
  swatches*: seq[string] ## the colours it is drawn in, shown there
  shown*: bool ## ticked when the page opens
  style*: JsonNode ## its style, filled in
  drawer*: string
    ## the name of its drawing ("activities-map-routes"); "": the generic one

func stemOf(b: Bundle): string =
  ## "activities-map-routes": a drawing's name, from its file's.
  b.nameOf.rsplit('.', maxsplit = 1)[0]

const
  commonKeys =
    ["smooth_rounds", "part_weight", "part_opacity", "others_opacity", "gate_weight"]
  pageColours* = ["focus", "route", "start", "finish"]
    ## the styles of what the page itself draws, inside `map`: the place compared at, and the parts of the routes on the
    ## climbs and segments, with their gates

proc commonStyle(): JsonNode {.raises: [TemplateError].} =
  ## `map-style.json`; it must have each of `commonKeys`.
  result = parsed(styleBundle)
  for key in commonKeys:
    if result{key}.isNil:
      raiseTemplate("map-style.json has no " & key)

func hexOf(look: Look): string =
  ## The colour of text, `#rrggbb`; the page's own if the theme gives none that is exact (the terminal's own, or one of
  ## its palette).
  if look.fg.kind != ckRgb:
    return pageText
  "#" & toHex(int(look.fg.r), 2) & toHex(int(look.fg.g), 2) & toHex(int(look.fg.b), 2)

func mapColours*(theme: Theme, style: string): seq[string] =
  ## The colour of a style of the map, "climb": what the theme gives inside `map` (`map+climb`, or `climb` if there is
  ## no such rule); of a scale, "heat+$", as many as `scaleSteps` along it.
  let names = @["map"] & style.split('+')
  let numbers =
    if "$" in names:
      (0 ..< scaleSteps).mapIt(formatFloat(it / (scaleSteps - 1), ffDecimal, 2))
    else:
      @[""]
  for n in numbers:
    result.add hexOf(theme.lookOf(names.mapIt(anyStyle(if it == "$": n else: it))))

proc frameStyle*(f: MapFrame, theme = Theme()): JsonNode {.raises: [TemplateError].} =
  ## The style of a frame, with every key its drawing reads (`styleKeys`; a TemplateError that says which file
  ## otherwise) and its colours in the theme.
  result = parsed(f.style)
  for key in f.styleKeys:
    if result{key}.isNil:
      raiseTemplate(fmt"{f.style.nameOf} has no {key}")
  for (key, style) in f.colours:
    let made = theme.mapColours(style)
    result[key] = (if made.len == 1: %made[0] else: %made)

proc drawerText*(b: Bundle): string {.raises: [TemplateError].} =
  ## The drawing of a frame, as the page will hold it (from the cache's copy, which the author may have changed).  It
  ## goes into the page's script, so a closing script tag in it would end the script there: that is a TemplateError that
  ## names the file.
  result = resolve(b).data
  if "</script" in result.toLowerAscii:
    raiseTemplate(fmt"{b.nameOf} has a closing script tag in it")

func rankColours*(theme: Theme, n: int): seq[string] =
  ## The colours of `n` things in their order, `#rrggbb`, along the scale `rank` of the theme, inside `map`; with no
  ## such scale, all that of a route.
  if theme.rules.allIt("rank" notin it.names):
    return newSeqWith(n, theme.mapColours("route")[0])
  for k in 0 ..< n:
    result.add hexOf(
      theme.lookOf(@[anyStyle("map")] & shaded("rank", k / max(1, n - 1)))
    )

proc renderPage*(
    source: string,
    libs: seq[(string, Value)],
    frames: seq[PageFrame],
    name: string,
    css = "",
    common = "{}",
    drawers: seq[(string, string)] = @[],
    scripts = "",
    picks: seq[Pick] = @[],
    colours: seq[string] = @[],
    lines: seq[MapLine] = @[],
    look: seq[(string, string)] = @[],
): string {.raises: [TemplateError].} =
  ## The page of the subject `name` from a template text, the libraries, the frames, the css, the common style and the
  ## drawings (each a name and the text of its function; already checked), the things to tick and their colours, and
  ## those of what the page draws (`pageColours`).  Pure.
  var list = newJArray()
  for f in frames:
    list.add %*{
      "name": f.name,
      "summary": f.summary,
      "swatches": f.swatches,
      "shown": f.shown,
      "style": f.style,
      "drawer": f.drawer,
    }
  var values = newJArray()
  for l in lines:
    values.add %*{
      "name": l.name,
      "title": l.title,
      "summary": l.summary.text,
      "unit": l.unit,
      "shown": l.shown,
      "fromPlace": l.fromPlace,
    }
  var code = ""
  for (name, js) in drawers:
    code.add "  drawers[" & escapeJson(name) & "] = (\n" & js.strip & "\n  );\n"
  render(
    source,
    context(
      libs &
        @[
          ("title", text("Map of " & name)),
          ("frames", text(scriptJson($list))),
          ("css", text(css)),
          ("style", text(scriptJson(common))),
          ("drawers", text(code)),
          ("scripts", text(scripts)),
          ("fetch-frame", text(fetchFrameJs)),
          ("controls", text(controlsJs)),
          ("controls-css", text(controlsCss)),
          ("subject", text(scriptJson($(%name)))),
          ("picks", text(scriptJson(picksJson(picks)))),
          ("lines", text(scriptJson($values))),
          ("places", text(placesJs)),
          ("plots", text(plotsJs)),
          ("colours", text($(%colours))),
          ("look", text(scriptJson($(%look.mapIt((it[0], %it[1])))))),
        ]
    ),
  )

proc pageHtml*(
    listed: seq[MapFrame],
    lines: seq[MapLine],
    picks: seq[Pick],
    name: string,
    theme = Theme(),
): string {.raises: [TemplateError].} =
  ## The page of the subject called `name`: every frame of it (`listed`, those that are `shown` ticked), and the things
  ## of its selection to tick (`picks`; none, no list of them), coloured in their order (`rankColours`), from the
  ## templates, the styles and drawings of the frames and the libraries in use (the author's if they have put their own
  ## in the cache's `system/` part).  The page fetches the data of each frame it shows from its own address.
  var css: string
  try:
    css = render(resolve(cssBundle).data, context(libraryValues()))
  except TemplateError as e:
    raiseTemplate("map.css: " & e.msg)
  var frames: seq[PageFrame]
  var drawers: seq[(string, string)]
  var wanted: seq[string] # the libraries the drawings use, each once
  for f in listed:
    for l in f.libraries:
      if l notin wanted:
        wanted.add l
  let known = libraries()
  var scripts = ""
  for l in wanted:
    let url = known.filterIt(it[0] == l)
    let hash = known.filterIt(it[0] == l & "-hash")
    if url.len == 0 or hash.len == 0:
      raiseTemplate(
        fmt"libraries.cdn has no {l} (or no {l}-hash), which a frame's drawing uses"
      )
    scripts.add "<script src=\"" & htmlEscape(url[0][1]) & "\" integrity=\"" &
      htmlEscape(hash[0][1]) & "\" crossorigin=\"\"></script>\n"
  for f in listed:
    var drawer = ""
    if f.script.isSome:
      drawer = f.script.get.stemOf
      if drawers.allIt(it[0] != drawer):
        drawers.add (drawer, drawerText(f.script.get))
    var swatches: seq[string]
    for (_, style) in f.colours:
      if "ctxt" notin style.split('+'):
        # (what it is when it is itself)
        let made = theme.mapColours(style)
        swatches.add deduplicate(@[made[0], made[^1]])
    frames.add PageFrame(
      name: f.name,
      summary: f.summary.text,
      shown: f.shown, # (at first: the browser remembers what is ticked)
      style: frameStyle(f, theme),
      swatches: swatches,
      drawer: drawer,
    )
  renderPage(
    resolve(templateBundle).data,
    libraryValues(),
    frames,
    name,
    css,
    $commonStyle(),
    drawers,
    scripts,
    picks,
    rankColours(theme, picks.len),
    lines,
    pageColours.mapIt((it, theme.mapColours(it)[0])),
  )
