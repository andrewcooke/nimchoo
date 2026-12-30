// the names a script uses that nothing defines, those defined that nothing uses, and those that hide another: `node --expose-internals names.js SCRIPT GLOBAL...`
const fs = require('fs'), acorn = require('internal/deps/acorn/acorn/dist/acorn');
const src = fs.readFileSync(process.argv[2], 'utf8'), known = new Set(process.argv.slice(3));
const tree = acorn.parse(src, { ecmaVersion: 'latest', locations: true });
const said = [];
const scope = (up, fn = false) => ({ up, fn, names: new Map() });
const def = (s, id) => { for (let o = s.up; o; o = o.up) if (o.names.has(id.name)) said.push([id.loc.start.line, 'hides another: ' + id.name]); if (!s.names.has(id.name)) s.names.set(id.name, { id, used: 0 }); };
const pattern = (p, f) => { if (!p) return; switch (p.type) {
  case 'Identifier': return f(p); case 'ObjectPattern': return p.properties.forEach((q) => pattern(q.type === 'RestElement' ? q.argument : q.value, f));
  case 'ArrayPattern': return p.elements.forEach((q) => pattern(q, f)); case 'RestElement': return pattern(p.argument, f); case 'AssignmentPattern': return pattern(p.left, f); } };
const uses = [], all = [];
function declare(nodes, s) { for (const n of nodes) { if (!n) continue; if (n.type === 'VariableDeclaration') n.declarations.forEach((d) => pattern(d.id, (id) => def(s, id))); if (n.type === 'FunctionDeclaration') def(s, n.id); } }
function walk(n, s) {
  if (!n || typeof n !== 'object') return; if (Array.isArray(n)) return n.forEach((x) => walk(x, s)); if (!n.type) return;
  if (/Function/.test(n.type)) { const t = scope(s, true); all.push(t); n.params.forEach((p) => { pattern(p, (id) => def(t, id)); defaults(p, t); }); if (n.body.type === 'BlockStatement') { declare(n.body.body, t); return walk(n.body.body, t); } return walk(n.body, t); }
  if (n.type === 'Program' || n.type === 'BlockStatement') { const t = scope(s); all.push(t); declare(n.body, t); return walk(n.body, t); }
  if (/^For/.test(n.type)) { const t = scope(s); all.push(t); declare([n.init, n.left], t); for (const k of ['init', 'left', 'right', 'test', 'update', 'body']) walk(n[k], t); return; }
  if (n.type === 'CatchClause') { const t = scope(s); all.push(t); pattern(n.param, (id) => def(t, id)); return walk(n.body, t); }
  if (n.type === 'VariableDeclarator') { defaults(n.id, s); return walk(n.init, s); }
  if (n.type === 'Identifier') return uses.push([n, s]);
  if (n.type === 'MemberExpression') { walk(n.object, s); if (n.computed) walk(n.property, s); return; }
  if (n.type === 'Property') { if (n.computed) walk(n.key, s); return walk(n.value, s); }
  for (const k of Object.keys(n)) if (k !== 'loc') walk(n[k], s);
}
function defaults(p, s) { if (!p) return; if (p.type === 'AssignmentPattern') { walk(p.right, s); defaults(p.left, s); } if (p.type === 'ObjectPattern') p.properties.forEach((q) => defaults(q.value || q.argument, s)); if (p.type === 'ArrayPattern') p.elements.forEach((q) => defaults(q, s)); }
walk(tree, null);
for (const [id, s] of uses) { let o = s; while (o && !o.names.has(id.name)) o = o.up; if (o) o.names.get(id.name).used++; else if (!known.has(id.name)) said.push([id.loc.start.line, 'not defined: ' + id.name]); }
for (const s of all) for (const [name, d] of s.names) if (!d.used) said.push([d.id.loc.start.line, 'not used: ' + name]);
said.sort((a, b) => a[0] - b[0]).forEach(([l, w]) => console.log(l + ': ' + w)); process.exit(said.length ? 1 : 0);
