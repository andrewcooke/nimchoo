
# TODO

this is for tracking short-term related issues only.

longer term tasks go in dev/IDEAS.md or dev/BUGS.md.

## after the review of bests and ranks (06095c97..0a748caa)

in order:

1. small commits
   * [x] sport compared folded
   * [x] docs: targets.nim and ascent.nim say rebuild (no fragment, no
     date); medals not only efforts (ui, line); `+` in the ascent
     examples (values, table); ranks doc names bests and activities;
     best-times.md "after ascent" -> terrain
   * [x] heights test catches `& "m"` and fmt forms, exempts only
     `targets.label`; gradientText -> quantity.written
   * [x] bests offset `12.3km@20m10s`
2. [x] reshape ranks: ranks an activity package (the rule widened);
   RideFigure with places and totals; Value.inRide; best.target as
   the target.  what was left by choice is in dev/BUGS.md.
3. [x] P1 distance jumps (BUGS) + bests' distance from ride/finish's
   running distance (one counting, with the fallback to positions)
