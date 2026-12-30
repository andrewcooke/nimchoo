import std/[json, options, os, sequtils, strutils, tables, unittest]
import nimchoo/core/[extension, theme]
import nimchoo/pkg/library/templating/templating
import nimchoo/pkg/library/ui/style
import nimchoo/pkg/resource/cache/[cache, unpack]
import nimchoo/pkg/resource/web/[libraries, pages]
import nimchoo/pkg/registry/subject/subjects
import nimchoo/pkg/view/map/[frames, lines, page]
from nimchoo/registry import extensions
import ../../support/env

let libs = parseLibraries(librariesBundle.data).toTable

proc real(name: string): MapFrame =
  ## A frame of the program, with the style and drawing its provider ships.
  extensions.get(mapFramePoint).filterIt(it.subject == "activities" and it.name == name)[
    0
  ]

proc pageHtml(name: string, picks: seq[Pick] = @[]): string =
  ## The page of the activities, with the routes ticked and the heat not.
  var heat = real("heat")
  heat.shown = false
  var routes = real("routes")
  routes.shown = true
  pageHtml(@[routes, heat], @[], picks, name)

suite "map page: the text":
  test "it loads Leaflet with the integrity hashes, and the data from the server":
    let h = pageHtml("Map")
    check h.startsWith("<!DOCTYPE html>")
    check h.contains("https://unpkg.com/leaflet@1.9.4/dist/leaflet.js")
    check h.contains("https://unpkg.com/leaflet@1.9.4/dist/leaflet.css")
    check h.contains("integrity=\"" & libs["leaflet-js-hash"] & "\"")
    check h.contains("integrity=\"" & libs["leaflet-css-hash"] & "\"")
    check h.contains("\"name\":\"routes\"") # the frames, in the list the page fetches
    check h.contains(fetchFrameJs) and h.contains(controlsJs)
    check h.contains("https://tile.openstreetmap.org/{z}/{x}/{y}.png")
    check h.contains("OpenStreetMap") # (the attribution the tile policy asks for)
  test "the hashes are the ones of the files that were checked":
    check libs["leaflet-js-hash"] ==
      "sha256-20nQCchB9co0qIjJZRGuk2/Z9VM+kNiyxNV1lvTlZBo="
    check libs["leaflet-css-hash"] ==
      "sha256-p4NxAoJBhIIN+hmNHrzRCf9tD/miZyoHS5obTRR9BMY="
  test "the look comes from the css and the style templates, each with its own colours":
    let h = pageHtml("t")
    check h.contains("#map .leaflet-tile-pane { filter: ") # the css, in the page
    check h.contains("color: #222222;") # (the text, in map.css)
    check h.contains("\"style\":{\"weight\":3,") # (the routes', under the frame's name)
    check h.contains("\"picked_weight\":5") and h.contains("\"smooth_rounds\":2")
    check h.contains("const common = {") and h.contains("const frames = [")
      # the page reads them
    check h.contains("drawers[\"activities-map-routes\"] = (") and
      h.contains("=== 'route'") # the routes' drawing, in the page
    check not h.contains("{{!") # (comments are gone)
  test "what is drawn has the theme's colours, inside `map`: those of a frame are in its style, and shown beside its box":
    let theme = parseTheme(
      "route fg=#111111\nmap+route fg=#222233\nstart fg=#334455\nfinish fg=red\nmap+heat+$ fg=scale(#000000, #ffffff)"
    )
    check theme.mapColours("route") == @["#222233"]
    check theme.mapColours("start") == @["#334455"] # (as it is elsewhere)
    check theme.mapColours("finish") ==
      @[pageText] # (what red is, only the terminal knows)
    check theme.mapColours("route+cursor") == @["#222233"]
    let heat = theme.mapColours("heat+$")
    check heat.len == 11 and heat[0] == "#000000" and heat[^1] == "#FFFFFF"
    check frameStyle(real("routes"), theme)["color"].getStr == "#222233"
    check frameStyle(real("heat"), theme)["scale"].len == 11
    let h = pageHtml(@[real("routes"), real("heat")], @[], @[], "t", theme)
    check h.contains("\"swatches\":[\"#222233\"]") and
      h.contains("\"swatches\":[\"#000000\",\"#FFFFFF\"]")
  test "the built-in themes give a colour, for the map, to all that is drawn on it":
    var styles = @["focus"]
    for f in extensions.get(mapFramePoint):
      styles.add f.colours.mapIt(it.style)
    for t in builtInThemes:
      let theme = parseTheme(t.text)
      for style in styles.deduplicate:
        checkpoint t.name & ": map+" & style
        check theme.rules.anyIt(it.selector == "map+" & style)
  test "no placeholder is left":
    let h = pageHtml("t")
    check "{{" notin h and "}}}" notin h # (every tag was filled in)
  test "the title is text, not markup":
    let h = pageHtml("<script>alert(1)</script> & \"x\"")
    check not h.contains("<script>alert")
    check h.contains("&lt;script&gt;alert(1)&lt;/script&gt; &amp; &quot;x&quot;")
  test "every frame of the subject is listed, the ticked ones marked; the page fetches the data of a frame from its own address":
    let h = pageHtml("t")
    check h.contains("\"name\":\"routes\"") and h.contains("\"name\":\"heat\"")
    check h.contains("\"shown\":true") and h.contains("\"shown\":false")
    check h.contains("new URLSearchParams({ frame: name })")
    check h.contains("localStorage") # (the browser remembers which are ticked)
  test "the things of the selection are listed, to tick; the title says the subject":
    let h = pageHtml("climbs", @[Pick(id: 12, name: "Cerro </script>", facts: "4C")])
    check h.contains("\"id\":12") and h.contains("\"name\":\"Cerro \\u003c/script>\"") and
      h.contains("\"label\":\"Cerro \\u003c/script> (4C)\"")
    check h.contains("<title>Map of climbs</title>") and
      h.contains("const subject = \"climbs\"")
    check "{{" notin h and "Cerro </script>" notin h
  test "the things are coloured in their order, along the theme's scale `rank`; with no such scale, as a route":
    let theme = parseTheme("rank+$ fg=scale(#000000, #ffffff)")
    check rankColours(theme, 3) == @["#000000", "#808080", "#FFFFFF"]
    check rankColours(theme, 1) == @["#000000"]
    check rankColours(theme, 0).len == 0
    check rankColours(
      parseTheme("$ fg=scale(#000000, #ffffff)\nmap+route fg=#123456"), 2
    ) == @["#123456", "#123456"]
    check rankColours(parseTheme("rank+$ fg=#000000\nmap+rank+$ fg=#00ff00"), 1) ==
      @["#00FF00"]
    for t in builtInThemes:
      checkpoint t.name
      check rankColours(parseTheme(t.text), 5).deduplicate.len == 5
    let two = @[Pick(id: 1, name: "a"), Pick(id: 2, name: "b")]
    check pageHtml(@[real("routes")], @[], two, "activities", theme).contains(
      "const colours = [\"#000000\",\"#FFFFFF\"];"
    )
  test "the values that can be plotted are listed; a subject with none has no plots":
    let values = extensions.get(mapLinePoint).filterIt(it.kind == lnValue)
    let h = pageHtml(@[real("routes")], values, @[], "activities")
    check h.contains("const lines = [{\"name\":\"") and h.contains("\"unit\":\"bpm\"")
    check h.contains("function plots(") and h.contains("function pathsOf(") and
      h.contains("<div id=\"plots\"></div>")
    check "{{" notin h
    check pageHtml("climbs").contains("const lines = [];")
  test "it has a box for the keys, closed at first":
    check pageHtml("t").contains("<div id=\"keys\" hidden></div>")
  test "the libraries a frame's drawing uses are loaded, with their hashes (the heat: Leaflet.heat)":
    let h = pageHtml("t")
    check h.contains(
      "<script src=\"https://unpkg.com/leaflet.heat@0.2.0/dist/leaflet-heat.js\" integrity=\"" &
        libs["leaflet-heat-js-hash"] & "\""
    )

suite "map page: the template and the libraries are files":
  teardown:
    useTestCache()
  test "the built-in template is the one in the cache until the author changes it":
    let top = getTempDir() / "nch-test-map-page"
    removeDir top
    putEnv("NCH_CACHE", top)
    check pageHtml("t").startsWith("<!DOCTYPE html>")
    check readFile(systemDir(top) / "templates" / "map.html") == pageTemplate
    check readFile(systemDir(top) / "libraries.cdn") == librariesBundle.data
    writeFile(
      systemDir(top) / "templates" / "map.html",
      "<h1>{{title}}</h1> <a href=\"{{leaflet-js}}\">{{{frames}}}</a>\n",
    )
    check pageHtml("My <map>").startsWith(
      "<h1>Map of My &lt;map&gt;</h1> <a href=\"" & libs["leaflet-js"] &
        "\">[{\"name\":\"routes\",\"summary\":\""
    )
  test "other versions of the libraries: change the file":
    let top = getTempDir() / "nch-test-map-libs"
    removeDir top
    putEnv("NCH_CACHE", top)
    discard pageHtml("t")
    writeFile(
      systemDir(top) / "libraries.cdn",
      librariesBundle.data.replace("leaflet@1.9.4", "leaflet@9.9.9"),
    )
    let h = pageHtml("t")
    check h.contains("leaflet@9.9.9/dist/leaflet.js") and not h.contains(
      "leaflet@1.9.4"
    )
  test "a template with a mistake is an error that says where":
    let top = getTempDir() / "nch-test-map-bad"
    removeDir top
    putEnv("NCH_CACHE", top)
    discard pageHtml("t")
    writeFile(
      systemDir(top) / "templates" / "map.html", "line one\n{{nothing-like-this}}\n"
    )
    expect TemplateError:
      discard pageHtml("t")
    try:
      discard pageHtml("t")
    except TemplateError as e:
      check e.msg == "line 2: there is no value called 'nothing-like-this'"
  test "the pure form takes the template, the libraries, the frames, the css, the style and the drawings as they are":
    let page = renderPage(
      "{{title}}|{{{frames}}}|{{x}}|{{{css}}}|{{{style}}}|{{{drawers}}}",
      @[("x", text("1"))],
      @[
        PageFrame(name: "b", summary: "B", shown: true, style: %*{"k": 1}, drawer: "d"),
        PageFrame(name: "c", summary: "C", style: %*{}),
      ],
      "T",
      "a{}",
      "{\"k\":1}",
      @[("d", "(features, ctx) => ({})\n")],
    )
    check page ==
      "Map of T|[{\"name\":\"b\",\"summary\":\"B\",\"swatches\":[],\"shown\":true,\"style\":{\"k\":1},\"drawer\":\"d\"}," &
      "{\"name\":\"c\",\"summary\":\"C\",\"swatches\":[],\"shown\":false,\"style\":{},\"drawer\":\"\"}]|1|a{}|{\"k\":1}|" &
      "  drawers[\"d\"] = (\n(features, ctx) => ({})\n  );\n"
  test "a closing script tag or a comment in a style or a summary cannot end the script of the page":
    let page = renderPage(
      "<script>const s = {{{style}}}; const f = {{{frames}}};</script>",
      @[],
      @[PageFrame(name: "b", summary: "<!--<script>", style: %*{"k": "</script><i>"})],
      "T",
      "",
      "{\"k\":\"</script><b>\"}",
    )
    check page.count("</script") == 1 and "<!--" notin page
    check page.contains("\\u003c/script>\\u003cb>") and
      page.contains("\\u003c/script>\\u003ci>")

suite "map page: the css and the style are files too":
  teardown:
    useTestCache()
  test "the author's css and style are used as they are, and never overwritten":
    let top = getTempDir() / "nch-test-map-look"
    removeDir top
    putEnv("NCH_CACHE", top)
    discard pageHtml("t")
    check readFile(systemDir(top) / "templates" / "map.css") == cssBundle.data
    check readFile(systemDir(top) / "templates" / "map-style.json") == styleBundle.data
    check readFile(systemDir(top) / "templates" / "activities-map-routes.json").contains(
      "picked_weight"
    ) # (a style for each frame, shipped by its provider)
    writeFile(systemDir(top) / "templates" / "map.css", "body { color: #123456; }\n")
    writeFile(
      systemDir(top) / "templates" / "activities-map-routes.json",
      readFile(systemDir(top) / "templates" / "activities-map-routes.json").replace(
        "\"picked_weight\": 5", "\"picked_weight\": 9"
      ),
    )
    let h = pageHtml("t")
    check h.contains("body { color: #123456; }") and h.contains("\"picked_weight\":9") and
      not h.contains("height: 100%")
    check readFile(systemDir(top) / "templates" / "map.css") ==
      "body { color: #123456; }\n" # (still the author's)
  test "a style that is not JSON, or lacks something the page reads, is an error that says which file":
    let top = getTempDir() / "nch-test-map-badstyle"
    removeDir top
    putEnv("NCH_CACHE", top)
    discard pageHtml("t")
    let routes = systemDir(top) / "templates" / "activities-map-routes.json"
    let original = readFile(routes)
    writeFile(routes, "{ \"routes\": ")
    try:
      discard pageHtml("t")
      check false
    except TemplateError as e:
      check e.msg.startsWith("activities-map-routes.json is not valid JSON")
    writeFile(routes, "[1]")
    try:
      discard pageHtml("t")
      check false
    except TemplateError as e:
      check e.msg == "activities-map-routes.json is not a JSON object"
    writeFile(routes, "{ \"weight\": 3 }")
    try:
      discard pageHtml("t")
      check false
    except TemplateError as e:
      check e.msg == "activities-map-routes.json has no opacity"
    writeFile(routes, original)
    let common = systemDir(top) / "templates" / "map-style.json"
    writeFile(common, "{}")
    try:
      discard pageHtml("t")
      check false
    except TemplateError as e:
      check e.msg == "map-style.json has no smooth_rounds"
    writeFile(common, styleBundle.data)
    check pageHtml("t").len > 0
  test "a mistake in the css template says which file":
    let top = getTempDir() / "nch-test-map-badcss"
    removeDir top
    putEnv("NCH_CACHE", top)
    discard pageHtml("t")
    writeFile(systemDir(top) / "templates" / "map.css", "a {}\n{{nothing-like-this}}\n")
    try:
      discard pageHtml("t")
    except TemplateError as e:
      check e.msg == "map.css: line 2: there is no value called 'nothing-like-this'"

suite "map page: the drawings of the frames are files too":
  teardown:
    useTestCache()
  test "the author's drawing is used as it is, and a closing script tag in it is an error that says which file":
    let top = getTempDir() / "nch-test-map-drawing"
    removeDir top
    putEnv("NCH_CACHE", top)
    discard pageHtml("t")
    let js = systemDir(top) / "templates" / "activities-map-routes.js"
    check readFile(js).contains("=== 'route'") # (unpacked, as the provider ships it)
    writeFile(js, "// mine\n(features, ctx) => ({ caption: 'my routes' })\n")
    check pageHtml("t").contains("caption: 'my routes'")
    writeFile(js, "(features, ctx) => '</SCRIPT>'\n")
    try:
      discard pageHtml("t")
      check false
    except TemplateError as e:
      check e.msg == "activities-map-routes.js has a closing script tag in it"
  test "no drawing binds a popup of its own: on a page with plots a click is a place":
    for f in extensions.get(mapFramePoint):
      if f.script.isSome:
        checkpoint f.name
        check "bindPopup" notin f.script.get.data
  test "a drawing used by two frames is in the page once":
    let routes = real("routes")
    var again = routes
    again.name = "again"
    let h = pageHtml(@[routes, again], @[], @[], "t")
    check h.count("drawers[\"activities-map-routes\"] = (") == 1
    check h.contains("\"name\":\"again\"")
