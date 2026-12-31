// The buttons that play the things: play or pause, back to the start, and a slider for how much faster than it was.
// They go in `parent`, show the state they are given (`draw`) and tell what is asked for: `play()`, `back()`,
// `faster(speed)`
function player(parent, { play, back, faster }) {
  const make = (tag, into, props) => into.appendChild(Object.assign(document.createElement(tag), props));
  const drawn = (path) => '<svg viewBox="0 0 12 12" width="12" height="12"><path fill="currentColor" d="' + path + '"/></svg>';
  function button(title, run) {
    const b = make('button', parent, { type: 'button', title });
    b.setAttribute('aria-label', title);
    b.addEventListener('click', run);
    return b;
  }
  const toggle = button('play, or pause (space)', play);
  button('back to the start', back).innerHTML = drawn('M1,1H3V11H1ZM11,1V11L4,6Z');
  const slider = make('input', parent, { type: 'range', min: 0, max: speeds.length - 1, step: 1, title: 'how much faster than it was' });
  slider.setAttribute('aria-label', slider.title);
  slider.addEventListener('input', () => faster(speeds[Number(slider.value)]));
  const said = make('span', parent, {});
  const show = onChange((playing, speed) => {
    toggle.innerHTML = drawn(playing ? 'M2,1H5V11H2ZM7,1H10V11H7Z' : 'M2,1L11,6L2,11Z');
    toggle.setAttribute('aria-pressed', String(playing));
    slider.value = speeds.indexOf(speed);
    said.textContent = speed + '\u00d7';
  });
  return { draw({ playing, speed }) { show(playing, speed); } };
}
