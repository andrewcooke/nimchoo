## The frames of a map: what the packages that manage a subject contribute for the map to draw.  The map is a view; a
## frame is a layer of data (a GeoJSON file) about a subject, made by the package that knows the subject, so the map
## needs nothing of the packages above it.  This is an extension point of this package (`mapFramePoint`).
##
## A frame says which subject it is a frame of, its name, what it is, whether a map of that subject shows it unless
## told otherwise, which tables it reads (what it depends on, for a reader and for a cache if one is ever wanted; a
## test checks that the declaration holds every table the frame reads), how to make it (the GeoJSON of the whole file,
## with the notes it has for the user), how it looks (a template of its own, which the user can edit: `style`) and, if
## it needs more than the map's generic drawing, how it is drawn (`script`).  A frame that fails raises `StoreError`
## with what to say.
##
## **A drawing** is a script template holding one JavaScript function, `(features, ctx) => { ... }`, called by the page
## once, with the features of its data (which the page fetches from its own address with `?frame=NAME`).  `ctx` has
## `map` and `L` (Leaflet), `name` (the frame's), `style` (its own, filled in), `common` (`map-style.json`), `helpers`
## (`popup`, in place of Leaflet's `bindPopup`, `text`, `counted`, `smoothPath`, `simplifyPath`, `metresPerDegree`,
## `metresPerPixel`, `rgb`, `mix`: see `page.html`) and `add(layer, z)`.  **Every layer of the frame goes through
## `add`**, never onto the map directly: the page puts them on the map, and takes them off when others of the things
## are ticked, in order of `z` (climbs 10, routes 20, gates 40; the generic drawing 50).  It returns `{ bounds, rank,
## caption, update, pick }`, each optional: the view is fitted to the `bounds` of the frames with the lowest `rank`
## that have any (routes 1, the others 2); `caption` says what is drawn; `update` is called when the frame is drawn and
## on every zoom, with whether the page draws the parts of the routes on some climbs and segments (`lines.Place`: the
## routes are then faint), and when that changes; `pick` with the thing to pick out from the others (null: none), as
## the mouse is over it in the list.  **Without a script** the frame is drawn from its style alone: lines, polygons and
## points in `color`, `weight`, `opacity`, `fill_opacity` and `radius` (points), with every property in a popup.

import std/options
import ../../../core/[errors, extension, line]
import ../../resource/cache/unpack
import ../../spine/user/session

{.push raises: [].}

type
  FrameData* = object ## What a frame made.
    geojson*: string ## a GeoJSON FeatureCollection, the whole file
    warnings*: seq[Line]
      ## said to the user, a line each ("3 activities have no climbs worked out")

  MakeFrame* =
    proc(st: Session, things: seq[int64]): FrameData {.nimcall, raises: [StoreError].}
    ## Make the frame of these things of the subject (their numbers: the user's selection, which the map finds) from the
    ## data as they are now, in a transaction that only reads.

  MapColour* = tuple[key, style: string]
    ## a key of the style, and the style of the theme it is the colour of, inside `map`: ("color", "climb") is what
    ## `map+climb` gives

  MapFrame* = object
    subject*: string ## the subject it is a frame of ("activities")
    name*: string
      ## what the user types after `--frames` ("routes"); unique within the subject
    summary*: Line ## one line, markup (`~"..."`)
    shown*: bool
      ## drawn on the page, and written with `--file` when `--frames` is not given; else only a file
    tables*: seq[string]
      ## the tables it reads, whose work (`upkeep/tasks`) is brought up to date first
    make*: MakeFrame
    style*: Bundle
      ## how it looks: JSON with the groups the page reads, built in and kept in the cache's `system/templates/`, where
      ## the user can change it: widths, opacities, sizes
    styleKeys*: seq[string]
      ## the keys that the style must have, which the drawing reads ("weight")
    colours*: seq[MapColour]
      ## the colours its drawing reads, added to its style from the theme
    script*: Option[Bundle]
      ## how it is drawn: a JavaScript function (see above), built in and kept in the cache's `system/templates/`, where
      ## the user can change it; none: the generic drawing

const mapFramePoint* = extensionPoint(MapFrame, "map/frames")
  ## The frames the packages that manage a subject offer the map.
