# Slimming down

## Verdict

The clean-up left few dead files but a good deal of general machinery with one user. The largest pieces are the two gate tools, which no longer compile (931 lines), and the frame machinery in `registry/subject/views.nim`, which only `nch plot` still uses in full. I would not fold any packages together. Without changing what the author sees, about 1,200 lines can go, tests included; three optional cuts are his decision (at the end).

"Verified" below means I searched `src`, `tests` and `tools`, `.js`/`.html`/`.css` included where relevant. Line counts are estimates unless they are whole files.

## Findings

**1. `tools/gatecheck.nim` (360 lines) and `tools/gatetruth.nim` (571) do not compile.** Verified with `nim check` on a copy.
- Both import `spine/importer/track` (`gatecheck.nim:15`, `gatetruth.nim:18`), which commit a7277afa removed on 2026-12-06. Further errors follow, for example on `intersect` and a missing `extensions` argument. `look` and `dot` check cleanly.
- Both headers say they copy gate code from `sectors/match.nim` and must be "kept in step". Nothing has done that.
- `nimble unused` missed this, although its header says it covers the other tools.
- Do: delete both. `dev/IDEAS.md:134` ("Susceptible climbs") cites `gatetruth`; the evidence itself is in HISTORY, so reword the entry (ask him first, as the rule says). If the truth check is still wanted, repair only `gatetruth`.
- Do also: a test or nimble task that runs `nim check` on every tool, or this will recur.
- Saves 931 lines. Small. Certain that they are broken; whether to keep one is his choice.

**2. Most of `registry/subject/views.nim` (236 lines) serves one view.**
- Plot only: `AskedArgs`, `Asked`, `askedOf`, `frameNames`, `frameOptions`, `ViewChoice`, `chooseView`. Outside `views.nim`, `chooseFrames` and `notAFrame` are likewise reached only by plot and the tests.
- Map only: `selectedPicks`, `picksJson` (`map/command.nim:227`, `map/page.nim:115`).
- Really shared: `subjectDoc`, `chooseSubject`, `framesFor`/`framesOf`, `frameTable` (plot and calendar), `stopIfEmpty`.
- `plot/command.nim:67-80` then copies `ViewChoice` into an identical `Chosen`, field by field.
- Do: move the plot's part into `view/plot`, on `PlotFrame` and without generics or templates; move the picks into `view/map`; delete `Chosen`. `views.nim` falls to about 100 lines, and `test_views`' `Toy` frames become plot tests.
- Removes 2 types (`ViewChoice` or `Chosen`, and one of `Asked`/`AskedArgs`), a template and several generics; about 50 net lines.
- Counter-argument: a future view with several frames would want these. PACKAGES.md's rule for points ("made when it is needed, not in advance") suggests waiting for it.
- Medium. Sure of the users.

**3. `readsSelection` is always true.** Verified.
- Every plot and calendar frame sets it so: `ff/plotframes.nim:78`, `ff/selectedimpulse.nim:93`, `activities/calendarframe.nim:54`, `climbs/calendarframe.nim:38`. The map passes a literal `true` (`map/command.nim:258`).
- Do: drop the field from both frame types and the `reads` parameter from both `stopIfEmpty`. This also removes part of the drift recorded in BUGS ("four views' point types").
- About 15 lines. Small.

**4. `PlotFrame.shown` is always true too.** Verified: `ff/plotframes.nim:77`, `ff/selectedimpulse.nim:92`.
- So "those marked *" in the usage marks every frame, and the "none is shown, so all" rule never applies.
- Do: drop it; the page starts with all ticked. The `*` and its footnote leave `nch plot --help`, a small visible change, so **the author's decision**.
- About 15 lines. Small.

**5. The server's `/files/NAME` route has no user.** Verified.
- Both pages fetch only `location.pathname?...` and `/changed`; `launch.nim` opens only view addresses. The hits are the route, its docs and its tests.
- Do: delete the `isFile` branch, so `Route` stops being a variant (`request.nim:23-30`, `:197-200`; `handler.nim:190-191`). Keep `cacheReply`, which serves what a worker made. The "files" suite, the fuzz samples and the address tests go or shrink; retain a check that `/files/server-token` is 404.
- About 15 source lines and 40 of tests, and one less thing the server exposes. Small. Sure, unless he types such addresses by hand.

**6. `WebPage.flags` is always empty.**
- The worker modes hold only valued options: map `--data`, `--things`; plot `--days`, `--frame`. `test_params.nim:63` asserts it for the map; for the plot I read the spec.
- Do: refuse a flag in `pageOf`, as list options are refused already, and delete the field and the `?name=1` branch (`request.nim:44, 66-68, 218-221`).
- About 10 lines. Small.

**7. Dead symbols and fields that `nimble unused` cannot see.** It skips fields and enum values, and its own header says a shared name can hide an unused symbol. All verified.
- `web/request.nim:188` `plainNumber`: no use at all, hidden by `ui/units.plainNumber`.
- `templating.flag`: used only by its own test, hidden by `args.flag`. With it gone, `Value` is a wrapper round one string; plain strings also remove `text(...)` from about 25 lines in `libraries.nim` and the two `page.nim`. The `{{&name}}` form has no user in a page.
- `Pick.start`: sent as JSON (`views.nim:110`), but no script reads it. Five places set it, four as `none(int64)`. One test does read it (`summary/test_command.nim:65`).
- `Resolved.hash` (`cache/unpack.nim:46`): set four times, read by nothing.
- `ImportEvent.startIndex`, `startPath` (`events.nim:46-47`): read only by a test.
- `ImportResult.outcome` and `ImportOutcome` (`importer.nim:17-22`): the program only ever sets `ioImported`; `ioDuplicate` is made by a test shim.
- `ProfileError.sheet`: read only by tests; the message has the sheet already.
- `Source.attribution` (`download/sources.nim:37`): eight texts nothing reads, "also in NOTICE". It is useful as documentation, so either make it comments or test NOTICE against it.
- About 60 lines. Small.
- Worth more than the lines: have `tools/unused` report shared names it could not settle, and fields never read.

**8. `controls.js` is two components in one.**
- Plot alone uses `frames()`, `hint()`, and through `frames()` the `section` heading and label text. Map alone uses `things()`, `among`, `folded`, `wholeEnd`, `apply`. They share the folding panel, `item` and `named`.
- `web`, which should know neither view, therefore holds about 60 lines of map lists.
- Do: keep the panel and `item` in `web/controls.js`; move `things` and its CSS to `view/map`, and `frames` to the plot's page. Few lines are saved, but each page then carries only its own code, and each part has a smaller surface to test.
- Medium. Sure of the users; coordinate with the JavaScript reviewers.

**9. CSS and markup left from the removed menus.** Verified by reading; not tried in a browser.
- `#menus` now wraps only `#lists` (`map/page.html:17`), so the two flex containers can be one.
- `.controls .long { max-height: 40vh }` is always overridden by `#menus .controls .long { max-height: none }` (`page.css:20`), as only the map makes a `.long`. Both can go.
- About 6 lines. Small.

**10. Comments describing what is gone.**
- `climbs/subject.nim:1` ("`nch map climbs`"), `segments/subject.nim:1` ("`nch map segments`").
- `web/request.nim:41` ("`/map/climbs`") and `:53` ("`map SUBJECT`").
- `web/handler.nim:113` ("a map's frame: GeoJSON").
- `web/webopts.nim:57` ("a GeoJSON file for each frame").
- Small.

## For the author to decide

These work and are documented; the question is whether he uses them.

- **`nch map --file`** (GeoJSON): `maproutes.nim` (76 lines), `routefeatures.nim` (35), `lnRoutes`, `makeRoutes`, `ufGeojson` with its cache kind, and tests. About 300 lines. HISTORY says it was kept in the clean-up, so I would leave it unless he never uses it.
- **`nch plot --file --frames`** and its "top 4%" lines: `ff/stats.nim` (51 lines) and `PlotData.notes` exist only for this. About 200 lines with tests. If both `--file` options went, so would `wkFile`, `View.files` and `Made.notes`.
- **`map-style.json`**: six numbers with their own bundle, parser, key check and error texts (`map/page.nim:26-60`). They could be constants in `map.html`, which he can edit too. About 45 lines.

## Looked at and good

- **Theme styles**: every built-in style name has a user, and so do the `map+...` rules.
- **`MapLine` as a variant**: four of its five kinds have one contributor by design. Separate points would be more concepts, not fewer.
- **Single-contributor points**: the reach-ups (`names/rides`, `user/has`, `user/made`, `activities/criteria`) exist to avoid cycles; `calendar/days` is in IDEAS already.
- **Small packages** (`hashing`, `lookup`, `time`, `fold`, `groups`, `childasync`, `version`): 26 to 78 lines each, with clear jobs. Folding them would only blur the layers.
- **Single-user libraries** (`xlsx`, `vectortile`, `zoneinfo`): proper boundaries round a format.
- **Cache kinds**: all four `UserFile` kinds are made today.
- **`Subject.pick`** as an `Option`: needed, as `ff` has none.
- **`tests/support`**: every module has a user.

## Not looked at

- The insides of `ui`, `fit`, `importer`, `names` and `sectors`, beyond scans for unread fields, unused enum values and shared names.
- Parameters always given the same value: I listed the defaults but followed only a few.
- Duplicate logic between packages, and options that overlap between commands.
- The shell script parts of the repository, the SQL schemas for unused columns, and any page in a browser.
