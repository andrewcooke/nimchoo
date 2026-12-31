// A page in a real Firefox, headless, with a new profile each time, driven by WebDriver BiDi (which node speaks as it
// is: there are no packages).  The libraries of the page are kept in `libraries`, so they are fetched once; the tiles
// are refused.
const { spawn } = require('node:child_process'), fs = require('node:fs'), path = require('node:path');

// (a new profile opens Mozilla's pages in other tabs, and asks its servers for this and that)
const settings = {
  'browser.startup.homepage_override.mstone': 'ignore', 'startup.homepage_welcome_url': '', 'browser.startup.page': 0,
  'browser.aboutwelcome.enabled': false, 'browser.newtabpage.enabled': false, 'browser.safebrowsing.update.enabled': false,
  'datareporting.policy.dataSubmissionEnabled': false, 'toolkit.telemetry.enabled': false, 'app.normandy.enabled': false,
  'network.captive-portal-service.enabled': false, 'network.connectivity-service.enabled': false,
  'services.settings.server': 'data:,', 'extensions.getAddons.cache.enabled': false, 'extensions.update.enabled': false,
  'app.update.enabled': false, 'privacy.trackingprotection.enabled': false, 'ui.prefersReducedMotion': 1
};
const startMs = 40000;                                          // the most that Firefox may take to start
const wait = (ms) => new Promise((done) => setTimeout(done, ms));

// the address that Firefox says it can be driven at
function addressOf(firefox) {
  return new Promise((done, fail) => {
    let said = '';
    firefox.on('error', () => fail(new Error('firefox is missing')));
    firefox.stderr.on('data', (text) => {
      said += text;
      const at = said.match(/BiDi listening on (ws:\S+)/);
      if (at) done(at[1]);
    });
    setTimeout(() => fail(new Error('firefox does not start: ' + said)), startMs).unref();
  });
}

// a file of a library: kept, or fetched and then kept (Firefox checks its hash)
async function library(libraries, url) {
  const file = path.join(libraries, path.basename(new URL(url).pathname));
  if (!fs.existsSync(file)) {
    const got = await fetch(url);
    if (!got.ok) throw new Error('could not fetch ' + url + ': HTTP ' + got.status);
    fs.mkdirSync(libraries, { recursive: true });
    fs.writeFileSync(file, Buffer.from(await got.arrayBuffer()));
  }
  return { type: file.endsWith('.css') ? 'text/css' : 'text/javascript', body: fs.readFileSync(file).toString('base64') };
}

// Firefox with one tab; `folder` is for its profile, and `errors` has what went wrong in the page
async function browser({ folder, libraries }) {
  const profile = fs.mkdtempSync(path.join(folder, 'firefox-'));
  const pref = ([name, value]) => `user_pref(${JSON.stringify(name)}, ${JSON.stringify(value)});`;
  fs.writeFileSync(path.join(profile, 'user.js'), Object.entries(settings).map(pref).join('\n'));
  const firefox = spawn('firefox', ['--headless', '--no-remote', '--profile', profile, '--remote-debugging-port', '0'],
    { stdio: ['ignore', 'ignore', 'pipe'] });
  const gone = new Promise((done) => firefox.on('exit', done));
  const close = async () => {
    firefox.kill();
    await gone;
    fs.rmSync(profile, { recursive: true, force: true, maxRetries: 5 });
  };
  try { return { ...await tab(await addressOf(firefox), libraries), close }; } catch (e) {
    if (firefox.pid) await close();
    throw e;
  }
}

async function tab(address, libraries) {
  const socket = new WebSocket(address + '/session'), waiting = new Map(), errors = [];
  let asked = 0, context = null;
  await new Promise((done) => { socket.onopen = done; });
  const send = (method, params) => new Promise((done, fail) => {
    waiting.set(++asked, { done, fail });
    socket.send(JSON.stringify({ id: asked, method, params }));
  });
  async function answer({ request, url }) {
    if (!url.startsWith('https://unpkg.com/')) return send('network.failRequest', { request });
    const { type, body } = await library(libraries, url);
    const header = (name, value) => ({ name, value: { type: 'string', value } });
    return send('network.provideResponse', { request, statusCode: 200, reasonPhrase: 'OK', body: { type: 'base64', value: body },
      headers: [header('Access-Control-Allow-Origin', '*'), header('Content-Type', type)] });
  }
  socket.onmessage = ({ data }) => {
    const { id, type, method, params, result, error, message } = JSON.parse(data);
    if (id) {
      const { done, fail } = waiting.get(id);
      waiting.delete(id);
      if (type === 'error') fail(new Error(error + ': ' + message)); else done(result);
    } else if (method === 'log.entryAdded') {
      if (params.level === 'error' && params.source.context === context) errors.push(params.text);
    } else if (method === 'network.beforeRequestSent' && params.isBlocked) answer(params.request).catch((e) => errors.push(e.message));
  };
  await send('session.new', { capabilities: {} });
  await send('session.subscribe', { events: ['log.entryAdded', 'network.beforeRequestSent'] });
  await send('network.addIntercept', { phases: ['beforeRequestSent'],
    urlPatterns: ['unpkg.com', 'tile.openstreetmap.org'].map((hostname) => ({ type: 'pattern', hostname })) });
  context = (await send('browsingContext.getTree', {})).contexts[0].context;
  await send('browsingContext.setViewport', { context, viewport: { width: 1400, height: 850 } });

  // the value of an expression in the page (it is written as JSON, so it may be anything that can be)
  async function js(expression) {
    const got = await send('script.evaluate', { target: { context }, awaitPromise: true,
      expression: `(async () => JSON.stringify(await (${expression})))()` });
    if (got.type === 'exception') throw new Error(got.exceptionDetails.text + ' in ' + expression);
    return got.result.value === undefined ? undefined : JSON.parse(got.result.value);
  }
  async function until(expression, ms = 5000) {
    let why = '';
    for (const end = Date.now() + ms; Date.now() < end; await wait(20)) {
      try { if (await js('Boolean(' + expression + ')')) return; } catch (e) { why = ' (' + e.message + ')'; }
    }
    throw new Error('never: ' + expression + why + (errors.length ? '; ' + errors.join('; ') : ''));
  }
  const pointer = (keys, moves) => send('input.performActions', { context, actions: [
    { type: 'key', id: 'keys', actions: keys }, { type: 'pointer', id: 'mouse', actions: moves }] });
  const moveTo = ([x, y]) => ({ type: 'pointerMove', x: Math.round(x), y: Math.round(y) });
  const shift = '\uE008', pause = { type: 'pause' };
  const press = [{ type: 'pointerDown', button: 0 }, { type: 'pointerUp', button: 0 }];
  return {
    errors, js, until,
    open: (url) => send('browsingContext.navigate', { context, url, wait: 'complete' }),
    reload: () => send('browsingContext.reload', { context, wait: 'complete' }),
    move: (at) => pointer([], [moveTo(at)]),
    click: (at) => pointer([], [moveTo(at), ...press]),
    shiftClick: (at) => pointer([{ type: 'keyDown', value: shift }, pause, pause, pause, { type: 'keyUp', value: shift }], [pause, moveTo(at), ...press]),
    key: (value) => pointer([{ type: 'keyDown', value }, { type: 'keyUp', value }], []),
    async shot(file) {
      fs.writeFileSync(file, Buffer.from((await send('browsingContext.captureScreenshot', { context })).data, 'base64'));
    }
  };
}
module.exports = { browser, wait };
