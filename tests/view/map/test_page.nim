import std/[json, os, sequtils, strutils, tables, unittest]
import nimchoo/core/[extension, theme]
import nimchoo/pkg/library/templating/templating
import nimchoo/pkg/library/ui/style
import nimchoo/pkg/resource/cache/[cache, unpack]
import nimchoo/pkg/resource/web/[libraries, pages]
import nimchoo/pkg/registry/subject/subjects
import nimchoo/pkg/view/map/[lines, page]
from nimchoo/registry import extensions
import ../../support/env

let libs = parseLibraries(librariesBundle.data).toTable

proc page(picks: seq[Pick] = @[]): string =
  pageHtml(@[], picks)

suite "map page: the text":
  test "it loads Leaflet with the integrity hashes, and the data from the server":
    let h = page()
    check h.startsWith("<!DOCTYPE html>")
    check h.contains("https://unpkg.com/leaflet@1.9.4/dist/leaflet.js")
    check h.contains("https://unpkg.com/leaflet@1.9.4/dist/leaflet.css")
    check h.contains("integrity=\"" & libs["leaflet-js-hash"] & "\"")
    check h.contains("integrity=\"" & libs["leaflet-css-hash"] & "\"")
    check h.contains(mapScript) and mapScript.contains(fetchFrameJs)
    check h.contains("https://tile.openstreetmap.org/{z}/{x}/{y}.png")
    check h.contains("OpenStreetMap") # (the attribution the tile policy asks for)
  test "the hashes are the ones of the files that were checked":
    check libs["leaflet-js-hash"] ==
      "sha256-20nQCchB9co0qIjJZRGuk2/Z9VM+kNiyxNV1lvTlZBo="
    check libs["leaflet-css-hash"] ==
      "sha256-p4NxAoJBhIIN+hmNHrzRCf9tD/miZyoHS5obTRR9BMY="
  test "the look comes from the css and the style":
    let h = page()
    check h.contains("#map .leaflet-tile-pane { filter: ") # the css, in the page
    check h.contains("color: #222222;") # (the text, in map.css)
    check h.contains("\"picked_weight\":5") and h.contains("\"smooth_rounds\":2")
    check not h.contains("{{!") # (comments are gone)
  test "what is drawn has the theme's colours, inside `map`":
    let theme = parseTheme(
      "route fg=#111111\nmap+route fg=#222233\nstart fg=#334455\nfinish fg=red"
    )
    check theme.mapColour("route") == "#222233"
    check theme.mapColour("start") == "#334455" # (as it is elsewhere)
    check theme.mapColour("finish") == pageText # (what red is, only the terminal knows)
    check theme.mapColour("route+ctxt") == "#222233"
    check pageHtml(@[], @[], theme).contains(
      "\"look\":{\"route\":\"#222233\",\"route+ctxt\":\"#222233\","
    )
  test "the built-in themes give a colour, for the map, to all that is drawn on it":
    for t in builtInThemes:
      let theme = parseTheme(t.text)
      for style in pageColours:
        checkpoint t.name & ": map+" & style
        check theme.rules.anyIt(it.selector == "map+" & style)
  test "no placeholder is left":
    let h = page()
    check "{{" notin h and "}}}" notin h # (every tag was filled in)
  test "the activities are listed, to tick; what they are called cannot end the script":
    let h = page(@[Pick(id: 12, name: "Cerro </script><!--", facts: "4C")])
    check h.contains("\"id\":12") and
      h.contains("\"name\":\"Cerro \\u003c/script>\\u003c!--\"")
    check h.contains("<title>Map of activities</title>")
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
    let h = pageHtml(@[], two, theme)
    check h.contains("\"colour\":\"#000000\"") and h.contains("\"colour\":\"#FFFFFF\"")
  test "the values that can be plotted are listed":
    let values = extensions.get(mapLinePoint).filterIt(it.kind == lnValue)
    let h = pageHtml(values, @[])
    check h.contains("\"values\":[{\"name\":\"") and h.contains("\"unit\":\"bpm\"")
    check h.contains("<div id=\"plots\"></div>")
    check "{{" notin h
  test "it has a box for the keys, closed at first":
    check page().contains("<div id=\"keys\" hidden></div>")
suite "map page: the template and the libraries are files":
  teardown:
    useTestCache()
  test "the built-in template is the one in the cache until the author changes it":
    let top = getTempDir() / "nch-test-map-page"
    removeDir top
    putEnv("NCH_CACHE", top)
    check page().startsWith("<!DOCTYPE html>")
    check readFile(systemDir(top) / "templates" / "map.html") == pageTemplate
    check readFile(systemDir(top) / "libraries.cdn") == librariesBundle.data
    writeFile(
      systemDir(top) / "templates" / "map.html",
      "<h1>{{title}}</h1> <a href=\"{{leaflet-js}}\">{{css}}</a>\n",
    )
    writeFile(systemDir(top) / "templates" / "map.css", "a{}")
    check page() ==
      "<h1>Map of activities</h1> <a href=\"" & libs["leaflet-js"] & "\">a{}</a>\n"
  test "other versions of the libraries: change the file":
    let top = getTempDir() / "nch-test-map-libs"
    removeDir top
    putEnv("NCH_CACHE", top)
    discard page()
    writeFile(
      systemDir(top) / "libraries.cdn",
      librariesBundle.data.replace("leaflet@1.9.4", "leaflet@9.9.9"),
    )
    let h = page()
    writeFile(systemDir(top) / "libraries.cdn", "leaflet-js = x\n")
    expect TemplateError: # (nor are there tiles)
      discard page()
    check h.contains("leaflet@9.9.9/dist/leaflet.js") and not h.contains(
      "leaflet@1.9.4"
    )
  test "a template with a mistake is an error that says where":
    let top = getTempDir() / "nch-test-map-bad"
    removeDir top
    putEnv("NCH_CACHE", top)
    discard page()
    writeFile(
      systemDir(top) / "templates" / "map.html", "line one\n{{nothing-like-this}}\n"
    )
    expect TemplateError:
      discard page()
    try:
      discard page()
    except TemplateError as e:
      check e.msg == "line 2: there is no value called 'nothing-like-this'"
  test "a closing script tag or a comment in what the script is given cannot end the script of the page":
    let made = renderPage(
      "<script>const page = {{{page}}};</script>|{{x}}|{{{css}}}",
      @[("x", text("1"))],
      "a{}",
      %*{"k": "</script><b><!--"},
    )
    check made.count("</script") == 1 and "<!--" notin made
    check made.contains("\\u003c/script>\\u003cb>") and made.endsWith("|1|a{}")

suite "map page: the css and the style are files too":
  teardown:
    useTestCache()
  test "the author's css and style are used as they are, and never overwritten":
    let top = getTempDir() / "nch-test-map-look"
    removeDir top
    putEnv("NCH_CACHE", top)
    discard page()
    check readFile(systemDir(top) / "templates" / "map.css") == cssBundle.data
    check readFile(systemDir(top) / "templates" / "map-style.json") == styleBundle.data
    writeFile(systemDir(top) / "templates" / "map.css", "body { color: #123456; }\n")
    writeFile(
      systemDir(top) / "templates" / "map-style.json",
      styleBundle.data.replace("\"picked_weight\": 5", "\"picked_weight\": 9"),
    )
    let h = page()
    check h.contains("body { color: #123456; }") and h.contains("\"picked_weight\":9") and
      not h.contains("height: 100%")
    check readFile(systemDir(top) / "templates" / "map.css") ==
      "body { color: #123456; }\n" # (still the author's)
  test "a style that is not JSON, or lacks something the page reads, is an error that says which file":
    let top = getTempDir() / "nch-test-map-badstyle"
    removeDir top
    putEnv("NCH_CACHE", top)
    discard page()
    let style = systemDir(top) / "templates" / "map-style.json"
    for (text, wrong) in [
      ("{ \"routes\": ", "map-style.json is not valid JSON"),
      ("[1]", "map-style.json is not a JSON object"),
      ("{}", "map-style.json has no smooth_rounds"),
      ("{ \"smooth_rounds\": 2 }", "map-style.json has no route_weight"),
      ("{{x", "map-style.json: "),
    ]:
      writeFile(style, text)
      checkpoint text
      try:
        discard page()
        check false
      except TemplateError as e:
        check e.msg.startsWith(wrong)
  test "a mistake in the css template says which file":
    let top = getTempDir() / "nch-test-map-badcss"
    removeDir top
    putEnv("NCH_CACHE", top)
    discard page()
    writeFile(systemDir(top) / "templates" / "map.css", "a {}\n{{nothing-like-this}}\n")
    try:
      discard page()
    except TemplateError as e:
      check e.msg == "map.css: line 2: there is no value called 'nothing-like-this'"
