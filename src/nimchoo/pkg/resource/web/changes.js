// What the scripts of a page do with changes: when to draw again, when to ask, and being told of them by the server.

// a function that is not run again until it is called with something else: it gives what it gave the last time
function onChange(f) {
  let last = null, result;
  return (...args) => {
    if (!last || args.length !== last.length || args.some((a, i) => a !== last[i])) { last = args; result = f(...args); }
    return result;
  };
}

// run a function in a while, in place of the one that is waiting (null: of none); `now()` runs that one at once
function later(ms) {
  let waiting = 0, next = null;
  const now = () => { const f = next; next = null; clearTimeout(waiting); if (f) f(); };
  return Object.assign((f) => { next = f; clearTimeout(waiting); if (f) waiting = setTimeout(now, ms); }, { now });
}

// call `changed()` whenever the database has changed, until it gives true (the page is then being loaded again).  The
// server answers when it has (`/changed`, web/handler.nim); whether that was anything the page shows, `changed` finds
// out.  Only a page that is seen waits.  With no server, for now, or one that cannot say, it asks later, and less and
// less; to one that has another secret (`--new-token`) this page is nobody's, and `lost` is told why
const laterMs = (failures) => Math.min(60000, 3000 * 2 ** failures);
async function follow(command, changed, lost) {
  for (let since = '', failures = 0; ;) {
    try {
      if (document.hidden) await new Promise((seen) => document.addEventListener('visibilitychange', seen, { once: true }));
      const answer = await fetch('/changed?since=' + since);
      if (answer.status === 403) return lost('this page is from before the server was given a new token: run `nch ' + command + '` again');
      if (!answer.ok) throw new Error('HTTP ' + answer.status);
      const stamp = await answer.text();
      if (stamp !== since && await changed()) return;
      since = stamp;
      failures = 0;
    } catch (e) { await new Promise((later) => setTimeout(later, laterMs(failures++))); }
  }
}
