// text as it is looked for: without its capitals, its accents and its subscripts
const plainly = (text) => text.normalize('NFKD').replace(/\p{M}/gu, '').toLowerCase();
// a list of boxes to tick: a panel over the picture, folded to its first line and opened by a click on
// it (the browser remembers which, as `kept`; at first it is `folded` or not; boxes for all of it are beside that
// line), of boxes to tick.  It goes in `parent`.  Of the panels given the same list `among`, opening one folds the
// others.  What is said of an item is beside the panel while the mouse is on it.  A name is cut in its middle to the
// width that its place has (names that start alike differ at the end), the start with an ellipsis as the CSS does it
// and the end whole
function controls({ parent, kept, folded = false, among }) {
  const make = (tag, parent, props) => parent.appendChild(Object.assign(document.createElement(tag), props));
  const panel = make('div', parent, { className: 'controls' });
  const top = make('div', panel, { className: 'top' });
  const head = make('button', top, { className: 'head', type: 'button' });
  // what is typed here leaves only what has it, in its name or in what is said of it; Return ticks
  // those and no others, and Esc leaves the boxes as they are; both list all again.  It is seen only
  // while it is typed in or holds something (the CSS knows that by the placeholder)
  const search = make('input', make('div', panel, { className: 'search', textContent: '/' }), { type: 'search', placeholder: ' ' });
  search.setAttribute('aria-label', 'search');
  const body = make('div', panel, { className: 'body' });
  const said = make('div', document.body, { className: 'controls-said', hidden: true });
  // a name, cut to the room there is: in its middle, as `wholeEnd` letters of its end are always seen (0: at its end)
  function named(parent, text, wholeEnd = 14) {
    const letters = [...text], from = letters.length - Math.min(wholeEnd, letters.length >> 1);
    const name = make('span', parent, { className: 'name' });
    make('span', name, { className: 'start', textContent: letters.slice(0, from).join('') });
    make('span', name, { textContent: letters.slice(from).join('') });
  }
  function say(row, text) {
    said.hidden = !text;
    if (!text) return;
    said.textContent = text;
    const p = panel.getBoundingClientRect();
    said.style.right = (document.documentElement.clientWidth - p.left + 6) + 'px';
    said.style.maxWidth = Math.max(0, p.left - 30) + 'px';
    said.style.top = Math.max(0, Math.min(row.getBoundingClientRect().top, innerHeight - said.offsetHeight)) + 'px';
  }
  body.addEventListener('scroll', () => say(null, ''), { capture: true });
  let title = '', listed = null, whole = null, found = [], find = () => {}, choose = () => {};
  search.addEventListener('input', () => find());
  function clear() { search.value = ''; find(); search.blur(); }
  search.addEventListener('keydown', (e) => {
    if (e.key === 'Enter' && search.value.trim()) choose(found);
    if (e.key === 'Escape' || e.key === 'Enter') clear();
  });
  try { folded = (localStorage.getItem(kept) || (folded ? 'folded' : 'open')) === 'folded'; } catch (e) { /* (no storage) */ }
  function show() {
    panel.classList.toggle('folded', folded);
    head.setAttribute('aria-expanded', String(!folded));
    head.textContent = (folded ? '\u25b8 ' : '\u25be ');
    named(head, title);
  }
  function fold(to) {
    if (folded === to) return;
    folded = to;
    try { localStorage.setItem(kept, folded ? 'folded' : 'open'); } catch (e) { /* (no storage) */ }
    show();
  }
  among.push(fold);
  function open() {
    for (const other of among) if (other !== fold) other(true);
    fold(false);
  }
  head.addEventListener('click', () => { if (folded) open(); else fold(true); });
  // a row with a box; `summary` is what is said of it
  function item(parent, summary, on) {
    const row = make('div', parent, { className: 'item' });
    row.addEventListener('mouseenter', () => say(row, summary));
    row.addEventListener('mouseleave', () => say(null, ''));
    return { row, input: make('input', row, { type: 'checkbox', checked: on }) };
  }
  return {
    isOpen: () => !folded,
    // open it, to type what to look for
    search() { open(); search.focus(); search.select(); },
    // all of it is listed again
    clear,
    // a box for each of the things of a kind ({ id, name, label }: its name, and all there is to say of it), ticked if
    // its number is not in `off` (a Set), in place of those listed before, and `changed(off)` when they are others; how
    // many are ticked is the panel's first line (the name of the only one, if ticked, but not with `apply`: what kind
    // it is would not be said).  One with a `colour` has it beside its box.  A click on a name is one on its box.
    // `over(thing)`: the mouse is over it (null: over none).  With three or more they can be searched, and a box in the
    // title's row is for all of those found (a dash: some are ticked).  `wholeEnd` is how much of the end of a name is
    // always seen.  With `only` ({ name, title, which }) a button beside that ticks those that `which()` gives and no
    // others (if there are any).  With an `apply` ({ on, changed }) a box beside that says whether what is ticked is
    // used: `changed(on)`
    things(name, things, unticked, changed, { wholeEnd, over = () => {}, only = null, apply = null } = {}) {
      if (listed) { listed.remove(); whole.remove(); }
      say(null, '');
      listed = make('section', body, {});
      whole = make('div', top, { className: 'whole' });
      const list = make('div', listed, {});
      const rows = new Map(), off = new Set(things.filter((t) => unticked.has(t.id)).map((t) => t.id));
      const every = things.length > 2 ? document.createElement('input') : null;
      found = things;
      const count = () => {
        const n = things.length - off.size;
        if (every) {
          const on = found.filter((t) => !off.has(t.id)).length;
          every.checked = on > 0 && on === found.length;
          every.indeterminate = on > 0 && on < found.length;
        }
        title = things.length === 1 && n === 1 && !apply ? things[0].name : n + ' of ' + things.length + ' ' + name;
        show();
      };
      const tick = (on) => {
        for (const t of things) {
          rows.get(t).input.checked = on(t);
          if (on(t)) off.delete(t.id); else off.add(t.id);
        }
        count();
        changed(new Set(off));
      };
      if (every) {
        Object.assign(every, { type: 'checkbox', title: 'all of those listed, or none' });
        every.setAttribute('aria-label', 'all ' + name);
        every.addEventListener('change', () => { const on = every.checked, some = new Set(found); tick((t) => (some.has(t) ? on : !off.has(t.id))); });
        make('label', whole, {}).append(every, 'all');
        if (only) make('button', whole, { type: 'button', textContent: only.name, title: only.title }).addEventListener('click', () => choose(only.which()));
      }
      if (apply) {
        const used = make('input', make('label', whole, {}), { type: 'checkbox', checked: apply.on });
        used.after('apply');
        used.addEventListener('change', () => apply.changed(used.checked));
      }
      for (const t of things) {
        const i = item(list, t.label, !off.has(t.id));
        rows.set(t, i);
        if (t.colour) make('span', i.row, { className: 'colour' }).style.background = t.colour;
        i.row.addEventListener('mouseenter', () => over(t));
        i.row.addEventListener('mouseleave', () => over(null));
        i.input.setAttribute('aria-label', t.label);
        const name = make('button', i.row, { type: 'button' });
        named(name, t.name, wholeEnd);
        name.addEventListener('click', () => i.input.click());
        i.input.addEventListener('change', () => tick((o) => (o === t ? i.input.checked : !off.has(o.id))));
      }
      const texts = every && things.map((t) => plainly(t.name + '\n' + t.label));
      search.hidden = !every;
      if (!every) search.value = '';
      find = () => {
        const wanted = plainly(search.value.trim());
        found = wanted ? things.filter((t, i) => texts[i].includes(wanted)) : things;
        const some = new Set(found);
        for (const [t, { row }] of rows) row.classList.toggle('unfound', !some.has(t));
        count();
      };
      choose = (those) => { const some = new Set(those); if (some.size) tick((t) => some.has(t)); };
      find();
    }
  };
}
