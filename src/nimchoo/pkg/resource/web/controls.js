// the controls of a page (web/controls.js): a panel over the picture, folded to its first line and opened by a click on
// it (the browser remembers which, as `kept`; at first it is `folded` or not; boxes for all of it are beside that
// line), of boxes to tick.  It goes in `parent`.  Of the panels given the same list `among`, opening one folds the
// others What is said of an item is beside the panel while the mouse is on it.  A name is cut in its middle to the
// width that its place has (names that start alike differ at the end), the start with an ellipsis as the CSS does it
// and the end whole
function controls({ parent = document.body, kept = 'nch-controls', folded = false, among = [] } = {}) {
  const make = (tag, parent, props) => parent.appendChild(Object.assign(document.createElement(tag), props));
  const panel = make('div', parent, { className: 'controls' });
  const top = make('div', panel, { className: 'top' });
  const head = make('button', top, { className: 'head', type: 'button' });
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
  let title = '', listed = null, whole = null;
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
  head.addEventListener('click', () => {
    if (folded) for (const other of among) if (other !== fold) other(true);
    fold(!folded);
  });
  // a row with a box; `summary` is what is said of it
  function item(parent, summary, on) {
    const row = make('div', parent, { className: 'item' });
    row.addEventListener('mouseenter', () => say(row, summary));
    row.addEventListener('mouseleave', () => say(null, ''));
    return { row, input: make('input', row, { type: 'checkbox', checked: on }) };
  }
  return {
    // a box for each of the things of a kind ({ id, name, label }: its name, and all there is to say of it), ticked if
    // its number is not in `off` (a Set), in place of those listed before, and `changed(off)` when they are others; how
    // many are ticked is the panel's first line (the name of the only one, if ticked, but not with `apply`: what kind
    // it is would not be said).  One with a `colour` has it beside its box.  A click on a name is one on its box.
    // `over(thing)`: the mouse is over it (null: over none).  With three or more, a box in the title's row is for all
    // of them (a dash: some are ticked). `wholeEnd` is how much of the end of a name is always seen.  With an `apply`
    // ({ on, changed }) a box beside that says whether what is ticked is used: `changed(on)`
    things(name, things, unticked, changed, { wholeEnd, over = () => {}, apply = null } = {}) {
      if (listed) { listed.remove(); whole.remove(); }
      say(null, '');
      listed = make('section', body, {});
      whole = make('div', top, { className: 'whole' });
      const list = make('div', listed, { className: 'long' });
      const inputs = new Map(), off = new Set(things.filter((t) => unticked.has(t.id)).map((t) => t.id));
      const every = things.length > 2 ? document.createElement('input') : null;
      const count = () => {
        const n = things.length - off.size;
        if (every) {
          every.checked = n === things.length;
          every.indeterminate = n > 0 && n < things.length;
        }
        title = things.length === 1 && n === 1 && !apply ? things[0].name : n + ' of ' + things.length + ' ' + name;
        show();
      };
      const tick = (on) => {
        for (const t of things) {
          inputs.get(t).checked = on(t);
          if (on(t)) off.delete(t.id); else off.add(t.id);
        }
        count();
        changed(new Set(off));
      };
      if (every) {
        Object.assign(every, { type: 'checkbox', title: 'all or none' });
        every.setAttribute('aria-label', 'all ' + name);
        every.addEventListener('change', () => { const on = every.checked; tick(() => on); });
        make('label', whole, {}).append(every, 'all');
      }
      if (apply) {
        const used = make('input', make('label', whole, {}), { type: 'checkbox', checked: apply.on });
        used.after('apply');
        used.addEventListener('change', () => apply.changed(used.checked));
      }
      for (const t of things) {
        const i = item(list, t.label, !off.has(t.id));
        inputs.set(t, i.input);
        if (t.colour) make('span', i.row, { className: 'colour' }).style.background = t.colour;
        i.row.addEventListener('mouseenter', () => over(t));
        i.row.addEventListener('mouseleave', () => over(null));
        i.input.setAttribute('aria-label', t.label);
        const name = make('button', i.row, { type: 'button' });
        named(name, t.name, wholeEnd);
        name.addEventListener('click', () => i.input.click());
        i.input.addEventListener('change', () => tick((o) => (o === t ? i.input.checked : !off.has(o.id))));
      }
      count();
    }
  };
}
