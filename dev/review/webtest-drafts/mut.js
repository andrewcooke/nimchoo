// mutate the page: node mut.js IN OUT N
const fs=require('fs'); let t=fs.readFileSync(process.argv[2],'utf8');
const M={
 clicks:['const dark = sector ? [sector] : [...mine.values()];','const dark = [];'],
 faint:['standing = some.length ? drawPlaces(some) : null;','standing = applied.size ? drawPlaces(some) : null;'],
 hairpin:['return far(a.before, b.before) + far(a.after, b.after) < 0.577 * (far(a.before, b.after) + far(a.after, b.before));','return a.east * b.east + a.north * b.north > 0.5;'],
 stale:['        p.data = null;\n',''],
 pane:["map.createPane('discs').style.pointerEvents = 'none';","map.createPane('discs');"],
 eval:['function draw() {\n    paths','function draw() {\n    eval("1");\n    paths'],
 typo:['const from = got;\n        linesOf(timeName)','const from = got; clock = 1; undefinedName();\n        linesOf(timeName)'],
 key:["for (const { id, kind, name, gates, on } of places)","for (const { id, kind, name, gates, stretches: on } of places)"],
 order:["const lists = document.getElementById('lists'), oneOpen = [];","under.load(); const lists = document.getElementById('lists'), oneOpen = [];"],
 noview:["map.setView(...(view ? [[view[0], view[1]], view[2]] : [[0, 0], 2]));",""],
 reload:["return location.reload();","return;"],
 css:["#over {","#over { pointer-events: auto !important;"],
};
if(process.argv[4]==='list'){console.log(Object.keys(M).join(' '));process.exit()}
const [a,b]=M[process.argv[4]]; if(!t.includes(a)){console.log('NO MATCH',process.argv[4]);process.exit(2)} fs.writeFileSync(process.argv[3],t.replace(a,()=>b));
