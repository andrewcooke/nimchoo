## The map: a view of a subject, drawn from the frames that the packages managing it contribute.
##
## `nch map [SUBJECT]` (with `--file`, `--frames FRAME...` says which files to make).  The map knows no subject and no
## kind of data: the point `map/frames` (`frames.nim`) takes the frames, each a GeoJSON file about a subject that its
## provider makes (`activities`: routes and heat; `climbs`: the climbs of the activities), with
## a style of its own and a drawing (a JavaScript function) that the provider ships, so a new subject or frame is a
## package that contributes, and nothing here changes, in Nim or in the page.  `subject/subjects` says which subjects
## there are.  A GeoJSON file for each frame goes in the cache (each feature says what it is, in `kind`, and nothing
## about how it looks: `map-activities-routes.geojson`) and the frame's drawing, in a page (Leaflet), decides the look.
## Everything is made again on every request: a map is a live view of the selection.  The page (`/map/activities`) lists
## the subject's frames, a box each: the ones ticked are fetched (`?frame=NAME`) and drawn, and the browser remembers
## which are ticked (at first: those marked as shown).  Beside them is a box for each thing of the selection, all ticked
## at first: with some ticked every frame is made again of those (`&things=12.15`).  The page is served on localhost
## (`web`; `--file` makes the files only, and prints their paths).
##
## The map is all of the page: the frames, the list and the plots are panels over it, each folded or opened by its
## title, and the view is fitted to what they leave.  At the bottom are two **plots**, each of a value chosen on the
## page along the distance of the things ticked, a line a thing in its colour in the list, if the subject has such
## values (`map/lines`, `lines.nim`; drawn by `plots.js`); those that nothing selected has are not offered.  `x` is
## along the time instead, stops included.  `?` lists the keys, and what the mouse does. `p` folds them, or opens them.
## With the mouse on a plot a disc on the map is where each thing is at that distance, or time, and at the right of
## each plot is how far apart the highest line and the lowest are.  The mouse on a thing in the list picks it out; one
## that is not ticked is drawn while it is there.  A click on a route compares them at a **place** (`places.js`): the
## lines are then drawn from where each passes it, one for each time, the way most go (a triangle), or the other (`r`);
## a click away from the routes is no place again.  Of the climbs and segments that are selected (`lnPlaces`), those
## that are there are marked on the plots, and with shift only the attempts on one of them are compared, the way it is
## ridden, all of it in sight: first the one that most of the things were on, and again, the next.  A click near where
## one starts or finishes is exactly there.  So on such a page nothing drawn on the map has a popup (`helpers.popup`).
##
## **The frames are for a kind of thing, the lists for each.**  Under the list of the things is one of the climbs and
## one of the segments that are selected and that the things were on, the most ridden first; one list is open at a
## time. What is not ticked in its list, or whose frame is not ticked, is not drawn, not marked on the plots and not
## found by a click.  While a frame of them is on (none is at first) the routes are faint (`map+route+ctxt`) but where
## they are on what is drawn, which has its gates (`map+start`, `map+finish`).  If nothing is left to draw (none of
## them is ticked) the routes are plain.  With the mouse on a name it is as if only that one were ticked, and its frame
## on; one whose attempts are compared (shift-click) is alone likewise.
##
## **The page is templates**, built in and unpacked to the cache's `system/templates/` where the author edits them
## (never overwritten once changed; delete a file to get the system standard): `map.html` (the page and its script,
## which knows no frame: it fetches each frame's file, calls the frame's drawing, fits the view and offers the drawings
## generic helpers), `map.css` (the look of the page), `map-style.json` (the corner cutting, `smooth_rounds`, and what
## the page itself draws) and, for each frame, a style and a drawing shipped by its provider
## (`activities-map-routes.json`, `activities-map-routes.js` ...; a frame with no drawing is drawn generically from its
## style: `frames.nim` has the contract).  The css has the colours of the page itself; those of what is drawn are the
## theme's (`page.mapColours`).  `geojson.nim` writes a file of features, for the providers.  Offers its page to the
## server (`web/pages`).

import ../../../core/[extension, manifest]
import ../../resource/web/request
import ../../registry/subject/subjects
import ./[command, frames, lines, params]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[contribute(webPagePoint, pageOf(command.commandName, mapSpec(), isWord))]

const package* = Package(
  depends: @[
    "args", "atomic", "cache", "db", "geo", "hashing", "ride", "subject", "templating",
    "ui", "upkeep", "user", "web",
  ],
  commands: @[
    CommandDecl(
      name: command.commandName,
      summary: "a subject (by default the selected activities) on a map",
      run: command.run,
      args: command.args,
      head: command.headOptions,
    )
  ],
  defines: @[
    pointDecl(
      mapFramePoint,
      ptkPresentation,
      summary =
        "the frames of a map, contributed by the packages that manage a subject: a GeoJSON file of the subject and its style",
    ),
    pointDecl(
      mapLinePoint,
      ptkPresentation,
      summary =
        "the values of a subject's things along their distance (an activity's heart rate), for the plots under its map",
    ),
  ],
  contributes: contributions,
)
