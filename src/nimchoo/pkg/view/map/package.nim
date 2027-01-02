## The map: a view of the selected activities, with plots of their values along the way.
##
## `nch map` serves the page (`web`).  The map knows nothing of where its data come from: `lines.nim` says what it
## needs (`map/values`, the values along the distance; `map/rides`, the distance and the positions; `map/places`, the
## climbs and segments that are selected) and the packages that know them give it, so a new value to plot is a
## contribution, and nothing here changes.  The page (`/map`) lists the activities, all ticked at first, and fetches
## the data once (`?data=path`), but for the values it plots, which are asked for when they are chosen, for those
## ticked (`&things=12.15`).  Everything is made again from the data as they are whenever it is asked for.
##
## The map is all of the page: the lists and the plots are panels over it, each folded or opened by its title, and the
## view is fitted to what they leave (`z`, or the button under those of the zoom, fits it again).  At the bottom are
## two **plots**, each of a value chosen on the page along the distance of the activities ticked, a line each in its
## colour in the list (drawn by `plots.js`); those that nothing selected has are not offered.  `x` is along the time
## instead, stops included.  `?` lists the keys, and what the mouse does. `p` folds them, or opens them. With the
## mouse on a plot a disc on the map is where each is at that distance, or time, and at the right of each plot is how
## far apart the highest line and the lowest are.  The mouse on one in the list picks it out; one that is not ticked
## is drawn while it is there.  A click on a route compares them at a **place** (`places.js`): the lines are then
## drawn from where each passes it, one for each time, the way most go (a triangle), or the other (`r`); a click away
## from the routes is no place again.  Of the climbs and segments that are selected (`map/places`), those that are
## there are marked on the plots, and with shift only the attempts on one of them are compared, the way it is ridden,
## all of it in sight: first the one that most of the activities were on, and again, the next.  A click near where one
## starts or finishes is exactly there.
##
## A list of three or more can be **searched** (`/`): what is typed leaves only those that have it in their name or in
## what is said of them (a date), whatever the capitals and accents.  Return ticks those and no others, Esc
## leaves the boxes as they are, and the box `all` is meanwhile for those found.  The button `visible`
## leaves ticked only the activities that the map, as it is zoomed, has any of.
##
## **They can be played** (`player.js`, at the top left; space): the mark on the plots goes along the time in sight,
## from left to right, and the discs on the map with it, as if all had set out, or passed the place, at once.  It is
## always along the time, so that who stops is seen to; what is in sight is what is played, so a zoom chooses a part;
## and the speed is how many times faster than it was.
##
## **The climbs and the segments are filters.**  Under the list of the activities is one of the climbs and one of the
## segments that are selected and that the activities were on, the most ridden first; one list is open at a time.  While
## a list is applied (its box `apply`, not ticked at first) the routes are faint (`map+route+ctxt`) but where they are
## on what is ticked in it, which has its gates (`map+start`, `map+finish`), and that is marked on the plots and found
## by a shift-click; a click on a faint part is as one away from the routes.  If nothing is ticked the routes are plain.
## With the mouse on a name it is as if only that one were ticked, and its list applied; one whose attempts are compared
## (shift-click) is alone likewise.
##
## **The page follows the selection.**  It waits for the server to say that the database has changed (`/changed`,
## `web`), asks whether the selection has (`?data=selection`), and if so loads itself again; what is set on it (what is
## not ticked, the place compared at, the zoom, the values plotted) is kept where it still means something.
##
## **The page is templates**, built in and unpacked to the cache's `system/templates/` where the author edits them
## (never overwritten once changed; delete a file to get the system standard): `map.html` (the page) and `map.css`
## (its look).  The css has the colours of the page itself; those of what is drawn are the theme's (`page.mapColour`).
## The script is the program's, and is no template (`page.mapScript`): all that is set on the page is one object
## (`state.js`), which only `map.js` changes; what is compared because of it, the lines of the plots (`lines.js`) and
## the places along the paths (`places.js`) are worked out by functions of what they are given; `map.js`, `plots.js`,
## `player.js` and the lists (`web/controls.js`) draw that and tell of the mouse.  Offers its page to the server
## (`web/pages`).

import ../../../core/[extension, manifest]
import ../../resource/web/request
import ./[command, lines, params]

proc contributions(): seq[Contribution] {.nimcall, raises: [].} =
  @[contribute(webPagePoint, pageOf(command.commandName, mapSpec()))]

const package* = Package(
  depends: @[
    "args", "cache", "db", "geo", "hashing", "readings", "ride", "subject", "time",
    "templating", "ui", "upkeep", "user", "web",
  ],
  commands: @[
    CommandDecl(
      name: command.commandName,
      summary: "the selected activities on a map",
      run: command.run,
      args: command.args,
      head: command.headOptions,
    )
  ],
  defines: @[
    pointDecl(
      mapValuePoint,
      ptkPresentation,
      summary =
        "the values the map can plot along the distance of the activities (their heart rate)",
    ),
    pointDecl(
      mapRidesPoint,
      ptkPresentation,
      summary =
        "where the activities on the map went: their distance and their positions, from the one package that has them",
    ),
    pointDecl(
      mapPlacesPoint,
      ptkPresentation,
      summary =
        "the places selected that the activities on the map were on (the climbs and segments), one package's after another's",
    ),
  ],
  contributes: contributions,
)
