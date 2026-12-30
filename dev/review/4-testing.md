## Verdict

Test the JavaScript as it is, with node and no packages, from one Nim test inside `nimble test`. That covers `places.js` directly, and the whole page, unchanged, in a 62-line stand-in for the browser and Leaflet. I built this and it passes: 14 JavaScript tests, 0.75 s including making the data. Add a small tool for real Firefox, run when a page changes and before a review: 7 scenes, 4.8 s once a delay on this machine is avoided. Do not port the logic to Nim.

Drafts are in `webtest-drafts/` beside this file (the Nim files as `.nim.txt`).  They are working experiments and need formatting and tidying. My copy of the tree is deleted, and the repository is unchanged.

## (a) against (b), `places.js`

| | (a) `node --test` | (b) Nim, compiled with `nim js` |
|---|---|---|
| Source | 165 lines, unchanged | 273, plus 48 of glue |
| Tests | 85 lines, 9 tests | 70 lines, 6 tests |
| Sent to the page (gzip) | 10 KB (3.6) | 125 KB with `-d:danger` (19.7) |
| Build | none | 0.4 s for the JavaScript; 2.7 s natively, alone |
| Run | about 0.2 s | 1 ms |
| Finding a place, 300 paths of 2,000 corners | 22 ms | 383 ms |
| Reading those paths | 226 ms | 1,536 ms |
| In the browser | the source itself | generated names (`ax_1006633456`); source maps exist, I did not try them |
| Page as an editable template | unchanged | this part becomes a build product |
| Content-security policy | no change | no `eval` found; not run under the policy |

- My port is plain Nim, not tuned. Part of the slowness is that it copies whole paths.
- The two targets differ: `km - (-Inf)` raised `FloatOverflowDefect` natively and passed as JavaScript. A native test does not fully test what the page runs.
- `places.js` and `plots.js` are already compiled in (`map/page.nim:21-22`). Only `page.html`, the CSS and the style are editable in the cache. The tests check the built-in page, not an edited one.

## Findings

**1. `pointAt` loses the last corner before a break** (`places.js`, `if (p.km[k] <= km) a = m`). *Verified.*
- At exactly that corner's distance it returns null: 703 of 703 made-up paths.
- The effect is small: a disc missing at that distance, or one point missing from a dark part.
- `<` in place of `<=` fixed the case I tried. Small.

**2. `pieceOf` draws straight across a break** (`places.js`, `pieceOf`). *Verified in node; not looked at on the map.*
- It skips the NaN corners and returns one line, whereas `routeOf` in `page.html` splits there. The dark part therefore bridges a gap that the route shows.
- I found no note saying this is intended. Small.

**3. (c) The page can be tested without a browser and without changing it.** *Verified.*
- `fake.js` runs the script of the page the worker made, answers its requests from the files the worker made, and fires real handlers.
- Five tests cover ticking, applying a filter, pointing at a list, clicking a route, `r`, `x`, a failed load, a new selection and what is kept.
- State need not be separated for the sake of testing. If `comparedAt` is split for its own sake, the calculation (passes, attempts, sector, others) is the part to make pure.
- Limit: `dev/HISTORY.md:1513` records a Leaflet bug that a stub could not show. That is what Firefox is for.

**4. (d) Firefox works as a small tool.** *Verified.*
- It uses the real server, a made-up database, real Leaflet and real pointer events. `drive.mjs` is 60 lines and `scenes.mjs` 33.
- BiDi interception serves the libraries from local files, and the integrity hashes and policy still apply. Tiles are refused. The library files need fetching once.
- `nch plot` also opened and zoomed this way, with real d3 and Plot.
- Flakiness: no failure in 15 runs at load 7 to 14, 4 with 8 busy loops, or 10 more. Waits are on conditions, except pauses of 0.4 s so that two clicks are not a double click.
- `bidi.mjs` lacks two things this needed: preferences that stop a new profile opening Mozilla's pages (one put a foreign error in the log), and errors filtered to our tab.

**5. Firefox waits 8 s at every start on this machine because its host name does not resolve.** *Verified with strace.*
- It looks the name up twice, about 4 s each. With a name that resolves it starts in 0.3 s, and the whole run falls from 12.6 s to 4.8 s.
- The remedy is the host name in `/etc/hosts`, which needs sudo, so it is for the author. It should speed up his own Firefox too (a guess).
- Without sudo, the tool can start under `unshare -Ur --uts` with the name set to `localhost`, as `run.sh` does, or set `RES_OPTIONS="timeout:1 attempts:1"` (2.3 s).

**6. A check for undefined names is not worth having.** I wrote one (29 lines, on node's internal parser) and ran it over every commit of the window that touched these files. It found no undefined name. Running the page also catches a script that does not parse.

**7. `start` in the page's list of activities is unused** (`registry/subject/views.nim:110`). I found no use in either page. Small.

## What catches what

I put faults into the page and ran the levels. "Not caught" means by the tests as drafted.

| Fault | places | page in node | Firefox |
|---|---|---|---|
| Hairpin up and down mixed (524b5c35) | **yes** | no | no |
| Faint parts clickable (42683f4d) | – | **yes** | **yes** |
| None ticked leaves all faint (a93af56e) | – | **yes** | no, no scene for it |
| Selection not followed (f3f6d00f) | – | **yes** | **yes** |
| A data key renamed | – | **yes** | **yes** |
| Something used before it is set | – | **yes** | **yes** |
| Undefined name in the `x` key | – | **yes** | no, no scene for it |
| `eval`, refused by the policy | – | no | **yes** |
| Map given no view | – | no | **yes** |
| Failed values leave the old line (e6d248d5) | – | no | no |
| Panel or disc layer takes the mouse | – | no | no |

My first hairpin test passed with the old rule put back. Each test for a past bug should be tried against that bug once.

No level would have caught the 1.7 s tick (b7cd4620), which needs a measurement. Most commits of the window were changes of design, not bugs.

## Recommendation

- **`nimble test`**: `tests/view/map/test_script.nim` (30 lines) makes a small world (51 lines), runs the worker in-process, then runs `node --test`. This is also the border test: the page runs on what Nim really makes. Node becomes needed for the tests; without it the test should fail, not skip.
- **When a page changes, and before a review**: a `nimble pages` task for the Firefox scenes, with a screenshot of any that fails.
- **Not worth testing**: pixels, colours, exact layout, Leaflet's own behaviour, wording beyond the caption, undefined names.
- `tools/pagecheck.js` and `plotcheck.js`, deleted today, needed npm packages and hand-made input, and only printed. These assert.

Effort: small for `places.js`, medium for the page and the tool.

## The first three tests

1. In `places.test.mjs`. This fails today (finding 1):

```js
test('a point at each side of a break, and none in it', () => {
  const p = pathsOf('1,0,0,0,1,0,1,,,,2,0,2,3,0,3', byId).get(a);
  for (const km of [0, 1, 2, 3]) assert.equal(pointAt(p, km)?.lon, km);
  assert.equal(pointAt(p, 1.5), null);
});
```

2. Also there. `road` makes a path from metres east and north:

```js
test('at a hairpin recorded 20 m beside itself the way down is not the way up, though both go east there', () => {
  const up = road([0, -150], [600, 0], [0, 150]), down = road([0, 130], [600, -20], [0, -170]);
  const [q] = passesOf(up, -10 * deg, 560 * deg, 50), [r] = passesOf(down, -10 * deg, 560 * deg, 50);
  near(q.east, 1, 0.3); near(r.east, 1, 0.3); assert.ok(!sameWay(q, r));
});
```

3. In `page.test.js`, on the page as made:

```js
test('climbs applied: faint but on it, and only there a click is a place; none ticked is no filter', async () => {
  const p = await open(dir), climbs = p.panel('Cerro');
  p.box(climbs, 'apply').click(); assert.equal(dark(p), 1);
  p.click(...at(2500)); assert.match(caption(p), /: 2 of 3 activities, on Cerro .*\(r to reverse\)/);
  p.key('r'); assert.match(caption(p), /: 1 of 3 activities/);
  p.click(...at(6000)); assert.equal(caption(p), '');
  p.box(climbs, 'Cerro').click(); assert.equal(dark(p), 0);
});
```

The Nim test must give its globals a theme. Without one every colour is the same, and tests that tell lines apart by colour fail.

## Good as it is

- `places.js` is pure functions, which is why it tests so easily.
- The data arrive by a few named requests, so a stand-in is small.
- The page keeps its state across a reload, so the reload is testable.
- The existing Nim tests of the server, the template and the data files.

## Not looked at

- The drawing in `plots.js`: the numbers behind the lines, the zoom, the drag. Its `ticks`, `clockOf`, `alongAt` and `kmAt` are pure in spirit but closed inside `plots()`, and would be the next to test.
- `nch plot` beyond opening and zooming. The stand-in cannot run d3 or Plot.
- Other browsers, and the full `nimble test` with this added.
