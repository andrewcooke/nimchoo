// the page of the map in a real Firefox, headless, driven by WebDriver BiDi, with no packages: `node drive.mjs URL LIBS`
import { spawn } from 'node:child_process'; import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
export async function browser({ libs = null } = {}) {
  const profile = fs.mkdtempSync(path.join(process.env.TMPDIR || os.tmpdir(), 'nch-ff-'));
  if (process.env.WARM && fs.existsSync(process.env.WARM)) fs.cpSync(process.env.WARM, profile, { recursive: true });
  // (a new profile opens Mozilla's pages in other tabs, and asks its servers for this and that)
  fs.writeFileSync(path.join(profile, 'user.js'), Object.entries({ 'browser.startup.homepage_override.mstone': 'ignore', 'startup.homepage_welcome_url': '', 'browser.startup.page': 0,
    'datareporting.policy.dataSubmissionEnabled': false, 'toolkit.telemetry.enabled': false, 'app.normandy.enabled': false, 'browser.aboutwelcome.enabled': false,
    'network.captive-portal-service.enabled': false, 'network.connectivity-service.enabled': false, 'services.settings.server': 'data:,', 'browser.safebrowsing.update.enabled': false,
    'extensions.getAddons.cache.enabled': false, 'extensions.update.enabled': false, 'app.update.enabled': false, 'browser.newtabpage.enabled': false, 'privacy.trackingprotection.enabled': false,
    'ui.prefersReducedMotion': 1 }).map(([k, v]) => `user_pref(${JSON.stringify(k)}, ${JSON.stringify(v)});`).join('\n'));
  const ff = spawn('firefox', ['--headless', '--no-remote', '--profile', profile, '--remote-debugging-port', '0'], { stdio: ['ignore', 'ignore', 'pipe'] });
  const gone = new Promise((r) => ff.on('exit', r));
  const address = await new Promise((ok, no) => { let t = ''; ff.stderr.on('data', (d) => { t += d; const m = t.match(/BiDi listening on (ws:\S+)/); if (m) ok(m[1]); }); setTimeout(() => no(new Error('no firefox: ' + t)), 30000).unref(); });
  const ws = new WebSocket(address + '/session'); await new Promise((r) => { ws.onopen = r; });
  let n = 0, context = null; const waiting = new Map(), errors = [], refused = [];
  const send = (method, params) => new Promise((ok, no) => { waiting.set(++n, [ok, no]); ws.send(JSON.stringify({ id: n, method, params })); });
  ws.onmessage = (e) => {
    const m = JSON.parse(e.data);
    if (m.id) { const [ok, no] = waiting.get(m.id); waiting.delete(m.id); return m.type === 'error' ? no(new Error(m.error + ': ' + m.message)) : ok(m.result); }
    if (m.method === 'log.entryAdded' && m.params.level === 'error' && m.params.source.context === context) errors.push(m.params.text);
    if (m.method === 'network.beforeRequestSent' && m.params.isBlocked) {
      const url = m.params.request.url, file = libs && path.join(libs, path.basename(new URL(url).pathname)), request = m.params.request.request;
      if (file && fs.existsSync(file)) send('network.provideResponse', { request, statusCode: 200, reasonPhrase: 'OK',
        headers: [['Access-Control-Allow-Origin', '*'], ['Content-Type', file.endsWith('.css') ? 'text/css' : 'text/javascript']].map(([name, value]) => ({ name, value: { type: 'string', value } })),
        body: { type: 'base64', value: fs.readFileSync(file).toString('base64') } }).catch((x) => errors.push(String(x)));
      else { refused.push(url); send('network.failRequest', { request }).catch(() => {}); }
    }
  };
  await send('session.new', { capabilities: {} });
  await send('session.subscribe', { events: ['log.entryAdded', 'network.beforeRequestSent'] });
  await send('network.addIntercept', { phases: ['beforeRequestSent'], urlPatterns: ['unpkg.com', 'tile.openstreetmap.org'].map((hostname) => ({ type: 'pattern', hostname })) });
  context = (await send('browsingContext.getTree', {})).contexts[0].context;
  await send('browsingContext.setViewport', { context, viewport: { width: 1400, height: 850 } });
  const js = async (expression) => {
    const r = await send('script.evaluate', { expression, target: { context }, awaitPromise: true });
    if (r.type === 'exception') throw new Error(r.exceptionDetails.text + ' in ' + expression);
    return r.result.value;
  };
  return {
    errors, refused, js,
    open: (url) => send('browsingContext.navigate', { context, url, wait: 'complete' }),
    reload: () => send('browsingContext.reload', { context, wait: 'complete' }),
    // wait until an expression is true in the page
    async until(expression, ms = 5000) {
      for (const end = Date.now() + ms; ;) {
        let said; try { said = await js('Boolean(' + expression + ')'); } catch (e) { said = e; }
        if (said === true) return;
        if (Date.now() > end) throw new Error('never: ' + expression + (said ? ' (' + said + ')' : '') + '; ' + errors.join('; '));
        await new Promise((r) => setTimeout(r, 20));
      }
    },
    click: (x, y, shift = false) => send('input.performActions', { context, actions: [
      { type: 'key', id: 'k', actions: shift ? [{ type: 'keyDown', value: '\uE008' }, { type: 'pause' }, { type: 'pause' }, { type: 'pause' }, { type: 'keyUp', value: '\uE008' }] : [] },
      { type: 'pointer', id: 'm', actions: [...shift ? [{ type: 'pause' }] : [], { type: 'pointerMove', x: Math.round(x), y: Math.round(y) }, { type: 'pointerDown', button: 0 }, { type: 'pointerUp', button: 0 }] }] }),
    move: (x, y) => send('input.performActions', { context, actions: [{ type: 'pointer', id: 'm', actions: [{ type: 'pointerMove', x: Math.round(x), y: Math.round(y) }] }] }),
    async shot(file) { fs.writeFileSync(file, Buffer.from((await send('browsingContext.captureScreenshot', { context })).data, 'base64')); },
    async close() { ff.kill(); await gone; if (process.env.WARM && !fs.existsSync(process.env.WARM)) fs.cpSync(profile, process.env.WARM, { recursive: true }); fs.rmSync(profile, { recursive: true, force: true, maxRetries: 5 }); }
  };
}
