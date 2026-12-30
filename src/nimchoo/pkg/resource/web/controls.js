  // the controls of a page (web/controls.js): a panel over the picture, folded to its first line and opened by a click on it
  // (the browser remembers which, as `kept`; at first it is `folded` or not), of sections: boxes to tick, or one of several to
  // choose, and a hint at the end.  It goes in `parent`; as a `column` it is beside the picture, not over it, and always open
  // (`parent` is a row: `display: flex`), headed by its sections
  function controls({ parent = document.body, kept = 'nch-controls', folded = false, column = false } = {}) {
    const make = (tag, parent, props) => parent.appendChild(Object.assign(document.createElement(tag), props));
    const panel = make('div', parent, { className: 'controls' + (column ? ' column' : '') });
    const head = make('button', panel, { className: 'head', type: 'button' });
    const body = make('div', panel, { className: 'body' });
    const hint = make('div', body, { className: 'hint' });
    let title = '';
    if (column) head.remove();
    else try { folded = (localStorage.getItem(kept) || (folded ? 'folded' : 'open')) === 'folded'; } catch (e) { /* (no storage) */ }
    function show() {
      panel.classList.toggle('folded', folded);
      head.setAttribute('aria-expanded', String(!folded));
      head.textContent = (folded ? '\u25b8 ' : '\u25be ') + title;
    }
    head.addEventListener('click', () => {
      folded = !folded;
      try { localStorage.setItem(kept, folded ? 'folded' : 'open'); } catch (e) { /* (no storage) */ }
      show();
    });
    function section(name) {
      const s = make('section', body, {});
      body.append(hint); // (always the last)
      return { s, h: make('h2', s, { textContent: name }) };
    }
    // a box or a round one, and its text
    function item(parent, type, group, name, summary, on) {
      const row = make('div', parent, { className: 'item', title: summary || '' });
      const id = 'control-' + document.querySelectorAll('.controls input').length;
      const input = make('input', row, { type, name: group, id, checked: on });
      return { row, input, text: () => make('label', row, { htmlFor: id, textContent: name }) };
    }
    return {
      title: (t) => { title = t; show(); },
      hint: (t) => { hint.textContent = t; },
      // a box for each of the frames ({ name, summary, shown }): `changed(frame)` once its `shown` is as ticked
      frames(frames, changed) {
        const { s } = section('frames');
        for (const f of frames) {
          const i = item(s, 'checkbox', '', f.name, f.summary, f.shown);
          i.text();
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
      // a box for each of the things the page is of ({ short, label, shown }: its name, and all of it with the mouse on it), and
      // only the one whose name is clicked on; how many are ticked is the panel's first line, or the heading in a column.  One with a `colour` has it beside its box.  `over(thing)`: the mouse is over it
      // (null: over none).  With three or more, a box beside the heading is for all of them (a dash: some are ticked); with more
      // than `most` it only unticks
      things(name, things, changed, { most = Infinity, over = () => {} } = {}) {
        const { s, h } = section(name);
        const said = h.appendChild(document.createElement('span'));
        if (column) h.firstChild.remove();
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
          const counted = n + ' of ' + things.length + ' ' + name;
          if (column) said.textContent = counted; else this.title(things.length === 1 && n === 1 ? things[0].label : counted);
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
          h.prepend(every);
        }
        for (const t of things) {
          const i = item(list, 'checkbox', '', t.short, t.label, t.shown);
          inputs.set(t, i.input);
          if (t.colour) make('span', i.row, { className: 'colour' }).style.background = t.colour;
          i.row.addEventListener('mouseenter', () => over(t));
          i.row.addEventListener('mouseleave', () => over(null));
          i.input.setAttribute('aria-label', t.label);
          make('button', i.row, { type: 'button', textContent: t.short })
            .addEventListener('click', () => tick((other) => other === t));
          i.input.addEventListener('change', () => tick((o) => (o === t ? i.input.checked : o.shown)));
        }
        count();
      }
    };
  }
