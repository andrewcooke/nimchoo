// The page of the map in Firefox, scene by scene, each going on from the one before: what the tests with a stand-in for
// the browser cannot see, as it needs the layout, the mouse or the server.  `node scenes.js URL FOLDER LIBRARIES` (run
// by tools/pages.nim, with the small world of the tests); a picture of the page is left in FOLDER for each scene that
// fails.
const assert = require('node:assert/strict'), path = require('node:path'), { execFileSync } = require('node:child_process');
const { browser, wait } = require('./firefox.js');
const [url, folder, libraries] = process.argv.slice(2);

const dark = '(shownParts ? shownParts.getLayers().filter((l) => l.options.color === look.route).length : 0)';
const loaded = "![...document.querySelectorAll('.said')].some((s) => s.textContent.startsWith('loading'))";
const ready = 'comparedIn(state).sectors.size === 2 && ' + loaded;
const doubleMs = 400;                                           // two clicks this far apart are not a double click

const scenes = {
  async 'the page draws the three rides, and nothing is compared'(b) {
    await b.open(url);
    await b.until(ready, 15000);
    assert.equal(await b.js('routes.size'), 3);
    assert.equal(await b.js(dark), 0);
  },
  async 'the panels are where they should be: the lists over the map, the plots under it, none over another'(b) {
    const boxes = await b.js("[...document.querySelectorAll('#lists .controls, #plots .plot')].map((e) => e.getBoundingClientRect()).map((r) => [r.left, r.top, r.right, r.bottom])");
    assert.equal(boxes.length, 3 + 2);
    for (const [i, a] of boxes.entries()) {
      assert.ok(a[0] >= 0 && a[1] >= 0 && a[2] <= 1400 && a[3] <= 850 && a[2] > a[0] && a[3] > a[1], 'out of sight: ' + a);
      for (const c of boxes.slice(i + 1)) assert.ok(a[2] <= c[0] || c[2] <= a[0] || a[3] <= c[1] || c[3] <= a[1], a + ' is over ' + c);
    }
  },
  async 'the climbs applied: the routes are faint but on the climb'(b) {
    await b.click(await b.box('climb filters', 'apply'));
    await b.until(dark + ' === 1');
    assert.ok(await b.js("[...routes.values()].every((l) => l.options.color === look['route+ctxt'])"));
  },
  async 'a click on the dark part compares the rides there, r turns them round, and off it there is no place'(b) {
    await b.click(await b.road(2500));
    await b.until("caption.textContent.includes('compared at')");
    assert.match(await b.caption(), /: 2 of 3 activities, on Cerro.*\(r to reverse\)/);
    await b.key('r');
    await b.until("caption.textContent.includes(': 1 of 3 activities (r to reverse)')");
    await wait(doubleMs);
    await b.click(await b.road(6000));
    await b.until("!caption.textContent.includes('compared at')");
  },
  async 'shift-click compares only the attempts on the climb'(b) {
    await wait(doubleMs);
    await b.shiftClick(await b.road(2500));
    await b.until("caption.textContent.includes('on Cerro: 1 attempt by 1 of 3 activities')");
  },
  async 'the mouse on a plot puts a disc on the map for each attempt compared, and x is along the time'(b) {
    await b.move(await b.middle('.plot canvas'));
    await b.until('discs.getLayers().length === 1');
    await b.key('x');
    await b.until('state.inTime && ' + loaded);
    await b.key('x');
    await b.until('!state.inTime');
  },
  async 'the button plays them: a disc for each moves on the map, and a pause leaves it there'(b) {
    const disc = () => b.js('(([d]) => d && d.getLatLng().lng)(discs.getLayers())');
    await b.click(await b.middle('#player button'));
    await b.until('state.playing && state.played !== null && discs.getLayers().length === 1');
    const from = await disc();
    await wait(200);
    assert.ok(await disc() > from);
    await b.click(await b.middle('#player button'));
    await b.until('!state.playing');
    const there = await disc();
    await wait(100);
    assert.equal(await disc(), there);
    await b.key('x');
    await b.until('!state.inTime && discs.getLayers().length === 0');
  },
  async 'the mouse on a segment in its list shows it alone'(b) {
    await b.click(await b.head('segment filters'));
    await b.move(await b.row('Avenida'));
    await b.until("state.overSector && state.overSector.name === 'Avenida' && " + dark + ' === 2');
    await b.move([700, 200]);
    await b.until('!state.overSector && ' + dark + ' === 1');
  },
  async 'what is typed in the search of a list leaves what has it, and the list as wide; Esc clears it'(b) {
    const wide = () => b.js("document.querySelector('.controls').getBoundingClientRect().width"), before = await wide();
    const tall = () => b.js("document.querySelector('.search').getBoundingClientRect().height");
    // (seen only while it is used)
    const seen = () => b.js("[...document.querySelectorAll('.controls')][0].querySelectorAll('.item').length - document.querySelectorAll('.controls .item.unfound').length");
    await b.click(await b.head('activities'));
    for (const key of '/de 3') await b.key(key);
    assert.equal(await seen(), 1);
    await b.key('x');                                             // (typed, and no key of the page)
    assert.equal(await seen(), 0);
    assert.equal(await b.js('state.inTime'), false);
    assert.equal(await wide(), before);
    assert.ok(await tall() > 0);
    await b.key('\uE00C');
    assert.equal(await seen(), 3);
    assert.equal(await tall(), 0);
    await b.click(await b.head('segment filters'));
  },
  async 'Return ticks what a search finds and no others, and Esc clears one that has been left'(b) {
    await b.click(await b.head('activities'));
    for (const key of [...'/ride 2', '\uE007']) await b.key(key);
    await b.until("state.off.size === 2 && !document.querySelector('.controls .unfound')");
    for (const key of '/de 3') await b.key(key);
    await b.click(await b.middle('.plot canvas'));
    await b.key('\uE00C');
    await b.until("!document.querySelector('.controls .unfound')");
    assert.equal(await b.js('state.off.size'), 2);
    await b.click(await b.box('activities', 'all'));
    await b.until('state.off.size === 0');
    await b.click(await b.head('segment filters'));
  },
  async 'visible leaves ticked the rides that the map has any of, though a panel is over them'(b) {
    await b.click(await b.head('activities'));
    const button = "[...document.querySelectorAll('.controls .whole button')].find((e) => e.textContent === 'visible')";
    const before = await b.js('[map.getCenter().lat, map.getCenter().lng, map.getZoom()]');
    await b.js('(map.setView([10, 10], 12, { animate: false }), 0)'); // (nowhere near)
    await b.click(await b.js(centre(button)));
    await wait(300);
    assert.equal(await b.js('state.off.size'), 0);
    // (the start of the road at the right edge, under the list)
    await b.js(`(map.setView([${before}].slice(0, 2), ${before[2]}, { animate: false }), map.panBy(map.latLngToContainerPoint([0, 0]).subtract([1380, 60]), { animate: false }), 0)`);
    await b.js('change({ off: new Set([things[2].id]) })');
    await b.click(await b.js(centre(button)));
    await wait(300);
    assert.deepEqual(await b.js('[...state.off]'), [await b.js('things[2].id')]);
    await b.js(`(map.setView([${before}].slice(0, 2), ${before[2]}, { animate: false }), 0)`);
    await b.click(await b.box('activities', 'all'));
    await b.until('state.off.size === 0');
    await b.click(await b.head('segment filters'));
  },
  async 'a click on a ride unticks it, and it is drawn while the mouse is on it'(b) {
    await b.click(await b.head('activities'));
    await b.click(await b.row('Ride 3'));
    await b.until('routes.size === 2 && guestRoute.getLayers().length === 1');
    await b.move([700, 200]);
    await b.until('guestRoute.getLayers().length === 0');
  },
  async 'another selection: the page loads itself again, and keeps what is ticked, applied and compared'(b) {
    await b.js("(window.old = true)");
    execFileSync(process.env.NCH, ['--db', process.env.DB, 'activities', '--names', 'Ride 1', 'Ride 3', '--select']);
    await b.until('!window.old && things.length === 2 && ' + ready, 15000);
    assert.equal(await b.js('routes.size'), 1);
    assert.ok(await b.js("state.applied.has('climbs')"));
    assert.match(await b.caption(), /on Cerro: 1 attempt by 1 of 1 activities/);
  }
};

// where things are on the screen, as [x, y]
const centre = (element) => `((e) => { const r = e.getBoundingClientRect(); return [r.x + r.width / 2, r.y + r.height / 2]; })(${element})`;
const panel = (title) => `[...document.querySelectorAll('.controls')].find((c) => c.querySelector('.head').textContent.includes('${title}'))`;
const finders = (b) => ({
  road: (m) => b.js(`((p) => [p.x, p.y])(map.latLngToContainerPoint([0, ${(m - 500) / 111195}]))`), // (so far from the start of ride 1)
  middle: (selector) => b.js(centre(`document.querySelector('${selector}')`)),
  head: (title) => b.js(centre(panel(title) + ".querySelector('.head')")),
  box: (title, name) => b.js(centre(`[...${panel(title)}.querySelectorAll('.whole label')].find((l) => l.textContent.includes('${name}')).querySelector('input')`)),
  row: (name) => b.js(centre(`[...document.querySelectorAll('.controls .item')].find((i) => i.textContent.includes('${name}'))`)),
  caption: () => b.js('caption.textContent')
});

(async () => {
  const b = await browser({ folder, libraries });
  let failed = 0;
  try {
    Object.assign(b, finders(b));
    for (const [name, run] of Object.entries(scenes)) {
      const start = performance.now(), said = (how) => console.log(how.padEnd(7) + name + ' (' + ((performance.now() - start) / 1000).toFixed(1) + ' s)');
      b.errors.length = 0;
      try {
        await run(b);
        assert.deepEqual(b.errors, []);
        said('ok');
      } catch (e) {
        const picture = path.join(folder, 'failed-' + ++failed + '.png');
        await b.shot(picture);
        said('FAILED');
        console.log(e.message.split('\n').slice(0, 12).map((l) => '       ' + l).join('\n') + '\n       ' + picture);
      }
    }
  } finally { await b.close(); }
  process.exitCode = failed ? 1 : 0;
})();
