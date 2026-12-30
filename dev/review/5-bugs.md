## Verdict

The server and its security are sound, and following the selection does not loop. The bugs are at the edges: what a page keeps across a reload, pages caught by an import, and the coarse step when very many rides are drawn. I found nothing that loses data. Findings 1 to 7 give wrong or stuck pages, or the wrong database, in sequences I reproduced.

"Reproduced" means on a build of HEAD in a copy (now deleted), with a small world of the test FIT files, headless Firefox and curl. Paths are from `src/nimchoo/pkg/`.

## Findings

**1. A page loaded during an import is an error page for good, and data that failed then are never fetched again.** Reproduced, with the import's lock held by hand.
- **Evidence:** every worker is refused while an import runs (`../head.nim:288-290`). `/changed` waits for the import to end (`resource/web/server.nim:42`), but the page and `?data=` do not.
- **What happens:** Ctrl-R during an import gives a bare "an import is running: try again when it has finished". That page has no script, so it was still there after the import ended. Ticking a box in an open page shows "could not load it: ... an import is running" on the plots. By reading: nothing asks again unless the selection changes.
- **Do:** let the server hold a page or data request until the import ends, with the same wait `nextStamp` uses. Then no page needs to know about imports. Alternatively, put `follow` on the error page too.
- **Effort:** small to medium. **Sure:** yes.

**2. `nch --db x.db map` from another directory opens the map of the wrong database.** Reproduced.
- **Evidence:** `resource/web/launch.nim:31` passes the path as typed, and it is also the server's identity (`launch.nim:37`). `resolveDbPath` does not make it absolute.
- **Sequence:** in `a/`, run `nch --db x.db map`; in `b/`, run the same. The second says "the server was already running" and gives the page of `a/x.db`. The same goes for a relative `$NCH_DB` (by reading). The identity code is older than 541f5a84, but the server now outlives its command, so this is easier to hit.
- **Do:** make the path absolute in `dbPathAndSource`.
- **Effort:** small. **Sure:** yes.

**3. A page reloaded before its routes have arrived can stay on a map of the whole world.** Reproduced with the plots folded.
- **Evidence:** `view/map/page.html:307` sets the view to `[0,0]`, zoom 2, until there is data. `keep` (77-78) stores that as if the user had chosen it. After the reload `seen` is true (306) and the routes are "in sight" (300), so the map is not fitted.
- **Sequence:** in a new tab, press Ctrl-R, or make another selection, while it says "loading the map ...".
- **When it shows:** with both plots open, the test rides fell behind them, so the map was fitted by luck. By reading, a selection with no distance also stores this view for the next one.
- **Do:** keep the view only once `seen`, else keep `before.view`.
- **Effort:** one line. **Sure:** yes.

**4. The plots' zoom is sometimes lost on a reload.** Reproduced in 2 of 8 reloads, with a kept zoom of 20 to 30 km.
- **Evidence:** if the paths arrive before any plot data, `draw` → `comparedAt` → `align` → `measure` runs with no data. The range is then 0 to 0.1 km, and `view/map/plots.js:105` drops the zoom as outside it.
- **Do:** drop the zoom only once some plot has its data.
- **Effort:** one line. **Sure:** yes.

**5. With very many rides, the elapsed time compared at a place is wrong, or its line is missing.** Reproduced in the browser, feeding the page a step of 0.2 km.
- **Evidence:** `baseOf` (`plots.js:89`) takes the value at the nearest step, not at the place. Above 400,000 values (about 4,000 km) the step widens; `stepsFor` gives 0.2 km for about 50,000 km.
- **What happens:**
  - Compared at 5.09 km, a ride at 10 km/h showed 0:32 at the place instead of 0:00. Each ride has its own error, so who is ahead can be wrong.
  - Compared within the last half step of a ride (11.93 of 11.97 km), its line vanished, as the index is past the end.
- **Do:** interpolate between the two steps and clamp at the end, as `alongAt` does for the clock. One function can serve both.
- **Effort:** small. **Sure:** yes.

**6. After the database is made again, a page can go on showing the old ride with the new ride's data.** Reproduced.
- **Evidence:** `selectionMark` (`view/map/command.nim:123`) hashes only ids, and these are given again from 1.
- **Sequence:** a database with one ride, page open; delete the database and import another ride. Both are id 1 with no climbs or segments, so the mark is equal and the page did not reload. It still named the 2018 ride and drew its 12 km path, while the data served were 43 km from 2016.
- **How likely:** rare with a full selection, because climbs and segments are in the mark too.
- **Also (by reading):** what the tab keeps by id (`off`, `offPlaces`, `sector`; `page.html:77-78`) has the same fault, so after `reboot.sh` other rides may be unticked.
- **Do:** put something that identifies the database in the mark, such as a random value made with it. Keep that value with what is stored, and drop the ids when it differs.
- **Effort:** small. **Sure:** yes for the mark, fairly for the kept ids.

**7. `nch --theme NAME map` ignores the theme.** Reproduced: a theme with a red route is red from `map --worker`, but not from the server started with it.
- **Evidence:** `workerOptions` (`launch.nim:29`) passes `--db`, `--user` and `--no-network` only. The page's colours have been the theme's since 0fa0747e.
- **Do:** pass the theme, which also makes it part of the identity; or refuse `--theme` with commands that serve.
- **Effort:** small. **Sure:** yes.

**8. A tab whose cookie no longer works fills the log.** Reproduced: `map --stop`, then `map --start --new-token` on the same port, gave 3 "denied" warnings in 10 s from one open tab. That is about 29,000 lines a day while the tab is visible.
- **Evidence:** `page.html:337` tries again every 3 s whatever the failure; `resource/web/handler.nim:209` logs each 403. By reading, a selection worker that fails every time would be run and logged as an error at about the same rate.
- **Do:** stop on a 403 and say so in the caption. Wait longer after each other failure.
- **Effort:** small. **Sure:** yes.

**9. Readings more than 100 m apart draw nothing.** The data were reproduced in `sampled`; that nothing is drawn is by reading.
- **Evidence:** a reading every 12 s at 36 km/h left 55 of 61 steps empty (`view/map/lines.nim:101,150`). A single value between two gaps is only a `moveTo` (`plots.js:269`), so it is not even a dot.
- **Real files:** among the test files, 2 of 43 rides with data had gaps in the elapsed time (5.4% and 1.0%), and none of the 6 personal ones. This matters only for devices that record rarely.
- **Do:** never leave gaps in the elapsed time, since it is known between any two distances. For other values, allow a gap by time as well as by distance.
- **Effort:** small. **Sure:** yes for the data, less that it matters to the author.

**10. Turning back on a perfectly straight road disappears from the path.** Reproduced with made-up positions: 2 km out, 1 back, 2 on.
- **Evidence:** `corners` (`lines.nim:174`) simplifies the shape and ignores the distance, so only the two end corners were kept. The place at a given distance is then wrong, and three passes count as one.
- **How likely:** I measured all 49 test rides that have a path. The worst error was 40 m, and only 2 positions were over 30 m, so GPS noise hides it in practice.
- **Do:** also keep a corner where the distance along the path does not fit the straight line.
- **Effort:** small. **Priority:** P3.

**11. Unticking one ride of about 1,600 or more fails.** Partly reproduced: 1,600 five-digit ids gave HTTP 413; 1,122 ids (4,502 characters) worked.
- **Evidence:** `page.html:252` lists every ticked id in the address, which must stay under about 8,000 characters (`resource/web/request.nim:80`, and the standard library's line limit).
- **Do:** ask for those *not* ticked when they are fewer, or note the limit in BUGS.
- **Effort:** small. **Priority:** P3 at today's 1,122 rides.

## Good: leave as it is

- **No loop.** An idle page asked for the selection once in 20 s. Making the selection, path, places, heart rate and altitude left the stamp unchanged. The page asks again only if the stamp changed while it was asking, so a checkpoint should cost one question at most (by reading).
- **Waiting requests** use no worker. With about 300 opened at once, the page still came in 0.1 s. A page finds the server again after a restart.
- **Security.** A wrong Host or token was refused, encoded `/`, `..` and line ends in an address gave 404, and `//host` gave 400. `/status` and `/stop` need the header (by reading). Beyond what BUGS already lists, I found nothing.
- **`places.js`.** I clicked about 400 places on each of 43 test rides, including runs, swims and rides with breaks. The clicked ride was always compared, except on "rides" of 12 m or less.
- **Distances never go back:** `runningDistance` sums only the increases. Times are Unix seconds, so midnight does not matter.
- **`--wait`** waited for the lock and then ran. **`--select` that finds nothing** kept the selection and returned 1.

## Not looked at, or only read

- **180th meridian:** no test ride crosses it. By reading, the line would be drawn across the whole world and clicks near it would miss.
- **Speed with thousands of rides,** and the 120 s limit of a worker.
- **Altitude and gradient in the browser:** I had no terrain offline, so `blend.nim` and `altitude/maplines.nim` were only read.
- **Retired climbs and segments:** `mapplaces.nim` keeps those selected, by reading.
- **A laptop that sleeps, and many visible windows:** a browser commonly allows about six connections to one server, and each visible page holds one. Not tried.
- **Other commits since 541f5a84** (summary, segments, tables, small map): only their titles, but for the two above.
