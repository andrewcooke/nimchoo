# Themes: rules that nest, and values worked out from others (the design, 2026-12-04)

Built (2026-12-04), the five steps below in one, with these differences from what is written further down:

* **`nch --drop-on-tie SIDE`** (`inner`, the default, or `outer`) says which end of the stack a tie drops, so that the author can compare
  the two (decided 2026-12-04, while building: with the outer style winning, `alt fg=...` takes the colour of every
  styled word of an alternate row).  To be removed, or moved into the theme, once decided (TODO.md).
* **`alt` still gives `fg`** in the built-in dark theme, as `alt-default` did (the author: "leave alt as is"), so the
  ties it makes show.  Giving `alt` a background instead was discussed as the likely better design.
* **A selector given twice is an error whatever it gives** (simpler than "for the same property").
* **Any well-formed name is accepted**, not only those the program uses: the shades' names come from packages that
  `core` cannot see.
* **No test of the built-in themes' ties yet**: the tests draw without colour, so no tie is met.  The stacks to test
  come from the log after some use.
* `tools/look.nim` lists the ties met by its lines like nch's, and by text given (`--drop-outer` for the other side).

Ties met at once with the built-in dark theme: `alt+hide` (activities), `select+gold`, `select+silver`, `select+bronze`
(summary), `em+hide`, `select+hide` (look's lines).

## Why

Two kinds of change to the theme (`core/theme.nim`, `packages/ui/*.theme`):

* **Make what exists regular and more general.**  Today only `.fg` and `.bg` can be referred to; `v(COLOUR, GAMMA)` is
  the one calculation; alternate rows are a prefix trick (`alt-X`, made from X unless the theme says otherwise); the
  shades' stops are named `NAME-F`, with a fallback to `default-F` whose name suggests the `default` style's colour, which it
  is not.
* **Nested selectors, as in CSS**: a rule for text inside two styles at once (`select+em`).  The alternative, values
  worked out from the "current style" while text is drawn, was rejected by the author as too complex.

## The file

* One rule per line: a selector, then any of `fg=`, `bg=`, `weight=bold|normal|dim`, `underline=`, `italic=`,
  `reverse=` (as now).  What a rule leaves out it does not touch: the text keeps it from what is around it.
* **The line with no name** is the base: how text looks when nothing else says otherwise.  It replaces `default`.  In a
  reference its name is empty: `.fg` is its foreground.
* **A selector** is names joined by `+`, in any order: `select+em` matches text inside both, `<select <em ...>>` or
  `<em <select ...>>`.  `a+b` and `b+a` are the same selector: a theme that gives a property in both is refused.
* **A name may be a number from 0 to 1**: a stop of a scale (below).  `0`, `0.5`, `fitness+1`, `alt+0.25`.  `-` is
  free for names again.
* **`alt`** is an ordinary style.  A table's alternate rows are wrapped in it (`line.alternated`), so `alt fg=...`
  replaces `alt-default`, and `alt+code fg=...` replaces `alt-code`.  Alone it may have properties or none.
* No style is named `r`, `g`, `b`, `h`, `s` or `v` (the components, below).

## Values

* **A reference** is a selector and a property: `code.fg`, `.weight`, `(select+em).bg`.  A compound is always in
  parentheses, inside braces and out, so that a reference is written one way (inside braces `d+e.f` would be `d` plus
  `e.f`).  A reference is worked out once, when the theme is read: the stack of its names drawn as below.  A
  reference whose answer needs a tie broken (below) is an error: the selector means the same in any order, so its
  answer must not depend on one.  A reference to a stop is an error.
* **A colour `#rrggbb`** has the components `r g b h s v`, each from 0 to 1: `code.fg.s`.  The terminal's colours
  (`terminal`, `red` ...) have none: a component of one is an error.
* **`COLOUR{...}`** is a colour worked out from another: `foo.fg{v=v^2,h=h+0.1}`, `#a0a0c0{s=bar.fg.v}`,
  `foo.fg{s=bar.fg.v,r=b,s=r}`.  The bare words inside the braces are the colour's own components; the assignments are
  made left to right, each seeing the ones before (setting `r` changes `h s v`).  `v(COLOUR, GAMMA)` goes: it is
  `COLOUR{v=v^GAMMA}`.
* **Arithmetic** is ordinary: `^`, then `*` `/`, then `+` `-`, with parentheses and literal numbers; the steps inside a
  calculation are not clipped (`v=v*2-0.5` works).  **The assignment keeps the value in range**: `h` wraps (modulo 1:
  hue is a circle) and `r g b s v` are clipped to [0,1].  The author first proposed addition modulo 1 for every
  component; that is wrong for all but hue (`v=v+0.1` on v = 0.95 gives 0.05: nearly white becomes nearly black).
* The colour inside the braces is kept as floats and rounded once, at the end.  On a grey `h` is 0 and changing it does
  nothing until something sets `s`: a trap for the author, not an error.
* A value may contain spaces inside its braces: the line is no longer simply split at spaces.

## Drawing

A span is drawn with its stack of style names, outermost first (`line.Span.styles`, as now).  For **each property**
separately (fg, bg, weight ...):

1. the candidates are the rules that set the property and whose names are all in the stack;
2. **the one with the most names wins** (`foo+bar+baz` over `foo+bar` over `foo`);
3. if no one rule wins, **the innermost name is dropped from the stack** and the search starts again; with the stack
   empty, the base decides.

Per property, not for the whole look: a `select+code` that sets only `fg` must not lose `code`'s `weight`.

**Scales.**  A number in the stack (`<fitness <0.37 ...>>`) draws from the stops whose other names are all in the
stack, the set with the most names (`fitness+0` ... before `0` ...); a tie between sets is stripped like any other.
Colours are interpolated in HSV (`between`) between the stops either side; the other properties are the lower
stop's.  A scale has stops at 0 and 1, and each of its stops sets the same properties (checked when read, as now).
`0` ... `1` is the scale for any shade without its own, which is what `default-0` ... `default-1` were.

## Ties

* `render` stays pure: it returns, with the text, the ties it met (the stack, the property, the rule that won once the
  stack was stripped).
* What writes the text (`g.show`, the summary's screen, the live views), which has effects already, adds them to one set
  carried by `Globals`; `head.nim` writes the new ones to the log when the command ends, **once each**:
  `select+code: fg from select (no select+code)`.  The set is a declared exception to "no mutable state"
  (`tests/core/test_rules.nim`).
* The built-in themes draw without ties: a test fails on any tie met while the tests draw.
* The log is the measurement of the author's belief that few combinations occur, or that simple rules cover them: a
  theme is not asked to list them all (there would be too many to keep focus on).

## Errors

* **The theme's text** (a `ThemeError` when the theme is read; the program's copy is used instead, as now): an unknown
  name in a selector; a selector given twice for a property (`a+b` and `b+a`); a reference to something undefined, to
  a stop, or that needs a tie broken; a component of a colour that is not `#rrggbb`; division by zero, or 0 to a
  negative power; a scale without 0 and 1, or whose stops set different properties.  All are decided from the file,
  once, at startup.
* **The program's bugs** are Defects: a stack with two numbers (`<0.3 <0.7 ...>>`): refused when compiled for a literal,
  an assertion for one made from values.

## What will be different

* **A tie goes to the outer style**, the reverse of today: inside a selected row `<select <code ...>>` is drawn in
  `select`'s colour unless the theme has `select+code` (and it is logged).
* **`alt` reaches text in other styles**: `alt-default` applied to plain text only; a background given to `alt` shows
  under `code` too (a band is one colour).
* **`fitness` is a style as well as a scale's name**: `fitness fg=...` would colour every cell of the calendar.
* Rebuild: none; the built-in themes are rewritten, and a theme of one's own in the cache must be rewritten by hand.

## What goes

`v()`; the `alt-` prefix and the renaming in `alternated`; the name `default` and the `<default ...>` reset in markup;
`default-F` as a fallback; the shade's name `NAME,FRACTION` and `NAME-F` (`shadeOf`, `stopOf`).

## Steps (proposed)

1. Values: references to every property, the components, `COLOUR{...}`, parentheses; `v()` goes.  Matching unchanged.
2. The base as the line with no name (`.fg`); `default` and `<default ...>` go.
3. Selectors with `+`: the rule of most names per property, ties stripped, `render` returning them, the set in
   `Globals`, the log, the test on the built-in themes.
4. `alt` as a style: `alternated` wraps a row; the themes rewritten.
5. Scales: numbers as names; the calendar draws `<NAME <F ...>>`; `shadeOf`, `stopOf` and the fallback go.
