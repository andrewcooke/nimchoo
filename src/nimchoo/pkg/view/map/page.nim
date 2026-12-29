## The web page that shows the map: Leaflet (from a CDN, with the integrity hashes of the exact files, so a changed file
## is refused by the browser) drawing the frames of a GeoJSON file each that the server gives it.  The page is made of
## templates, each built in and kept in the cache's `system/templates/` (see cache/unpack.nim), where the author can
## change them: `map.html` (the page and its script, which knows no frame), `map.css` (the look of the page),
## `map-style.json` (what is common to all: the corner cutting) and, **for each frame, a style and perhaps a drawing
## that its provider ships** (`activities-map-routes.json`: colours, widths, offsets ...; `activities-map-routes.js`:
## how they are drawn; see `frames.nim`).  The CSS and the styles (each with its own colours) are read first, then put
## into the page with the drawings of the frames drawn, which also gets the title, the list of the frames (each with its
## file, its style and the name of its drawing) and the libraries (serve/libraries.nim).  The page fetches each file,
## and if one cannot be read or drawn it says so and draws the rest.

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
  shown*: bool ## ticked when the page opens
  style*: JsonNode ## its style, filled in
  drawer*: string
    ## the name of its drawing ("activities-map-routes"); "": the generic one

func stemOf(b: Bundle): string =
  ## "activities-map-routes": a drawing's name, from its file's.
  b.nameOf.rsplit('.', maxsplit = 1)[0]

proc commonStyle(): JsonNode {.raises: [TemplateError].} =
  ## `map-style.json`; it must have `smooth_rounds`.
  result = parsed(styleBundle)
  if result{"smooth_rounds"}.isNil:
    raiseTemplate("map-style.json has no smooth_rounds")

proc frameStyle*(f: MapFrame): JsonNode {.raises: [TemplateError].} =
  ## The style of a frame, with every key its drawing reads (`styleKeys`); a TemplateError that says which file
  ## otherwise.
  result = parsed(f.style)
  for key in f.styleKeys:
    if result{key}.isNil:
      raiseTemplate(fmt"{f.style.nameOf} has no {key}")

proc drawerText*(b: Bundle): string {.raises: [TemplateError].} =
  ## The drawing of a frame, as the page will hold it (from the cache's copy, which the author may have changed).  It
  ## goes into the page's script, so a closing script tag in it would end the script there: that is a TemplateError that
  ## names the file.
  result = resolve(b).data
  if "</script" in result.toLowerAscii:
    raiseTemplate(fmt"{b.nameOf} has a closing script tag in it")

func rankColours*(theme: Theme, n: int): seq[string] =
  ## The colours of `n` things in their order, `#rrggbb`, along the scale `rank` of the theme; none if it has not that
  ## scale in exact colours (the drawings then use their own).
  if theme.rules.allIt("rank" notin it.names):
    return
  for k in 0 ..< n:
    let c = theme.lookOf(shaded("rank", k / max(1, n - 1))).fg
    if c.kind != ckRgb:
      return @[]
    result.add "#" & toHex(int(c.r), 2) & toHex(int(c.g), 2) & toHex(int(c.b), 2)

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
): string {.raises: [TemplateError].} =
  ## The page of the subject `name` from a template text, the libraries, the frames, the css, the common style and the
  ## drawings (each a name and the text of its function; already checked), the things to tick and their colours.  Pure.
  var list = newJArray()
  for f in frames:
    list.add %*{
      "name": f.name,
      "summary": f.summary,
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
    frames.add PageFrame(
      name: f.name,
      summary: f.summary.text,
      shown: f.shown, # (at first: the browser remembers what is ticked)
      style: frameStyle(f),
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
  )
