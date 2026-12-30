  // the controls of a page (web/controls.js): a panel over the picture, folded to its first line and opened by a click on it
  // (the browser remembers which, as `kept`; at first it is `folded` or not), of sections: boxes to tick, or one of several to
  // choose, and a hint at the end.  It goes in `parent`.  Of the panels given the same list `among`, opening one folds the others
  function controls({ parent = document.body, kept = 'nch-controls', folded = false, among = [] } = {}) {
    const make = (tag, parent, props) => parent.appendChild(Object.assign(document.createElement(tag), props));
    const panel = make('div', parent, { className: 'controls' });
    const head = make('button', panel, { className: 'head', type: 'button' });
    const body = make('div', panel, { className: 'body' });
    const hint = make('div', body, { className: 'hint' });
    let title = '', colour = null, listed = null;
    try { folded = (localStorage.getItem(kept) || (folded ? 'folded' : 'open')) === 'folded'; } catch (e) { /* (no storage) */ }
    function show() {
      panel.classList.toggle('folded', folded);
      head.setAttribute('aria-expanded', String(!folded));
      head.textContent = (folded ? '\u25b8 ' : '\u25be ') + title;
      if (colour) make('span', head, { className: 'colour' }).style.background = colour;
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
    function section(name) {
      const s = make('section', body, {});
      body.append(hint); // (always the last)
      return { s, h: make('h2', s, { textContent: name }) };
    }
    // a box or a round one, and its text
    function item(parent, type, group, name, summary, on) {
      const row = make('div', parent, { className: 'item', title: summary || '' });
      const id = 'control-' + (controls.items = (controls.items || 0) + 1);
      const input = make('input', row, { type, name: group, id, checked: on });
      return { row, input, text: () => make('label', row, { htmlFor: id, textContent: name }) };
    }
    return {
      // its first line, and a colour to show there
      title: (t, c = null) => { title = t; colour = c; show(); },
      hint: (t) => { hint.textContent = t; },
      // a box for each of the frames ({ name, summary, shown, and perhaps swatches, the colours it is drawn in }): `changed(frame)` once its `shown` is as ticked
      frames(frames, changed) {
        const { s } = section('frames');
        for (const f of frames) {
          const i = item(s, 'checkbox', '', f.name, f.summary, f.shown);
          i.text();
          for (const c of f.swatches || []) make('span', i.row, { className: 'colour' }).style.background = c;
          f.row = i.row;
          i.input.addEventListener('change', () => { f.shown = i.input.checked; changed(f); });
        }
      },
      // one of several ({ name }), the one that is `chosen`
      choice(name, choices, chosen, changed) {
        const { s } = section(name);
        for (const c of choices) {
          const i = item(s, 'radio', name, c.name, '', c === chosen);
          i.text();
          i.input.addEventListener('change', () => changed(c));
        }
      },
      // a box for each of the things of a kind ({ short, label, shown }: its name, and all of it with the mouse on it), in place of
      // those listed before; how many are ticked is the panel's first line, with the `colour` of the kind.  One with a `colour` has
      // it beside its box.  A click on a name ticks only that one, or is `choose(thing)`.  `over(thing)`: the mouse is over it (null:
      // over none).  With three or more, a box above is for all of them (a dash: some are ticked); with more than `most` it only
      // unticks
      things(name, things, changed, { most = Infinity, over = () => {}, choose = null, colour = null } = {}) {
        if (listed) listed.remove();
        const { s, h } = section('');
        listed = s;
        const list = make('div', s, { className: 'long' });
        const inputs = new Map();
        const every = things.length > 2 ? document.createElement('input') : null;
        const count = () => {
          const n = things.filter((t) => t.shown).length;
          if (every) {
            every.checked = n === things.length;
            every.indeterminate = n > 0 && n < things.length;
            every.disabled = n === 0 && things.length > most;
          }
          this.title(things.length === 1 && n === 1 ? things[0].short : n + ' of ' + things.length + ' ' + name, colour);
        };
        const tick = (on) => {
          for (const t of things) { t.shown = on(t); inputs.get(t).checked = t.shown; }
          count();
          changed();
        };
        if (every) {
          Object.assign(every, { type: 'checkbox', title: things.length > most ? 'none' : 'all or none' });
          every.setAttribute('aria-label', 'all ' + name);
          every.addEventListener('change', () => { const on = every.checked && things.length <= most; tick(() => on); });
          make('label', h, {}).append(every, 'all');
        } else h.remove();
        for (const t of things) {
          const i = item(list, 'checkbox', '', t.short, t.label, t.shown);
          inputs.set(t, i.input);
          if (t.colour) make('span', i.row, { className: 'colour' }).style.background = t.colour;
          i.row.addEventListener('mouseenter', () => over(t));
          i.row.addEventListener('mouseleave', () => over(null));
          i.input.setAttribute('aria-label', t.label);
          make('button', i.row, { type: 'button', textContent: t.short })
            .addEventListener('click', () => (choose ? choose(t) : tick((other) => other === t)));
          i.input.addEventListener('change', () => tick((o) => (o === t ? i.input.checked : o.shown)));
        }
        count();
      }
    };
  }
