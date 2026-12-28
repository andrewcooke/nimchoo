  // the controls of a page (web/controls.js): a panel over the picture, folded to its first line and opened by a click on it
  // (the browser remembers which), of sections: boxes to tick, or one of several to choose, and a hint at the end
  function controls() {
    const make = (tag, parent, props) => parent.appendChild(Object.assign(document.createElement(tag), props));
    const panel = make('div', document.body, { className: 'controls' });
    const head = make('button', panel, { className: 'head', type: 'button' });
    const body = make('div', panel, { className: 'body' });
    const hint = make('div', body, { className: 'hint' });
    let title = '';
    let folded = false;
    try { folded = localStorage.getItem('nch-controls') === 'folded'; } catch (e) { /* (no storage) */ }
    function show() {
      panel.classList.toggle('folded', folded);
      head.setAttribute('aria-expanded', String(!folded));
      head.textContent = (folded ? '\u25b8 ' : '\u25be ') + title;
    }
    head.addEventListener('click', () => {
      folded = !folded;
      try { localStorage.setItem('nch-controls', folded ? 'folded' : 'open'); } catch (e) { /* (no storage) */ }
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
      // a box for each of the things the page is of ({ label, shown }), all or none of them, and only the one whose name is
      // clicked on; how many are ticked is the panel's first line.  `most`: with more things than that there is no `all`
      things(name, things, changed, most = Infinity) {
        const { s, h } = section(name);
        const list = make('div', s, { className: 'long' });
        const inputs = new Map();
        const count = () => {
          const n = things.filter((t) => t.shown).length;
          this.title(things.length === 1 && n === 1 ? things[0].label : n + ' of ' + things.length + ' ' + name);
        };
        const tick = (on) => {
          for (const t of things) { t.shown = on(t); inputs.get(t).checked = t.shown; }
          count();
          changed();
        };
        const button = (parent, text, title, on) => make('button', parent, { type: 'button', textContent: text, title })
          .addEventListener('click', () => tick(on));
        if (things.length > 1) {
          if (things.length <= most) button(h, 'all', 'tick every one', () => true);
          button(h, 'none', 'tick none', () => false);
        }
        for (const t of things) {
          const i = item(list, 'checkbox', '', t.label, '', t.shown);
          inputs.set(t, i.input);
          i.input.setAttribute('aria-label', t.label);
          button(i.row, t.label, 'only this one', (other) => other === t);
          i.input.addEventListener('change', () => tick((o) => (o === t ? i.input.checked : o.shown)));
        }
        count();
      }
    };
  }
