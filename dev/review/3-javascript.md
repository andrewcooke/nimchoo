# The JavaScript of the pages: how it is organised

**Verdict.** The state is spread out. On the map about a dozen real facts (ticked, pointed at, place, zoom ...) sit among some 15 stored results worked out from them, in two closures that push changes at each other. Four of the bugs below come from a result, or an old answer, outliving what it was made from. `places.js` is already pure and good, and is the model: about 200 more lines (state, x axis, clocks, sampling) can be pure like it. Both pages should share the x axis and its mouse now; one canvas chart for both is a good last step, but it changes the look, so it is the author's choice.

"Ran" means I ran the repository's JS in node 24 with stubs (`/usr/bin/node` is installed). Nothing was run in a browser.

## Findings

**1. BUG: reloading the map can lose the plots' zoom** (`plots.js:96-105`, `387-393`). *Ran.*
- `measure()` clears a zoom that is outside what there is, but it also runs before the data are there.
- If paths and places arrive before the values, `align` measures nothing (`full = [0, 0.1]`), and a kept zoom of 20..30km becomes null.
- If the values come first, a zoom wholly before the place is lost.
- `package.nim` promises that the zoom is kept when the selection changes.
- Do: clamp the zoom when it is used, and only once values and paths are both there. Small. Sure.

**2. BUG: the map can stay at the whole world** (`page.html:74-82`, `297-309`). *Read.*
- `keep()` saves the first view (`[0,0]`, zoom 2) if the page is left before its data come (Ctrl-R, or a second selection), or if nothing selected had a route.
- The next load takes it for the author's view. Every route is "in sight" of the world, so it never fits.
- Do: keep a view only once one was fitted or restored. Small. Nearly sure.

**3. BUG: `nch plot` draws a frame that is no longer ticked** (`plot/page.html:72-121`). *Ran.*
- `draw()` reads the ticks, waits for the data, then draws. Tick a slow frame and untick it before it comes: it appears when it loads, unticked.
- A failed fetch is also remembered for good (`:45`), so ticking again never retries. `plots.js:154` does retry.
- Do: draw from what is loaded now, and draw again when something arrives. Small. Sure.

**4. BUG: the readout of `nch plot` can give the wrong day** (`plot/page.html:179-183`). *Read.*
- The date is written in UTC, but the axis and the data are local days. In Chile the evening shows tomorrow.
- For bars it takes the nearest *start*, so near the right end of a bar it gives the next day's value.
- Do: write local dates, and for bars take the last start at or before the pointer. Small. Sure of the code.

**5. BUG: what the server warns about a plotted value is dropped** (`map/page.html:318`).
- Only the paths' and places' warnings reach the caption. A value's own (from `upkept`, `map/command.nim:98`) are lost, against "what needs it is left undone and shown so".
- Also, paths and places load in one `Promise.all` (`:257`), so if the climbs fail there are no routes either.
- Small. Sure of the first; the second is a judgement.

**6. SLOW: a click where many rides pass** (`places.js:91-102`). *Ran.*
- Every pass is compared with every other to find the way most go. On synthetic out-and-back rides:

| rides | passes | `placeNear` |
|---|---|---|
| 300 | 600 | 0.12 s |
| 1,000 | 2,000 | 1.3-1.4 s |

- Scanning all 1,000 paths once takes 0.05 s, so the time is the votes. HISTORY's 40 ms was for finding a place among 1,126 rides.
- Do: put each pass in the first group whose first member goes the same way (a few groups, not n²). Small. Measure on the real rides.

**7. State and results are mixed, and held twice** (`page.html:65-168`, `plots.js:16-31`).
- `picked`, `guest` and `passes` exist in both closures. `things[].shown` and `sectors[].shown` are state on data, the latter a copy of `offPlaces`.
- `sector`, `standing`, `parts`, `others`, `placeNote`, `full` and `clocks` are results, each remade by hand by whoever changes a cause.
- A bug of this class (*read*): press `r` with the mouse on an unticked ride, and its line stays compared the old way, because `guest.from` is a stored result.
- `const parts` inside `comparedAt` (`:178`) hides the outer `parts`, a Leaflet layer: two meanings.
- Do: the target below. Large in all, in small steps. Sure.

**8. Three caches and two loaders for one thing: the lines of a value for some rides** (`plots.js:16`, `150-199`).
- `got`, `guests` and `p.guest`; `linesOf`/`load` and `guestRow`/`loadGuest`; each with its own check for a late answer.
- Do: one `linesOf(name, ids)` that remembers by its request; the guest is another request. What is drawn is looked up by what is wanted *now*, so a late answer is simply not looked up.
- Bound the cache: with every ride a value is about 2MB. About 30 lines and `visit` go. Medium.

**9. The x axis and the mouse are written twice** (`plots.js:290-370`; `plot/page.html:136-250`).
- Both have a zoom kept within what there is, wheel, drag, double click, a pixel turned into an x, one redraw a frame, a cursor on every panel. They have drifted: a wheel turned by lines counts 30 against 16, and only the map clears a zoom that is outside the data. On `nch plot`, untick the frame you were zoomed into and the rest can be blank.
- Do: a pure `web/axis.js` (`within`, `zoomedAt`, `moved`, `xAt`, `pxOf`) and one function that puts the listeners on. About 60 lines go. Medium. Sure.
- **Then, for the author to decide: draw `nch plot` on the same canvas code.** It needs day ticks, bars, a legend and a fixed y (perhaps 50 lines). It removes d3, Observable Plot, their four lines in `libraries.cdn`, `thinned`, and the scaling between SVG and screen, and the page can then be tested with no CDN. HISTORY already gives the reason (SVG was slow, the axes "needed little code"). Cost: slightly other colours and fonts, and the two pages thin differently (mean, against lowest and highest), which must stay a choice.

**10. The contract is stated in pieces.**
- Nine placeholders fill the map's script (`page.nim:104-119`). `path`, `places`, `selection` and `elapsed` are constants in `lines.nim:97-105` and typed again in `page.html:257,336` and `plots.js:18`. The style names are listed in `page.nim` and read by string. The CSV forms are described in Nim and again in JS.
- Do: one `page` object from Nim (`{things, values, style, look, names, selection}`) with each thing's colour in it, not a parallel list. Its form, and that of each file, said once in `lines.nim`. A guard test can check that `page.X` in the JS are keys of what Nim makes.
- Unused: `start` in `picksJson` (`registry/subject/views.nim:105`), which only the map calls, so it belongs in `view/map`.
- Small to medium. Sure.

**11. The program is inside the template the author may edit.**
- `map.html` and `plot.html` are unpacked with 330 and 240 lines of script. One edit to the markup freezes the whole program at that version (the known P2 on edited templates). The other scripts are not unpacked.
- Do: move the scripts to `map.js` and `plot.js`, leaving about 25 lines of markup. That P2 then concerns only markup and looks. Small. Sure.

**12. Names and leftovers of the churn.**
- A *place* is where rides are compared (`place`), but also a climb or segment (`allPlaces`, `offPlaces`, `showPlaces`, `Place` in Nim), which elsewhere is a *sector*. Use `sector` for the second everywhere.
- `controls.js` has two list builders. `frames` serves only `nch plot`, with `f.row` (`:73`) never read and `item().text` only for it. Using `things` for it would change its title ("2 of 3 frames") and add "all": ask.
- What is remembered goes through four storage formats, each with its own `try`: one `remembered(store, key, default)`.
- `#menus` has one child since the frames' menu went. Small.

## Target

```
web/axis.js      pure: spans, zoom, pixels, round numbers
web/controls.js  the panels (DOM)
map/places.js    pure: as now
map/lines.js     pure: parse CSV, clocks, alongAt/kmAt, sampling, heightAt
map/state.js     pure: initial, keptOf, sceneOf
map/plots.js     draws a scene on canvases; reports the mouse
map/map.js       Leaflet, requests, keys; the only place that changes the state
map/page.html    markup

state = { off: Set, offSectors: Set, applied: Set,        // ticked
          place, sectorId,                                // compared at
          overThing, overSector, cursorX,                 // pointed at
          view, values: [a, b], inTime, zoom, folded }
data  = { paths, sectors, lines }                         // what has arrived

sceneOf(state, data) -> { drawn, passes, sector, dark, gates, others, marks, caption }
change(patch): state = {...state, ...patch}; request what is missing; draw
```

`keep()` becomes `keptOf(state)`. `cursorX` and the two "over" change with every move, so they must not remake the rest: split `sceneOf` into what is compared (made again only when a tick, the place or the data change) and what is picked out. The plots get the scene, so `align`, `pick`, `visit` and `load` go. My guess is 150 to 200 of about 1,230 lines, and most of the stored results.

**Commits, each one working**
1. Findings 1 to 6, one each, with the first JS tests.
2. Scripts out of the templates (11).
3. One `page` object, and the names (10, 12).
4. `lines.js` out of `plots.js`, unchanged.
5. `axis.js`, used by both pages (9).
6. One cache of lines (8).
7. `state.js`: first `initial` and `keptOf`, then the scene, then remove the duplicates in `plots.js` (7).
8. Perhaps `nch plot` on the canvas (9).

Stay with plain functions joined into one script by the template. Modules would need a server route for each file, and a bundler is a layer that removes nothing.

## Good: leave it
- `places.js`: 20,000 random cases of `pointAt` against a plain search, no mismatch.
- Paths fetched once, places found in the page. Asking the server at each click was refused for good reasons (HISTORY, 2026-12-29).
- Averaging both in Nim (what is sent) and in the page (what is drawn) is not duplication.
- `smoothPath` is about looks and belongs in the page.
- The two waits after ticking or pointing, `follow()`, `fetchFrame`, `scriptJson`, and the keys as one table.
- With none selected, or one, I found no crash by reading, apart from finding 2.

A limit to know: an address over 8,000 characters is refused (`request.nim:80`). With all but one ticked that is about 1,600 activities with ids of four digits, against about 1,125 now.

## Not looked at
- Real browsers, Leaflet's own behaviour, touch.
- The speed of drawing with every ride.
- The SQL and Nim behind the values, the server beyond `/changed` and addresses, and accessibility.
- How to test (another reviewer).
