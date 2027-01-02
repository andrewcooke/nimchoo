// Numbers as the axes of a drawing have them.

// a time: h:mm:ss, or m:ss
function seconds(v) {
  const s = Math.round(Math.abs(v)), two = (n) => String(n).padStart(2, '0');
  return (v < 0 ? '-' : '') + (s >= 3600 ? Math.floor(s / 3600) + ':' + two(Math.floor(s / 60) % 60) : Math.floor(s / 60)) + ':' + two(s % 60);
}
const written = (v, unit) => (unit === 's' ? seconds(v) : v.toFixed(unit === 'km' ? 2 : 1) + unit);
// the round numbers from a to b, about `n` of them (times: round in minutes and hours)
function ticks(a, b, n, unit) {
  const least = (b - a) / Math.max(1, n);
  const power = Math.pow(10, Math.floor(Math.log10(least)));
  let step = [1, 2, 5, 10].map((m) => m * power).find((s) => s >= least * 0.999);
  if (unit === 's') step = [1, 2, 5, 10, 30, 60, 120, 300, 600, 1800, 3600, 7200, 18000, 36000].find((s) => s >= least) || 86400;
  const digits = Math.max(0, -Math.floor(Math.log10(step) + 1e-9));
  const all = [];
  for (let k = Math.ceil(a / step - 1e-9); k * step <= b + step * 1e-9; k++)
    all.push({ at: k * step, text: unit === 's' ? seconds(k * step) : (k * step).toFixed(digits) });
  return all;
}
