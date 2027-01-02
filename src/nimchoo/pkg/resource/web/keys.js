// The keys of a page, and what the mouse does on it: listed in the box `help` by `?`, until any key or a click closes
// it (as in the window of `nch`).  Each is { part, key, does }: a heading, what is pressed or done, and what for; those
// with a `run` are the keys
const keyNames = { ' ': 'space', Escape: 'Esc' };             // (the others are called what they are)
function keysOf(help, keys) {
  for (const part of new Set(keys.map((k) => k.part))) {
    help.append(Object.assign(document.createElement('h2'), { textContent: part }));
    for (const k of keys) if (k.part === part) help.append(
      Object.assign(document.createElement('kbd'), { textContent: k.key }), Object.assign(document.createElement('span'), { textContent: k.does }));
  }
  document.addEventListener('pointerdown', () => { help.hidden = true; }, true);
  document.addEventListener('keydown', (e) => {
    if (['Shift', 'Control', 'Alt', 'Meta'].includes(e.key) || e.target.type === 'search') return; // (that is typed in it)
    if (!help.hidden) { help.hidden = true; if (e.key === '?' || e.key === 'Escape') return; }
    const key = keyNames[e.key] || e.key, k = keys.find((one) => one.key === key && (one.run || key === '?'));
    if (key === 'space' && ['BUTTON', 'INPUT', 'A'].includes(e.target.tagName)) return; // (it presses that)
    if (!k || e.ctrlKey || e.metaKey || e.altKey || (e.target.tagName === 'SELECT' && e.key !== '?')) return; // (a letter chooses in a list)
    e.preventDefault();                                           // (`/` is the browser's own search)
    if (k.run) k.run(); else help.hidden = false;
  });
}
