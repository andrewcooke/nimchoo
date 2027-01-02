# HISTORY

The finished tasks and the reasoning behind decisions, as TODO.md held them until 2026-11-08 (when TODO.md
became open work only).  **Not current guidance**: names of commands, files and modules here are those of their
time, and the "Conventions" below were superseded by CLAUDE.md.  Read it for *why* something was decided.  The reviews and plans it cites (REVIEW.md, `dev/review-4/` to
`review-6/`, `dev/display-arch/`) were deleted on 2026-12-09, when their open items went into TODO.md: git has them.

## An impulse, and the models made from it, each user's own (2027-01-01)

A model was an impulse (gamma, zero, one) and two curves from it, fitness and fatigue, with their weights in form.  It is
now **one curve with one decay time** (the author), so that any number can be made and compared with measures of fitness.
And so two things, which were one: **an impulse** is a fact about a ride, and needs no decay (measured in November: a lump a
stretch is as good as a fine integration); **a model** is how the rides add up.  `nch impulses` and `nch ff`, each a small
command, from the same code.

* **Each user's own**, where models belonged to nobody: nothing but the one that came with the program needed that.  A new
  user is given the impulse `default` and the models `fitness` (42 days) and `fatigue` (7).
* **Considered**: one command, with the lumps shared underneath by the models whose numbers agreed, and deleted with the last
  of them.  But then another gamma is an edit of every model, and "the impulse of a ride" has to be said as some model's.
* **A curve is an average, the impulse a day**, not a sum: the sum of 42 days is six times that of 7 for the same riding,
  which the scales were there to hide.  They are gone.  Fitness is what it was over 42; fatigue, over 35 (its scale was 5).
* **The calendar's shades stay** (the author: presentation is for later): fitness and fatigue are the models of those names,
  and form the one less the other.  It was fitness less five times fatigue, as sums, which is 5/6 of fatigue as averages.
* **The impulse of a ride** in the listing and the calendar is by the first selected impulse, whatever its tags: tags are a
  model's, and say which rides add up.
* **Measured** on the author's rides: an impulse is 5 ms a ride (5 s for all 1,010 that have one: once, then stored); a
  curve is 0.04 ms for a point a day over eleven years, so a decay time can be changed at will.

## The rides can be played, the lists searched, the zoom put back (2026-12-31)

* **Played along the time only**: along the distance the discs would go side by side, and what is wanted is who was where at
  once.  So it turns the plots to the time.
* **What is in sight is what is played**: a zoom of the plots chooses the part, and there is no other way to say from where.
* **While it plays the mouse on a plot is not marked**; paused it is, and leaving the plot shows what was played again.
* **Every frame goes through the state**, as the mouse does: with every ride (993 discs) it is 58 frames a second in Firefox
  on the laptop, so nothing is done apart for it.
* **In a search the box `all` is for those found**: it is what is seen under it.  Return ticks them and no others.  What is
  typed is a line under the title, seen only while it is used (the author: no box).

## The review after the map (2026-12-31)

Six independent readers, after the map had changed for a week: what was written twice, what earned its place no longer,
the javascript, how to test a web page, bugs, and whether the words matched the program.  What came of it is in the
sections on the map and in the commits of 30 and 31 December.  Decided against:

* **One type for the climb and segment matching** (its positions are lists of longitudes and latitudes): its speed
  matters.  Everywhere else a position is `geo/position.Position` and a reading at an instant is `readings.Sample`.
* **Hiding the options that pass ids between a page and the program**: the help says "internal use only".

What packages give the map is three points, as a value, the ride itself and places are three things: as one variant, all
who used it had to look for the kind they wanted, and check that it was there.  Each kind of sector gives its own places, so
that it can say what tables they read.

The review itself was `dev/REVIEW.md` and `dev/review/`, deleted when it was worked through: git has them.

## The design points of the review (2026-12-26)

* **The window's keys are one table** (`ui/bindings`): the key, where it does something, what it does, its move.  What a key
  does, the box of `?` and a table in `nch --help` are made from it; the usage of the listings points at `?`.  They were
  written in five places, and had come to disagree.
* **The window is a pure step and a thin loop** (`ui/browsing`, `pager.browse`), so that what the keys do can be tested without
  a terminal.  `window` is where the window and the cursor are, `matches` the search, `pages` what is drawn.  The old and the
  new, driven through a terminal with the same 96 keys and resizes, drew the same 1.4MB.
* **How a subject's things are sorted is optional** (`Picking.sorts`): the tags and the bests have none.
* **A picture says two things apart**: whether the cursor's row is marked on it, and which columns to have in sight.

Refused:

* **Cells that say they are numbers**, in place of recognising them from their text (`tabular.isNumber`): it touches every
  table, and no table was found wrong.
* **One ranking rule, in SQL**, for the list of climbs too: ranking every effort takes 0.13 s where the whole list takes
  0.26 s, and does not give the best times that the list shows.  A test holds the two together (`ranks/test_ranks`).
* **Settling a look before committing it** (a reviewer's rule): iterating on the interface, in commits, is how we work.  The
  interface is the most valuable part of the program, and no one else uses the repository.
* **Developer fields matched by more than their name**: no file of the author's has one with those names.
* **A calendar's day of one width with and without colour**: it is wider without, for the `*`, but every day alike.

The review itself (five independent ones, of the code and of the rules) was `dev/REVIEW.md`, deleted when it was worked
through: git has it.

## What cannot be done leaves the rest alone (2026-12-26)

* **A ride with no terrain holds up its own climbs only.**  Those after it waited too, so that the climbs would be what they
  would have been with every tile; but a tile that never came then left every later ride without.  The price: a climb first
  ridden by the ride that waits is cut from the next ride over it.  A rebuild with the tile gives the first one's again.
* **`--select` that finds nothing fails and keeps the selection** (`subject/steps.nothingToSelect`, for every command with a
  selection), where it left an empty one: the selection is a choice, and a mistyped name should not lose it.

## Whose selection it is (2026-12-26)

The page of the subjects said "7 selected" of the bests, which nobody selects: they are those that the selected activities
reached, as the tags are.  It says "7 via activity selection" of both (`Subject.via`; the words are the author's).  Bests
that were only open or closed were considered, and would have made them unlike the tags for no gain.

## The page of the subjects is made of tables (2026-12-26)

Each row there was one text, the figures in brackets after the name.  Now each subject gives a table (`Picking.table`), the
name first, as a link, and the figures in columns that sort, as on the other pages (the author).  The figures are written by
what writes them elsewhere: an activity by the cells of `nch activities`, a climb or a segment by those of a ride's efforts,
a tag by those of `nch tags`.  A heading sorts by a key of the subject, so that `n` and `p` follow the order shown: so the tags
and the bests have keys now, which they lacked, and the activities have one more, `name` (also of `nch activities --sort`).
The bests' time does not sort: over another target it is no better or worse.  Many rides share a name (73 are "Corral Quemado
and back"), so when each started is the column after it.

## A scale is a value in a theme (2026-12-29)

A theme's scales were a line for each stop (`gradient+0.25 fg=(0.25).bg bg=.bg`), so one that was another, brighter, took
five lines and five variables (the author: "I'm having to write a lot to say take this range and make it darker").  Now
`scale(A, B, ...)` is a value beside colours and numbers, which a variable may hold and `{...}` changes, and `$` in a
selector is text with a number (the author's sign for it): `gradient+$ fg=VIRIDIS bg=.bg`.  29 lines of the dark theme
became 7.  Considered: expanding `gradient+$ fg=($).bg` into stops (the smallest change, but a scale still a line a
colour), and the same with a range, `0..1`.  `$` is one more name of a rule, so how rules are chosen did not change, and
the rules of stops (0 to 1, each with the same properties) went, with reading a scale at one number, `(0.5).bg`.  The
colours are evenly spaced, as every scale's were; if one is not, `scale(0:A, 0.6:B, 1:C)` was agreed to be how.
Compared before and after, 5,040 looks of six themes: only `rank` differs, its stops having been 0.33 and 0.67.

## The dark theme is the author's (2026-12-26)

The built-in `dark` has the values of the theme the author had been adjusting in the cache (`dark-ac`): the scales of the
heart-rate zones and of one effort beside another are both the one scale, brighter (`v^0.5`), in place of colours of
their own; the discs are `good` and `bad`; the roads are 20% of white, not 15%.  It is most of why the themes have
arithmetic, which stays.

## What was given by hand is kept as commands (2026-12-26)

The author's idea: `nch` keeps a script of the `nch` commands that repeat the configuration, run before and after every
import (`db/given`, `head.repeatSettings`), in place of the lines in `reboot.sh`.  Decided on the way:

* **Not written from the database.**  After `db --delete` the first command would write an empty script, and a line about a
  ride not yet imported would be lost.  Each command changes its own line, known by its first words.
* **What a line is about may not be there, without errors being let pass.**  Most of what is typed does not need it: the
  position is kept, not `return`.  The rest finds a thing and acts on it, and finding none was "nothing to do" already; to
  rename a climb was the exception, and became the same.  So an error is still an error, and is told of; `notThere`
  counts what waits.
* **A ride is named by when it started, in UTC**, and by its file's path too when another started at the same second: the
  same ride imported twice is the usual reason to retire one, and "the ride that started then" would hide both.
* **Tags are kept as a difference from what an import gives**: whom each is given to and whom it is taken from, by hand.
  A renamed tag is both.  A rule ("every `bike:uk` is `bike:hybrid`") is not kept: rides imported later keep the tag of
  their path, as before.
* A command that makes something (`--add`) says "nothing to do" when it is there already, the same.
* Not kept: selections.  A ride's file that is moved loses the line that needs its path.

Tried on a database with one of each: deleted, and imported again in two parts, it was the same.  Rebuild: yes.

## A climb is renamed by finding it, and can be found by its ends (2026-12-26)

`--edit NAME --rename NEW` was a second way to say which climb, beside the criteria.  Now `--rename NEW` and `--auto` are
done to what is found (`--names NAME --rename NEW`), as `--retire` is, and as `nch tags` renames.  Where several names hold
the text, the climb called just that is the one: the rule of `--climb-time`, now the only one (it closed the bug of three
rules).  `--ends START FINISH` finds a climb or a segment by where it starts and finishes, for the script of settings:
names change as rides and landmarks are added (a landmark at Yerba Loca renamed one climb, and so the number of another),
while the ends of all 159 climbs and 140 segments were the same in two databases made from the same files.  The nearest
within 25 m is taken, as the closest two climbs are 23 m apart at both ends.  Rebuild: yes (a comment in the schema).

## A unit may be typed where there is only one (2026-12-26)

`140bpm`, `25kmh`, `5%`, `18°C` were printed and refused when typed ("in bpm, no unit").  Now a figure is read as it is
written, `+200m` too, and the unit may be left out where it can be no other (the author: optional).  Nothing is asked then,
as there is nothing to confuse: the rule that a unit filled in is confirmed is for distances and times.  In a spread `%`
is still a share of the centre, for a gradient too: `6%~1` is 5 to 7%, `6%~10%` is 5.4 to 6.6%.

A unit filled in is now the likelier one for the centre of a spread too: `42~200m` is `42km~200m` (it was `42m~200m`), as
`42km~200` always was, and `2~15m` is `2h~15m`.

## Active time: riding with no position (2026-12-26, the review)

The bits of the timer at either end of a ride with no position were all taken for empty and dropped (2026-11-25, below).
Most are, but in some the device had no fix and the rider was riding: the ground was in the distance and the time was not in
the active time, so the speed was too high.  Now such a bit is dropped only if the device's distance does not increase in
it (`isEmpty`, ride/finish.nim).  Against the devices' own totals of the timer, over 1,124 rides: 164 changed, on average
113 s from the device before and 3 s after, 159 of them closer; those over 1% from it, 113 before, 11 after.  The speed
changed by over 1% on 101 rides, the most from 21.0 to 19.2kmh.  The distances, climbs, segments, efforts and best times
are the same.  Rebuild: yes.

## Segments named by hand, and gates at a position (2026-12-26, the review)

A segment whose path is no longer chosen was deleted at an import, its name with it, though the name was given by hand and
"the program never changes it".  Now it is kept, as a retired one is.  A path chosen in its place would be nearly the same
road beside it, under another name, so none is made if half of it or more lies along a segment kept for its name (as
along a climb).  Carrying the name over to the new segment was the other choice: but it is another road, by a little or by a
lot, and the efforts would change under the name.  With `--auto` it goes as any does.

A gate lies on a position of the ride its sector was cut from, and a rounding could put the crossing after the end of one
step and before the start of the next: one ride of 5,697 efforts was missing, that from which segment "Camino a
Farellones" was cut.  A position within a millimetre of a gate is on it (`onGateM`).  Over the author's rides that effort is
the only change.

## What is seen in the window, and how rides are named, by date (2026-12-21 to 2026-12-26)

An array's unused slots (2026-12-21): a FIT array has a fixed number of slots and fills the unused ones with its type's
"bad value" marker (hrv.time has five, a beat or two in each).  The decoder kept an isolated marker as a number,
unscaled, so that our CSV matched FitCSVTool's (`0.977|65535|65535|65535|65535`); but then the decoded record could not
tell the marker from a measurement, `nch fit` showed `time=0.977|65535.0|... s`, and a reading taken from a field's
first element would have stored 65535.  Now each element is an `Option` (`ints: seq[Option[int64]]`, `floats:
seq[Option[float]]`): the marker, a NaN or an infinity (from the file or a profile's scale) is `none`, a field with
no element left is left out (one rule in place of "all bad leaves the field out, isolated stays raw", and of a float
array losing every element for one bad one).  The CSV still writes the type's marker for a `none`, as the SDK does
(`FieldValue.base` keeps the type the file gave); the text shows `-`, and leaves out those at the end
(`time=0.977 s`).  Decoding 1010 files (6.6 million fields) went from 1.11 s to 1.13 s (median of 7).

One line per step (2026-12-21): the steps that follow an import (and the import and a delete themselves) showed two live
lines, a plain progress line and a tally, then left the last frame and printed a "done:" line in words of their own;
each step wrote its own markup, so the colours differed from step to step (the import's number alone green, the climbs'
number and noun, six steps nothing).  Now a step gives its counts (`vocabulary.Progress`: the verbs as it works and
once done, n of max and the noun, then `Tally`s, each with a style and an optional note), and `progressLine` writes the
one line, live and after "done:" alike: "finding climbs in 14/40 activities · climbs 12 · efforts 122", each count in
its style above zero and `hide` at zero, every count shown so the line keeps its shape.  The live line is removed at the
end, as the done line replaces it.  The import's first count is the files imported, so the counts add up to the files
("imported 0/1,125 files · … · unchanged 1,125"); its current file name is no longer shown; the hints to the log stay
lines of text.  Tried as an experiment, to be reverted if it does not read well.

Sensors still missing (2026-12-22): an import warned of every ride on which a sensor stopped, so a rebuild listed nine
years of gaps (a flat battery in 2016), most long since fixed.  Now an import warns only of a sensor still missing: for
each bike and sport with a new ride, the latest ride lacks a kind that stopped (by the same rule as before, on the first
ride without it) and was last seen within the 30 days before it; missing for longer, it is taken to be gone (taken off
on purpose), and is not said again.  The month is between rides, not to today, so an old bike's last ride may still
be warned of after a rebuild.  The warning names the day it stopped ("no heart_rate sensor on the cycling rides on
bike:bowman since 2026-10-15").  The summary of a ride still says what that ride lacked.

A title style (2026-12-22): the top line of a page of the summary (the thing shown, or the subjects) was in `em`, as
every heading is, so it did not stand out.  It is now in `title`, a style of its own, and in a window runs to the edge in
it (padding added after it), so that a background makes it a band.  The built-in themes leave `title` plain: the look
is for a theme to choose.
The title then stopped staying put at the top of the window: it is the text's first line (`laidout.titled`), scrolling
with the rest, and holds no place of the cursor (the author: it should scroll; it need not be selectable).  The window
lost its title row, and `Laid` and `Folded` their `title`.

The profile of a ride (2026-12-22): the summary of a ride listed its climbs and segments but showed nothing of its shape.
Now it draws the altitude in braille (`ui/braille`, a cell 2 dots across and 4 down, light and finer than the
characters; tried beside block characters and box lines, which looked heavy), at a fixed scale, 200m along and 20m up a
dot, so rides compare by eye: a longer one scrolls wider, a hillier one takes more rows.  Each character is in the
colour of its gradient, −12% to +12% across the theme's scale `gradient` (colour is by character, so one gradient each
400m); a numeric scale (hex digits of the gradient) was tried and dropped, the colour read well alone.  The climbs are
marked above as a thin line (`⠒`) over their length with a superscript number at its end, as low as each goes (the
shortest first, so a climb within a climb, the many Farellones, stacks under it); the segments below the distances,
with a subscript number, each on the first row it fits (in the order they start: as few rows as the most that overlap,
which is the least possible).  The efforts tables number their rows the same way, so a mark is found in the table.
The headline is the profile in one row of braille and the range of heights.  What is marked comes from an extension
point of `altitude` (`altitude/marks`), to which `sectors` gives its efforts, so the profile knows nothing of climbs;
the numbers are written by `ui/units`, where the names' subscripts moved.  A drawing is a piece of its own in the
summary (`blocks.drawing`): its lines hold no place of the cursor and scroll sideways as one.  Writing the placement,
`for p in xs.sortedByIt(...).mitems` gave invalid C (Nim 2.4.2, a duplicate gensym `result`), reported upstream; the
code that met it was also wrong (it changed a copy), and is written without it.
Then narrowed to 250m a dot (5km, between the distances, in ten characters), and the marks put in `hide`, behind the
profile (the author: the plot was too long, the marks too heavy).

The profile stays, and shows what the cursor is on (2026-12-23): the numbers joining the profile's marks to the efforts'
rows had to be looked for, all the climbs of a hilly ride at once took more rows than the ride, and the bests were not
marked at all.  Now the profile stays at the top of the window over the bests and the efforts, and shows only the row
the cursor is on: its axis is a thin line, thicker over that stretch (tried on paper as a line of its own: under the
sparkline it seemed to belong to that, over the distances to the profile; and it left an empty row).  The profile moves
sideways to have the stretch in the middle, so each section now has its own sideways position.  It takes at most half
the window (`laidout.heldShare`), by more metres a dot if it must: comparing hills between rides is lost then, but the
gradient's colours and the heights at the left stay true, and it is rare (of 1,121 rides, 18% in a window of 24 rows,
7% in one of 30, under 2% in one of 40).
In the code, a table's rows say what stretch they are about (`blocks.Piece.extents`, in the ride's own time) and a
drawing is a function of the stretch chosen (`laidout.Picture`); the window joins the two, knowing nothing of rides.
State goes down from the window to what is drawn, as in Elm or React.  An HTML engine (Chawan) was considered: it would
give layout, which we have, not this.  Gone: the extension point `altitude/marks`, the numbers in the efforts, the
placing of the marks.  What stays at the top now covers the text under it (as `position: sticky` does), so that a key
always shows the next line, whatever the height of what stays.

The profile is drawn smaller for a long stretch (2026-12-23): a best of 50km or more was wider than a window of 100
columns, so its row showed an axis thick from edge to edge.  Now the scale goes down by √2, as often as it takes, until
the stretch is all in sight, and back when the cursor leaves.  Along the ground only (tried in a mock-up), the ride
changed its shape from row to row, and the hills steepened; so it is both ways, the ride only further off, and it stands
on its axis with blank rows above, so that nothing under it moves.  A picture is now one function, of what is chosen and
the width there is, giving its lines and where the chosen is; the text shown keeps it drawn (`laidout.choosing`), made
again only when the cursor comes to a row about something else.

The sparkline shows what is in sight (2026-12-23): the part of the ride outside the window is in `hide`, so nothing
is marked when all of it is seen, or it is printed, or folded, or without colour.  The profile's picture gives its
section's headline for the columns in the window (`laidout.Pictured.headline`), so the window says where it is and the
picture draws it: what was set aside the day before (the window restyling the sparkline, a line under it, copies along
the drawing) had the window know of sparklines, or was ugly.

A climb and a segment have a profile (2026-12-24): there is none of the road itself, and one worked out from the rides
over it would be smoother than any of them and mean nothing, so it is that of the effort the cursor is on (the author's
idea: it shows where the data differ; measured on four climbs, the efforts' heights at a point are 1 to 4m apart, 10m at
most).  With the cursor on none, it is that of the ride the climb was opened from, or the fastest.  All are drawn in one
frame, at a scale of their own (50m a character: a ride's 500m would make a climb of 2km four characters), scrolled and
never rescaled, so that climbs too can be compared.  To the window an effort is a stretch of time, as on a ride's
profile; the picture finds the effort by it.  They are all read when the page opens: 5ms an effort, 0.65s for the most
ridden climb (157 efforts).

Under the profile of a climb's effort is how far ahead or behind it was (2026-12-24), beside the effort of the ride the
climb was opened from, or the fastest.  Time against distance, one over the other, is one line at this resolution: the
efforts differ by a few parts in a hundred.  So the difference alone is drawn, in two rows of braille, coloured by its
size (the theme's `effort`).  Tried on the way: bars of eighths (heavy beside the profile), four rows (too high), a
square root (someone a little slower everywhere should be a straight line).  A dot is as many seconds for every effort,
so that they can be compared as the cursor moves; the line of no gap moves instead, to where the effort fits.  The scale
fits four efforts in five, or one ride with a long stop would flatten the rest.  The places are matched by position:
by the part of the length ridden, the gap was wrong by up to 60s on a climb where a dot is 44s.

A climb's or a segment's profile fills the width (2026-12-24, the author's idea, after a day of the fixed scale above):
the gap is seen from end to end, and there is nothing to scroll.  The heights are in proportion (five times the ground),
so a slope looks as steep on any climb; what is lost is comparing lengths by eye.  Filling the height as well was not
taken: a drag would look like a wall.  The width is told to a drawing when the page is laid out, which is when the
window is resized, and no longer to the picture each time the cursor moves.

Passes and summits name rides (2026-12-24).  The author had to make landmarks of three of the four climbs most ridden, and
asked for something more general.  "Cuesta Barriga" was missed three times over: no rule let a pass name a ride, GeoNames
has it under a code we did not know (`CUET`, now a pass), and 2.6 km from the road's top.  The map we already read has the
road itself by that name.  So a road named after a pass names a ride that turned round on it, and a climb along it; and a
pass, peak or hill within 700 m of the turning point comes before a town.  Of 494 rides with a destination 16 changed
("Lo Barnechea and back" to "Cerro Los Pirques and back", 5; "Peñaflor and back" to "Cuesta Barriga and back", 3), and
6 climbs of 168.  This is not what was dropped on 2026-11-17 (any summit passed within 250 m): only the turning point
counts, and none of the English rides changed.  Tried and not taken: summits and passes from further off (at 3 km, 355 of
the 494 changed, "Corral Quemado and back" to "Alto El Olivillo and back"); the map's own summits (5 of the rides to San
Cristóbal, where GeoNames has 38); the reserve a ride turned round in (Yerba Loca's also holds Corral Quemado and
Farellones); the words paso, puerto, portezuelo and alto (streets, in Santiago: 75 roads begin with "Puerto").  Still
landmarks: Yerba Loca (its gate, not a summit or a pass), and Cerro San Cristóbal for the 92 loops over it, which are
named from what is along them.
Looked at by the author (2026-12-25): "Cerro Los Pirques" and "Morro La Cabra" stay, though neither is a name they use.
The first is hardly a climb, with no name but where it is ("the climb along Las Condes": which part?), and the second might
be called the climb to Colina, for a sign at its top, which is not where Colina is: so no other name is better.

The blend follows the device up to 400 m, and climbs reach their tops (2026-12-24).  Cuesta Barriga was found 600 m short
of its top on all three rides.  First put down to the score's 0.7 and a gentle last stretch (3%), which was wrong: the
author remembered 4%, and the device has 4.5% there on each ride.  The terrain, some metres out over hundreds of metres
where a road is cut into a hillside, made it 3%, and σ = 100 m followed it.  The detector is unchanged (0.7, and no step
that extends a climb: the author does not want one).

σ had been chosen by how well a climb's gain agrees between rides, which cannot see an error the terrain repeats on every
ride.  Measured now on the climbs with five efforts or more, against the median of the *other* rides' device altitudes
(the error of the slope over 300 m), and on every climb found: "false" if the terrain has under 60% of its gain, "short" if
by the device the road goes on up for 300 m or more at over 0.8 of its gradient.  This leans to the device, and "false" to
the terrain.

| filter, clip | slope error | found | false | short |
|---|---|---|---|---|
| Gaussian σ 100 m, 15 m (before) | 1.22% | 1258 | 0 | 330 |
| Gaussian 300 m, 20 m | 0.77% | 1237 | 0 | 103 |
| Gaussian 400 m, 15 m | 0.79% | 1203 | 0 | 99 |
| **Gaussian 400 m, 20 m** | 0.79% | 1241 | 0 | 90 |
| Gaussian 400 m, 30 m | 0.79% | 1263 | 3 | 90 |
| top hat 350 m, 15 m | 1.17% | 1253 | 0 | 289 |
| two-sided exponential 280 m, 20 m | 0.78% | 1237 | 0 | 102 |
| median of 1 km, no clip | 0.86% | 1285 | 3 | 120 |
| median of 2 km, no clip | 0.80% | 1308 | 17 | 80 |
| the device alone | 0.83% | 1231 | 39 | 48 |

So the width matters and the filter's shape hardly does (the author's question).  The costs: a gain agrees a little less
between rides (1.1 m, was 0.8; the worst climb 3.6, was 2.4), and a glitch some hundred metres long is only clipped, where
it was removed.  The ascent falls by 3% (median), to 1% over the device's from 4%.  The 139 rides with no device's altitude
keep σ = 100 m (`bareSigmaM`): 400 m would round their tops off by up to 17 m, and lose 17 climbs.

Search in the window (2026-12-25): `/` and a text, in the summary and in any list shown with `-w`.  The author asked for it
(typing "/Pirq" for Cerro Los Pirques before it existed).  The cursor jumps to the first match as the text is typed;
chosen over showing only the rows that match, which would be a fourth state of a section beside folded, selected and all.
A match in a section folded, or in a row not selected, opens the section as far as it takes; what is opened while typing
is put back as the text changes, what is opened by `n` and `p` stays.  `n` and `p` are the matches' while there is a
search, and the rides' again after Esc (Shift with the arrows pages throughout).  The search ends when another page is
opened, but `/` and Enter looks for the last text again, so that the next match is two keys away on coming back.  On 1,126
rides a key takes 80 ms at most.

A line of the text is now known however the text is laid out: a line of text by its number, a row by its table's number in
the section and its place in it.  A table was known by what its rows show, so two of a section that show nothing were one.

The keys in a box (2026-12-25): `?` put them all in the status line, one line longer than any window and not scrolled.  They
are now a table of those that work where the window is, in a box over the page (`ui/keyhelp`), closed by any key.  Chosen
over a page of its own (as mutt's), which would scroll and be searched with no new code, but hides what was being looked
at.  The keys themselves were reviewed and stay as they are: the author likes them.

`M` in the window of `nch` (2026-12-25): the map of the ride, climb or segment on the screen, in the browser, whatever is
selected.  A map was always of the selection, which each of its frames looked up; now the map finds what it is of and
hands it to them, so one thing is as easy as many.  **The command line is as it was** (the author: the "current thing"
exists only inside `nch`): `--names` and `--starts` for `nch map` were offered and not wanted.  The page's address says
which by its number (`?thing=N`, as the plot's page asks for an activity), which is internal: never typed, and after a
rebuild it may be another's, which the page's title shows.  Selecting the ride and opening the ordinary map was turned
down, as the window never changes the selection.

The window cannot serve, as it goes on; so `M` starts a server apart from the terminal (`nch __serve`), which stays when
`nch` ends, until `nch map --stop` (it could have ended with `nch`, but then an open page could load no other frame).  The
key is contributed by the map (`subject/keys`), so the summary knows nothing of maps, and another view may add its own.

The profile's sparkline has a line of its own (2026-12-25), under a heading of the heights and the distance, and the arrows
move the profile from it (the author: moving the cursor to scroll the profile was confusing).  It was 40 characters for
every ride; now it is 2.5km a character, so that a longer ride has a longer one (101.5km: 41 characters; 176km, the
longest: 70), and shrunk only where the window is narrower.  A climb or a segment has none, as its profile fills the
width.  The distance in the heading is the ride's own, not the profile's length along the ground, so that the page does not
give two (they are within 1% on most rides, 6% at most of 182 looked at).
In the code, a picture may have an overview (`laidout.Overview`): its first line, which stays as the rest moves and is the
one place of the cursor on it.  It took the place of `Pictured.headline`, by which a picture wrote its section's header:
the header is a line like any other again.
In a window the sparkline is between arrows, `< ⠒⠒⠤⠤ >` (the author: nothing said that it could be moved), part of its one
place of the cursor, each in `hide` when there is no more of the profile that way.
The heading then gives the least and the greatest gradient, in their colours (the author).  A ride's are over 500m, a
character of its drawing, so that they are what its colours show; those of a climb or a segment over 100m, in the fastest
effort: over 50m they reached up to 8 points more on the climbs looked at (28% for 20%), where a few metres of error in the
heights is many per cent, and over 500m a short climb has only one.

While an import runs, any other `nch` says "an import is running" and ends (2026-12-25).  The author started `nch`
during a rebuild and it seemed to hang: before it shows a page it works out what is lacking (climbs, bests, efforts),
and there it waited for the import's writes, one after another, up to 10 s each, silently, and would have done the same
work beside it. Showing the page without that work, or showing the wait, were the alternatives; the author chose to
refuse, for every command, also those that do not read the database.  Known by a lock of the system's on a file beside
the database (`db/importing`), which goes with the import however it ends, so that one killed blocks nothing.  With `nch
--wait` the command says that it waits, and runs when the import has ended (2026-12-30, the author).

The profile's axis is dots of braille, `⠤⠤⠤⠤`, where it was a line (2026-12-25, the author): in `hide`, and plain over the
stretch the cursor is on, as the sparkline is over what is in sight (it was a thick line there; now, as there, nothing is
marked without colour).  They are in the columns of the profile's own; one a character (`····`) looked like divisions that
meant something.

The gradients in the profile's heading are in a style of their own, `key` (2026-12-25, the author): in the dots' very
colours they looked brighter, as text covers more of its cell than a dot.  A theme says how much fainter (`gradient+key
fg={v=v*0.7}`): one change of whatever colour the scale gives, not a second scale; the 0.7 is by eye.

A small map over a page (2026-12-25): `m` shows the ride, climb or segment in braille in a box over its page, and hides it;
it stays on or off from page to page.  It was first to be five rows beside the figures at the top of a ride, but nothing on
a page can be beside anything else.  The author proposed a pop-up like that of `?`, shown while the cursor was on the
title; a key was preferred, as the map would have covered the figures each time a page was opened, and been gone when the
cursor was on a climb.  The box is large and in the middle (the author), under the title, which stays; as it covers the row
the cursor is on, its edge names it.

A climb alone is only a squiggle (the author), so its map is three times its size (rather than the climb and 3km, or 10km:
one rule from 1km to 48km), with the names of the places, without which even a long segment by Santiago could not be
recognised, and the roads ridden.  Those of the rides over the climb alone were confusing, as the roads end where those
rides did; those of every ride hid the climb in the city (60% of the map for San Cristóbal).  So every ride's, the least
ridden left out until they take 30% of the map: how full it is, not the number of rides, decides (the author).  Of 25
climbs and segments tried, 15 keep every road.  A road near the limit may be in pieces.  Nothing is kept between maps: one
takes 87ms on average and 255ms at most over the 299 climbs and segments, 1,122 rides.  Without colour the climb is not
told from the roads.

The discs on it (2026-12-25, the author's): green where the route starts and red where it finishes, so that its direction
is seen: of the part of a ride that the cursor is on, or all of the ride; the green alone if they are in one place.

Tried and taken out the same day: blue discs where the user lives, worked out from where rides start (which finds strays,
as a device may record a start late) and then from where they end too.  It worked, but it was looking into the user's life
a little for no real gain (the author): the ends of the ride say as much, and only 9 of 299 climbs and segments pass a
home.  Do not infer where the user lives.

The best times over a height climbed are the fastest climbs (2026-12-25).  They were the fastest +500, +750 ... +1500 m of
*ascent*, every rise added up and the descents left out: on the map the author saw climbs and descents (2h for +500 m on
repeats of Cuesta Barriga, ending 25 m above where it began; of 600 rides with a +500 m, 235 lost over half of what they
climbed).  Now each is the fastest stretch that would be a climb of a category (+80, +160, +320, +640, +800 m, for 4 to HC),
by the rules the climbs are found by, shared (`altitude/rules`): the *gain*, end less start, with no drop over a tenth of
it, 3% at least, within one stretch of riding.  It need not be a climb that is found, as it may be a part of one (the author).
Of 1,122 rides 635, 456, 186, 78 and 69 have one; working them all out takes 3.4 s, one pass a ride, and gives what trying
every start does (187 rides).  The rules are in `altitude`, not `climbs`: were `bests` to depend on `climbs`, its section
would come after the efforts.

A category has a unit, `cat` (2026-12-26, the author): `4cat`, `3cat`, `2cat`, `1cat` and `Hcat` (hors catégorie; `HC` is
read as it).  It is written so everywhere (`+160m,3cat` in the bests), and typed so: `--categories 3cat`, `--best-time 3cat`,
which is `--best-time +160m` (never both with a comma).  A bare `3` is asked about, as any number with no unit; for that the
question was made to work for the options that take a list.  The category was a column of `climb`; it is only what the gain
says, so it is worked out where it is wanted (`altitude/rules`) and stored nowhere.  The heading is `category`, not `cat`,
which the cells now say.

Figures written as one are joined by a dot, not a comma (2026-12-26, the author, of `+1,047m,Hcat`, where the comma is in the
number too): `+160m·3cat`, `101.5km@4h55m·5h57m`, faint and without spaces.  A climb's category follows its gain, which it is
made from, and its column is gone.  The greatest speed is `⌈49.7kmh`: ` max` stood out as a word among figures.  Tried on
paper: a subscript (there are not letters for most words, and `ₘₐₓ` was unevenly spaced), `..49.7kmh`, an arrow.  In
APL `⌈` is the greater of two numbers.

A headline is `name: values` (2026-12-26, the author): the name and its colon stay at the left and are a place of the
cursor, what follows is another, which scrolls.  It was `name figure: details`, two rules for one line.  How one is written
is in one function (`blocks.headline`, with `note` for a remark in faint brackets and `line.dotted` for figures read as
one), so a section gives only its values.  The bests and the tags no longer say how many (the lines do); the ride says its
ascent; the zones say `missing 45m34s` in place of the time with a heart rate, when a minute or more of the active time has
none (of 501 rides, about 1 in 20).  The section `impulse` is `ff`, as the command is.

The profile and `ff` still had commas, as each joined its values before giving them to `headline`, which could not see
that they were several.  They now give them apart, and `headline` refuses a value with a comma and a space, unless it is a
remark.  A type for a value was the other choice: more in every section, and text joined by hand could still be put in it.

An effort's time says its speed, `29m53s@25.0kmh` (2026-12-26, the author), on the page of a ride and of a climb or segment.
The distance is the length of the sector, not what the ride measured, so that on one sector the faster time always has the
greater speed.

Every small map is drawn in the same three layers (2026-12-26, the author): with the cursor on an effort, what the row is
about in `em`, the ride in `hide`, and the roads ridden in a new style, `ctxt` (15% of white; the background is 5%).  On
the page of a climb or segment that is the sector and the ride of the effort, which before could not be seen; a ride's map
has the roads too, which it did not.  The two differ only in what they show: all of the ride, or the sector and round it.
Tried in the theme's colours: the ride in place of the roads (clear, but no context), and the ride in the plain style over
roads in `hide` (too close to `em`, and lost in the city).  With no such row the roads were first in `hide`, as there is no ride
for them to be told from; the author had them in `ctxt` always.  A ride's map reads almost every ride: 253 ms to open at the median (45 rides), 289 at most;
0.2 ms as the cursor moves.  On a climb with one road in and out the efforts look much alike.

The plot of an activity is gone (2026-12-30): `nch plot activity`, its frames, the subject `activity` and all that the
plot knew of rides (an axis of one activity, `--activity`, rules, the styles of lines, the gaps of a subject).  The map
plots the same readings of the same rides, along the way.  What is lost with it: values against time, the breaks of a
ride drawn as bands, and the device's altitude and the terrain's beside the blend (they are in git, before this).  `nch
plot` alone is now the selected activities by day.

The map follows the selection (2026-12-30).  The page asks the server once and is answered when there is a change (the
author's idea, in place of a page that asks every second): while a page waits, and only then, the server looks at the
time and size of the database file each half second, which costs nothing, and answers when it has changed and settled,
and no import is running.  The page then asks `nch` whether the selection is another, by a mark of what is selected, so
that a new name does not load it again.  Refused: that `--select` tells the server, as every command that selects would
have to know of it; watching the file by the system's means, which differ between Linux and the Mac.

The activities in the lists of the pages are short (2026-12-30, the author): when each started, and where, cut at the end.
Cut in the middle, rides to one place all ended alike.  Pointing at one says all of it.

Three small decisions about the page of the map (2026-12-31, the author).  `map-style.json` is gone: its colours had moved to
the theme, and six widths and opacities did not need a file to edit, with its reader and its errors.  The options that a page
uses to ask for its data (`--worker`, `--data`, `--things`) stay in the help, where they say "internal use only"; hiding them
was refused.  The numbers of `--things` have commas, left as they are in an address: they were dots because an encoded comma is
three characters, but it need not be encoded.

The altitude is blended in one way (2026-12-31).  The plot of the map had its own, read back at each position; it takes
the ride's profile now, on even steps, as the climbs do.  On every ride the median difference is 0.1 m and 99% are within
0.6 m; the worst (12 to 14 m) are where the device's altitude jumped, mostly while the rider stood still, and neither is more
right there.  It is no faster or slower: 20 s for every ride.

Applying the climbs on the map with every ride took 0.65 s, nearly all of it the plots drawn again with nothing on them
changed (2026-12-31).  What the plots show (the things, where each passes the place, the parts of the climbs there) is now worked out
apart from which climbs are applied, and stays the same object while it is the same: 0.02 to 0.06 s.

`nimble pages` (2026-12-31): the page of the map in a real Firefox, driven by WebDriver BiDi from node with no packages, with
the small world of the tests.  It is apart from `nimble test`, which has the same page with a stand-in for the browser in
about a second; it is for what that cannot see: where the panels are, the mouse, the server telling a page of another
selection.  Pixels are not compared.

All that is set on the page of the map is in one object (2026-12-31, the author chose it from three): what is ticked, the
place, what the mouse is on, the zoom, the values.  One function changes it, functions of what they are given work out
what is compared because of it (`state.js`), and the map and the plots draw that, each part only when what it is made of is
another.  Before, the page and the plots each kept what was picked, what was shown for now, where each passes the place and
the climbs there, and the page told the plots of each change by the right one of four calls, in the right order; four of the
bugs that the review found were of one copy that had outlived what it was made from.  What a reload keeps is now the
object itself.  The lines are kept by ride, so ticking one asks for nothing that is there already, and not ticking one asks
for nothing (unless many go, as with fewer the steps are finer).  It is as fast as it was.  Refused: only tidying the files (the
copies would stay), and a library such as Preact (it draws lists, and the map and the plots are canvases).

The plots keep the picture of their lines (2026-12-31).  As the mouse goes down the list only the one it is on changes, so the
others are that picture, faded, with it on top: 18 ms with 1,126 activities, where all were drawn again in 670.  It looks
better too: each line used to be faded by itself, and a thousand faint lines are as dark as before and hide the one.

The map gives Leaflet only what is seen of the routes (2026-12-31).  Leaflet works on every point of every line each time the
map moves, and with all 1,122 routes those were 2.4M points, after the corners were cut.  How much each corner matters is
worked out once (as Douglas and Peucker do); a line then has the corners that show at the zoom, within what is in sight,
and corners are cut only near by (under 6 m a pixel), as further out it cannot be seen.  In Firefox: a zoom 750 ms before
and 42 after, a move 122 and 35; near by, a zoom 550 and 75, a move 45 and 60.  The pictures are the same.

`nch map --file` is gone (2026-12-31, the author): it wrote the routes as GeoJSON for other programs, which nobody did.
A page and its data were one way for the program to give a map, and a file another, with a kind of file, a point, warnings
and notes of its own; now there is only the page.  It is in 1c3b3579 (`activities/maproutes.nim`, `routefeatures.nim`).

`nch plot` is gone (2026-12-31, the author).  With the values of a ride on the map, what was left of it was the
fitness, fatigue and form of the models and the impulse, by day.  These have no place on the map, which is along a ride,
but the page was not much use for them either; something new for the measures of fitness over time, that also helps to
set the parameters of the models, is to be thought of later.  `nch calendar --shade` still shows all four.  With it went
the choice of frames on a command line (`--frames`), the words and flags in a page's address, d3 and Observable Plot.
The last commit with it is 1c3b3579 (`view/plot`, `ff/plotframes.nim`, `ff/stats.nim`).

There is one map, that of the activities, and it has no frames (2026-12-30, the author).  Those of the climbs and of the
segments (`nch map climbs`) went, with their bands beside the road (`map-sectors.js`), as the climbs and segments are
now what picks out parts of the routes; one that no selected ride went over is not to be seen on a map.  With one thing
left to draw, the frames were an idea too many: a point (`map/frames`), a GeoJSON file, a style and a script for each.
The routes are now drawn by the page from the paths it had for the clicks (all 1,122 with a route have one), which it
asks for once: ticking an activity asks for nothing but its values.  `nch map --file` still makes the routes as GeoJSON.

Only the dark parts of the routes can be clicked (2026-12-30, the author): a click on a part that is faint is one on the
bare map, and compares nothing, as what is faint is not what is being looked at.

The box over the map does not say how many routes there are (2026-12-30, the author), as the lists do: it has the
position of the pointer, written as a position is typed, what is compared, and what is wrong.

The map has no frames to choose (2026-12-30, the author).  The activities' map is their routes, always; the list of the
climbs and that of the segments each have a box, `apply`, that says whether what is ticked in it filters the routes, as
they are filters and not layers.  The heat map is gone with the panel: it needs thinking again, and is in the commit
before this one (`activities/map-heat.js`, `heatOf`, Leaflet.heat).  The maps of the climbs and segments draw those
alone; the routes over them can still be written with `--file --frames routes`.

A click on a name in any of the lists of the map is one on its box (2026-12-30, the author).  Of an activity it ticked only that one, a shortcut too cute to have beside the others.  Of a climb or a segment it compared the attempts on it,
which left it alone on the map after the mouse had gone, and looked like a fault; shift-click on the map does that.
With none of them ticked the routes are plain, not all faint: a filter that lets nothing through is no filter.

The gates are part of a climb or a segment on the map, and no frame (2026-12-30, the author): they are shown whenever it
is, on every map.  With the mouse on one in its list the page looks as if only it were ticked, whether its frame is on
or not: the routes are faint, but for the part on it.  So there is no colour for the one pointed at
(`map+climb+cursor`), and the page itself draws the climbs and segments of the activities, as only it knows which.  The
one compared is alone likewise.

The climbs and segments have no bands of their own on the map of the activities (2026-12-30, the author): the dark parts
of the routes say where they are, so the bands beside the road, and what they needed (clicks on them, lanes shared
between the two kinds), are gone there.  Two that overlap are one dark part; the lists and the gates tell them apart.  The
maps of the climbs and of the segments keep the bands.

The routes are faint while climbs or segments are drawn, but on those (2026-12-30, the author): the map then says where
they are, and the rest is only context (so `map+route+ctxt`; not `hide`, which is for bookkeeping).  When the attempts
on one are compared only that one is dark, as the plots show only it.  Both frames are off at first, with every box of
the lists ticked, so that the page opens on the plain routes.

The efforts are no longer drawn on the map (2026-12-30, the author): the frame marked the part of each ride between the
times it crossed the gates, to look at how rides are matched, and it said nothing that the gates and the plots do not.
The gates are now those of the climbs and segments that are on the map (selected, ticked, and their frame ticked), not
of every one that the rides went over.

Climbs and segments are drawn as curves (2026-12-30, the author asked why they were polygons): the road had been cut to
a few straight sides before it was moved aside, so that hairpins made no loops, and only the corners were rounded.  Now
a band is the curve at its distance from the road, evened out over about half that distance, without what would be
nearer to the road than it should be (the loops).  The one picked out in a list is drawn alone, over the routes and at
least 5 pixels wide, as a band seen from far out is thinner than a pixel; the road under it is marked only if it is not
drawn itself.

The web server goes on in the background (2026-12-30, the author, who put it there by hand each time): the first `nch
map` was the server, and held its terminal; now every command makes sure that there is a server, opens its page and
returns.  The server is a copy of the process in a session of its own (`child/detached`), with nothing open that it was
given, as whoever reads the output of the command to its end would wait for the server too.  The command waits until it
listens, so that a port that is taken is still said in the terminal; later problems are in the log.  There is no option
to have it in the foreground: `--stop` and `nch log` do.  The browser is started the same way, so that closing the
terminal does not close it.

One name for a thing in the lists of the pages (2026-12-30, the author): the short names are gone (an activity had its
day, but nothing is short for a segment).  Every list cuts the name to one width, about 30 letters, and all that is said
of the thing is beside the list with the mouse on it.  The cut is in the middle, because names that start alike differ
at the end: of 572 climbs and segments, 37 would look like another with the end cut off at 30 letters, and 13 with the
middle.

Lists of the climbs and of the segments on the map (2026-12-30, the author): `frames` is the global control and the
lists the fine one, a box for each, so both were kept.  What is drawn, listed, marked on the plots and found by a click
is now one set, the climbs and segments that are selected and that the rides were on; the `climbs` frame used to draw
all that the rides went up, and the segments had no frame on the map of the activities.  Clicks: climbs are drawn beside
the road, up to about 60 m from it, so a click on one missed the route and undid the comparison; it is now a click on
that climb.  Shift-click was to go, as the lists do its work, but was kept: it is the quick way when zoomed out.

The colours of what is drawn on the map are the theme's (2026-12-30, the author), each inside an outer style `map` that
only the page uses: `map+climb`, and where a theme has no such rule, what the thing is elsewhere (`map+start` or
`start`), by the rule that themes have already (the most names win).  The page is light in every theme, so the two
built-in ones say the same.  The styles of the frames keep widths and opacities; the captions no longer name colours,
which are shown beside the names in the lists.  The triangle at the place has lost its outline and its notch.

The routes on the map are no longer spread (2026-12-30, the author): each was moved up to 4m to its side, so that rides
over one road were several threads from close.  The list picks one out now, in its colour, which says more, and a disc
or the triangle is on the line again and not beside it.

Climbs and segments on the plots of the map (2026-12-30, agreed with the author): those selected that are where the map
is clicked are marked, and shift-click compares only the attempts on one.  The page gets where each ride was on them as
distances along the ride (`stretches`, from the times at the gates), and nothing of the road: a place is on a climb if a
ride that passes it was on the climb there.  Of several at a place the first is the one most of the rides were on (after
a full import all are selected, and the first was one that a single ride had been on).  Shading the plot for each hid
the lines where five overlapped, so each is a thin bar with a line at its ends; along the time, where every ride has its
own, dots on the lines.

The map is the whole page (2026-12-30, the author): the list and the plots are panels over it, as the frames' menu was,
each opened and folded by its title, so that all folded there is only the map.  A folded plot is a strip as tall as the
plot, its title up it, which opens to the right.  The map keeps its size, so nothing on it moves when a panel opens; the
view is first fitted to what the open panels leave.  The values of a folded plot are fetched all the same: it opens at
once, and nothing need be known of it apart.

The page of the map made roomier (2026-12-29, the author): the list of rides is as deep as the map and the plots have
the whole width; a thing has a short name for a list (a ride its date, with the time only if another of the selection is
of that day; a climb its name) and its long one with the mouse on it; the frames are a menu of their own on the map,
closed at first; the upper plot can be hidden.  The right axis of a plot is blank but for the difference between the
highest line and the lowest at the cursor, both read from what is drawn, so that the two lines to it meet the curves
(zoomed out a curve is of means).  The mouse on a ride that is not ticked draws it until it leaves: its path and its
values are asked for then, and kept.

Along the time (2026-12-29): `x` on the page puts the plots along the time since the start or the place, stops included,
as that is what the elapsed time is and a disc is then where the ride was, standing still at a stop.  The page works it
out from the elapsed time at each step of distance, which it has already: the server gives nothing new, and what is in
sight stays so for the first ride.  So a value has one figure for all of a stop: its fall while standing is not drawn
(that would need the values by time, a second form of every line).  The elapsed time, which along itself says nothing,
is then the distance.

Gradient on the plots (2026-12-29): over 100m of the ride's altitude, the author's choice after seeing it beside the
slope over 10m, the least there is.  At 139 places on the climb to Farellones 11 rides differ by 2.2% (sd) over 10m,
1.4% over 100m, 0.8% over 300m and 0.6% over 500m, where the road itself varies by 3.2 to 3.7%; over 10m the errors
reach -206% and 130%, which squash the scale.  Only the mouse on the list picks a ride out (the author): on the map or a
plot what is drawn changed with every move.  A value that nothing selected has is not offered.  `?` lists the keys, as
in the window; the keys of the page are made from the same list.  Then (the author) a second, over 500m, for the shape
of a climb without its ramps: a choice of its own, not a setting.  The mouse on a plot is a line on both.

Compared at a place (2026-12-29), the third step: a click on a route is a place and a direction (the way most of the
passes there go, the first's if as many go another), and the plots are drawn from where each ride passes it, within 50m;
`r` is the other way.  Which way a pass goes is told from where it is 200m before and after: by its direction there, the
first version, the rides up and those down were mixed at the tip of a hairpin, where for a moment both have the same.  A
ride that passes twice has two lines.  The elapsed time is then from the place, as what differs between two rides is
what they do from there.  With the mouse on a plot a disc on the map is where each ride is at that distance (the
author's idea).  Both need where a ride is by distance, so the page is given the paths, simplified to 3m, each corner
with its distance, and finds the passes itself: a click asks the server nothing.  (The alternative was a request for
each click, by the cells of the routes, which would not have given the discs.)  Measured, 11 rides: 66 ms and 0.4MB; all
1,126: 2.3 s and 16MB, then 40 ms to find a place among them.  The popups of what is drawn went from this page, as a
click is now a place.  Of the legs of a hairpin only the nearest passes the place.  Of 800 places on the road to
Farellones 268 mixed the two ways, and now 4.

Plots under the map (2026-12-29), the second step: two, each of a value chosen on it, along the distance ridden, a line a
ride in its colour in the list, from the start of each.  The values are an extension point of the map (`map/lines`), not
the frames of `nch plot activity`, which are over time and of one ride: what a package gives is the values of a ride at
their instants, and the map puts them at even steps of the ride's distance, which it also asks for as one of the lines.
Steps of 10m, wider when all the lines together would be more than 400,000 values (200m for every ride there is); the page
averages them again to one a pixel.  They are drawn on a canvas by the page itself: SVG, as Observable Plot makes, is
slow with this many points redrawn at every turn of the wheel, and the axes needed little code.  The time since the start
(`elapsed`) is one of the values, as it is what compares two rides from a place on.  Measured, 11 rides of 90km: 60 to
130 ms a value, the altitude 370 ms; all 1,126 rides: the time 1.1 s, the heart rate 4.7 s, the altitude 17 s (it is
blended from the terrain each time it is read).

The map beside a column (2026-12-29), the first step to a page that compares rides at a place (the author's design:
`TODO.md`).  The panel of the map is a column at the right when open, which leaves the map squarer.  The streets are
greyed and flattened by a filter in the browser, as they are only background.  The rides are in the colours of the
theme's new scale `rank`, by their order in the selection, so sorting it (`nch activities --sort KEY --select`) is what
chooses what the colours show; the same colours are in the list, which is so the key.  The mouse over a ride, in the list or
on the map, picks it out in both.  The routes were in those colours
too, for a trial: where many share a road only the last shows, so they are all one colour, dark on the grey streets, and
only the one picked out is in its own (the author agreed).

Loading the page again takes the new selection and keeps what was set: the rides not ticked (by id: that a rebuild of the
database changes those does not matter, the author) and where the map is, unless none of the rides is in sight.

The map has a box for each thing of the selection too (2026-12-28), in the same panel, all ticked at first.  With some
ticked the page asks for its frames again, of those (`&things=12.15`), rather than hide what is not ticked: the heat and
the climbs do not say which ride they are of, so hiding would leave them of all.  What was drawn stays until the new is
there, and the view stays unless nothing of the new is in sight.  Each set of things ticked leaves files of its own in the
cache.  Measured, a frame of 1, 100 and 1,125 rides: routes 28, 141 and 720 ms; climbs about 400 ms whatever is ticked;
heat 30, 132 and 838 ms; efforts 0.4, 1.5 and 6.2 s (they are for looking at a few rides).

The plot has the whole window (2026-12-28, the author: the page was ugly): its boxes, the frames, the x axis and the rides,
are in a panel over it at the top right, which folds to a line (`3 of 12 activities`); the browser remembers if it is
folded.  There is a box for each ride, and one
for all or none of them (the author, in place of two buttons) if there are three or more; a click on a ride's name shows
only that one.  Of more than 50 that box only unticks, as each ride is fetched for itself, a frame at a time.  One legend serves every panel, and a
frame's description shows when the pointer is on its name.  The panel is `web/controls.js`, made for the map too.

`M` is gone (2026-12-28, the author: the small map, `m`, is good enough), and all there was only for it: `?thing=N`
(`--thing`), a map of one thing; `subject/keys`; a key of a text's own in the window; and the server started apart from
the terminal (`nch __serve`).  What bothered the author was "a ride" in `nch map`, as the selection is there to generalise
that.  So **a view shows the selection**, and the "current thing" exists only inside `nch`; one ride of several is for
ticking on the page, as on the plot's.  Making the map follow the selection from inside `nch` was turned down: what is
drawn and what is on the page would be two selections.  What is lost: a street map of the ride on the screen, for which it
is selected first.

The small map can be wider (2026-12-28, the author, to see what is round it): `Z`, by √2 a step, up to 16 times, and `z`
back; its own size again when it is hidden, or of another thing.  Not closer than its own: about the middle, four steps in
would show nothing of 20% of the rides, and six of 64% (a loop is empty in the middle), so that would want keys to move it, or
to follow the row the cursor is on.

The efforts are a column of the climbs and segments on a ride's page too (2026-12-28), though its places say them (`14/59`):
the author wants to sort by them.  The three tables take what is beside a description from one place (`besideShown`).

`q` hides the small map if there is one over the page, and only then quits (2026-12-28, the author), as it closes the box of
keys.  Ctrl-C quits at once, and Esc goes back with the map left as it is, on from page to page.

The unit of a category is `C` (2026-12-28, the author): `4C`, `3C`, `2C`, `1C` and `HC`, in place of `4cat` ... `Hcat`, which
took room in every table.  `HC` is no longer a spelling of its own.  A temperature's unit is `°C`, so they are not confused.

The efforts are a column of every table of climbs and of segments (2026-12-28, the author's wish): of the window's, where
the climbs had no count and the segments their rides (the same number for 393 of 413), and of `nch climbs` and `nch
segments`, where `attempts` was the same count under another name (and shown twice when sorted by it).  A table has the
description of a sector and then the values marked `shown` that it lacks, so that the two tables cannot differ.

The page of a climb or a segment smooths only the part of each ride that is on it (2026-12-27): it smoothed the heights
of the whole of every ride there, for a few kilometres of each.  1.8 s to open the most ridden is now 0.4 s, and the
pages are the same (a height depends on the 1.2 km either side, which are still read).  Set aside: the same sum done
better for whole rides (half the time, and nothing gained where there are gaps); and reading only the effort the cursor
is on, as the scale of how far ahead or behind is fitted to all of them.

One lap of a path that goes round again is a candidate too (2026-12-27, the author's wish: the two laps of the Vespucio loop
kept, and one beside them).  A ride counts once however many laps it did, so a lap that nearly every ride did twice was in
no path of its own.  Counting every pass in place of every ride was tried: it found the lap, but lost the two laps, or
(ranked by rides) added a dozen "segments" of a kilometre that go into the next cell and back, where a road runs along a
cell's edge.  The loop is the only path that goes round again: its lap is 24.9 km, 34 efforts of 19 rides.

Two segments exclude each other only if they are about the same (2026-12-27, the author: "a fifth already covered" was
far too strong a rule).  A path is left out if it shares more than a fifth of the shorter with one chosen before, and the
longer is no more than half as long again; so a part of a long route is a segment beside it, as in neither the first rule
nor "ridden twice as often", which this replaces.  Choochoo was stricter than either: it cut the densest areas out of the
rides one after another, so that a stretch was in one.  Paths chosen, of the author's rides: 231 before, 545 now (479 if
any overlap counts, 711 for half of the shorter, 420 if the longer may be twice as long); 414 become segments, up to 18
on one stretch, and up to 34 on a ride.  A segment named by hand gives way to others in the same way.  Making the
segments compared each with every sector near it and then dropped all but the climbs: with so many that took 2m40s; now
only those that matter are compared, by a grid, in 32 s, with the same result.

On a page that lists rides, the roads behind its small map follow the list (2026-12-27, the author, to be tried): none
with it folded (`+`), the selected rides' (`-`), and with `=` every ride's in the area, as before.  With `=` not only the
listed rides', as the roads of the rides over a climb alone end for no reason (tried on 2026-12-25).  A ride's page lists
no rides, and is as it was.  A commit of its own, as it may be taken back.

A part of a segment is one too if twice as many rides went along it (2026-12-27).  The author asked whether one lap of the
Vespucio loop was a segment, as the one found is two.  It was not: a path was left out if more than a fifth of it was in
one chosen before, however much more it was ridden, so a long route that 10 rides took hid every part of it that 20 did.
Now a step is taken only by a path ridden about as often.  Of the author's rides the paths chosen go from 192 to 202 if
three times as many rides are asked for, 231 at twice and 263 at one and a half: twice, by eye.  Of those 32 more become
segments (140 to 172); on the loop, 15.8 km of the lap, with 43 efforts of 24 rides.  A segment that repeats itself is
kept as it is, never cut to a lap (the author).  The whole lap alone, 25 km, is still none: one ride did just that, and
four nearly; the others went round twice, and a ride counts once.

An effort goes the way of its sector (2026-12-27).  Crossing both gates with a length within 5% was enough, so 7 of the 24
"efforts" on the two laps of the Vespucio loop were rides from the same start to the same finish by quite another road.
Now a ride must pass within 100 m of three quarters of the route, each point at about its distance from the start, so in
its order and direction.  Of 5,697 efforts, all 3,344 on climbs scored 1.00; on segments the wrong ones 0.72 or less and
the right ones 0.76 or more (some take the next street for a part, always the same: a stricter share would lose them).
14 were wrong; 5,685 efforts are left, as some rides have another pair of crossings that is right.

The bests are a subject (2026-12-26): the page of the subjects lists the targets, each with its best time and how many
rides, and each has a page, the rides ranked, which a ride's bests open.  Before, a best was seen only on its ride: that it
was 278th, not what was first.  The other choices were a table of records on the page of the subjects (all time and the last
twelve months together, but a row there is one name, so every subject would need columns; it may follow) and one page for
all the bests, the only one that would be of no thing.  Those selected are what the selected rides reached, as the tags
are; it is the first subject on that page with no command, as the targets are fixed (the author agreed to both).  On the
page of a ride its targets are not coloured as selected (`Things.all`): the ride being selected, all of them would be.

Its map is that of the ride on the cursor's row.  That is a rule of the window, not of the bests: a page whose own thing has
no map shows the row's, so the pages of the tags and the subjects have it too.  (With
the cursor on a row that names nothing with a map the box went, which was confusing, the author said: it could not be seen
whether the map was on.  Now it stays, empty.)  Each takes some 0.3 s to draw, as nearly
every ride is read for the roads.  The ranking took 5.7 s for the 1,047 rides over 10km, as the sport of both rides was
worked out for each pair; once for each ride, 0.76 s.

## The mouse's wheel is the up and down arrows (2026-12-25)

The wheel first scrolled the window, three lines a notch, the cursor staying until the edge pushed it.  The author expected
the arrows: what is shown (the map, the profile's axis) follows the cursor, and did not change as the wheel turned.  So a
notch is a press of `↑` or `↓`, and the moves of its own are gone.

## A heart-rate zone on the map and the profile (2026-12-25)

With the cursor on a zone, where the ride was in it is in the zone's colour, on the small map and on the axis of the
profile (the author's: better than every zone's colour at once).  A ride goes in and out of zone 2 some 64 times and of
zone 3 some 71 (the medians of 200 rides), and a character of the map is hundreds of metres, so lighting whatever a zone
touches showed 81% of a ride for the 53% of its time in zone 2.  A character is of the zone it was mostly in: each zone's
part of the map is then within some 4 points of its time (40 rides), and none is in two.  A zone touched only for moments
may not be seen.

What a row is about is one type (`about.About`), a stretch or a band; making every row a list of stretches would have
needed the rule for the short ones too, which it hides.  The zones moved above the impulse, as the profile stays in sight
only over the sections next to it whose rows are about parts of it.  The colours are a scale of their own (`inzone`): the
bars' are too dark for dots.

## The time in each zone is the device's (2026-12-25)

The author doubted so much time in zone 2, so it was compared with what an Edge 130 Plus records of its own (message 216,
not in the profile; its limits, 104, 127, 144 and 161 bpm, are the percentages of the same FTHR, 154, rounded down).  Ours
gave 2h59m in zone 2, the device 2h18m, for two reasons.  A stop of up to a minute counted as riding (41 minutes of
that ride), as only a longer gap was left out: now nothing is counted across a break of the timer
(`stretch.timeBreaks`, as the active time), in the zones, the average and the impulse.  A shorter gap would not do, as older
devices record every 4 to 15 seconds (830 hours of the author's riding).  And a heart rate at a limit was in the zone
below; now it is in the one above, the limits whole beats (`zones.limits`): the strap favours some values, and 21 minutes
were at exactly 127.  On six rides each zone is now within a minute of the device's.

The impulse keeps the exact percentages: its zone is a continuous number, which rounded edges move everywhere (4% more
over all rides).  Without the stops it is 4% less over all rides, and 12% on the test ride, which has many.  Rebuild: yes.

## `nch` alone is the summary; the summary command goes (2026-12-21)

Using the window, the author found the summary becoming the program's centre: the plural commands (`activities`,
`climbs`) set the selection, and the summary explores within it.  That division was kept (nothing in the window changes
the selection), and the summary became `nch` with no command.  Its options went: a subject is reached by a jump, a
table sorts in the window, and a section shown whole (`=`) opens among all.  A subject on the command line was
considered and refused, since the subjects' names are the plural commands'.  To reach what the selected rides do not
lead to (a climb not ridden in them, an empty selection), a page of the subjects lies under the first summary: Esc
reaches it, each subject a folded section of all its things, the selected in colour, opened on the row of the thing
left (`openedOn`, the rule of a jump), so that Enter goes back.  The usual day stays two steps (`nch import`, then
`nch`).  Only a `package.nim` imports a command module, so the summary package declares what `nch` alone runs
(`Package.alone`, one package's: `collectAlone`), and the head's usage carries its paragraph and its sections.  `look`
now reads only the activities' summary (`nch --no-window --no-style`).  The flip side, the same day: the other
commands, being tools, print by default, and `--window` (`-w`) opens the window for a result that does not fit;
`--no-window` prints `nch` alone; both at once is a usage error (`Globals.window`, three ways: neither said, and each).

## Rendering and the window: structure typed, paint last (2026-12-18)

The author asked for a critical review of the rendering and window code (dev/review-ui.md, deleted when the work was done: git has it), prompted by `<fill>`
missing from `nch --no-style summary`: `--no-style` exists for theme writers, so it should name every style.  The cause
was the general fault: what a line would look like (colour, plain, markup) was decided before layout, and structure
(a table's headings and rows, a section's headline, a group, a cell's end) travelled as styles in markup, written by
the sections and read back by the summary, by `tabular` and by the window, which then rediscovered geometry layout
had thrown away.  Of three options (markup as a painter; a typed table laid out once; a full box tree and display
list) the second was chosen, with the laid-out text a tree only as deep as the document: the third's extra machinery
had no use yet, and its main attraction, the cursor, was a separate question.  In order: the cursor keeps a goal
column, as an editor's does (`curswant`), so ↓ from a header goes back to the right in the next table; `--no-style`
became a painting (`Painting`: laid out as colour, then each line written as markup), not a layout; layout returns
where its columns are, and the window's gaps a spring in `tabular.fitted`; tables are a typed `Grid` of rows, each
with its styles, group and the id of its thing, built by every command, and the table markup (`th`, `tr`, `same`,
`|`) went; the laid-out text became a tree (`laidout`), the window moving over a flat `Folded` made from it;
sections declare their headlines (nothing looks for `em`); after a sort the cursor finds its row by key, not by its
text; and one rule says what is in sight, the window following where the cursor came into a wide cell.  Ids stay in
rows because activities have no unique names.  Number columns are still inferred (`isNumber`).  Measured on the way: a
cursor step over a summary of 1,320 lines took 3.3ms, almost all of it measuring every line on every key and copying
the text with the view; measured once per showing and shared, it takes 0.7µs.

## The window's cursor: folding, opening and sorting (2026-12-17)

The author wanted the window to work like a spreadsheet: a cursor on a cell, Enter acting on what it is on.  The
cursor moves over cells and section headers, drawn as markup like everything else (`<cursor ...>`; `*` and `[...]`
without colour), from the text as shown (`Showing`), never kept in it.  Enter on a header steps a section through three
states, marked `+` (folded), `o` (its selected rows) and `-` (all): `o` is offered wherever rows can be selected, even
when all or none are, because it chooses where a jump goes.  Enter on a name (`jump`) opens that thing's summary on a
stack, Esc going back: under `o` among the selection of its kind, under `-` among all of them (`nch summary --all`);
a first design paged through the table's own rows, but no command could show that list, and the author wanted every
window to be one a command shows.  A jump never changes the selection (the alternative, a can of worms).  Enter on a
heading (`sort`) sorts its table, the better first, then the worse; `nch summary --sort --reverse` order the pages
the same way.  Only headings a jump can honour sort, each by a key of the subject its names open, ranked in the
database by that subject so the table and the summary it opens agree; the places need a ride to mean anything and do
not sort (sorting on a ranking was judged not that useful), and an effort's time is the one exception, being both
interesting and the efforts tables' own order.  The step about sorting was first read as being about the listings
(`nch climbs`); it was about the summary throughout.  A day later (2026-12-18) the time stopped sorting after all: in
a ride's efforts the times of different climbs do not compare, and in a climb's `all` gives the same order; and a
climb's efforts came to sort by each of their places, useful though no jump keeps them (a place stands only for the
ride it is of).  The marks became `+ - =` in the order of what is shown, `+` and `-` a step at a time; the sorted
heading a style (`sorted`) in place of arrows; the row a summary was opened from a style (`source`).

## The efforts on a climb or a segment are in the summary (2026-12-17)

The author wanted to see the efforts on one climb or segment: a list of attempts, the fastest first, with times and
ranks, the selected rides highlighted.  `nch climbs --efforts` was considered, and `nch summary climbs` chosen: the
climbs and segments were already subjects, the summary already showed things one at a time, and `nch summary` alone
stays the activities.  Each attempt has the places by period that a ride's efforts have in the ride's summary, from the
same query (`ranks.standingsIn`), so the two never disagree; all four periods are kept, though `all` repeats the row's
place, for a later idea.  The listing's `-v` became a second display of the same attempts and went; the leaderboard
(`--everyone`) went too, with one rider in the database (comparing riders is still an idea for the summary).  A sector
has no time of its own, so a subject's thing (`Pick`) has an optional start.

## The window: one text, scrolled (2026-12-11 to 15)

The summary fitted its sections to the terminal's height, rank by rank, dropping blank lines and narrower forms first;
the listings were printed whole.  The author wanted the terminal to be a window on a larger text instead: one format
for every result (tables with headings and no lines, widened with `fill` when the window is wider), scrolled up, down
and sideways, the title and a status line fixed, a table's headings and first column kept in place, sections folded
and unfolded, the summary paged from thing to thing, and no alternate screen (the last page stays above the prompt).
The window opens only when the output and input are terminals and the text does not fit; a pipe and `nch --no-window`
(which replaced `summary --full`) print it whole, as the window would show it were it as large as the text.  Work done
before the result (updates, downloads) prints as before, and the window opens over it.  Built in steps: widths in
terminal columns (`drawnWidth`: wide characters 2, combining marks 0), the window on `nch activities`, sideways
scrolling with what stays put, the summary (one table kind, `ReadSection` giving lines, the ranks, the forms and the
compact tables deleted), folding (a `focus` style, kept by section name from thing to thing), then the other listings.
Pages are drawn from the top-left over the old lines, never by erasing the screen (some terminals copy an erased screen
into the scrollback).  The blank lines are placed by the view from the text's shape, one rule for every section, rather
than by each section.  `less -RSX` was considered and left: no folding, no paging between things, nothing kept in
place, and a program outside ours.  Not done: the calendar (a grid of days, not a table), left to discuss.

## The same ride twice is imported, warned of, and retired (2026-12-10)

Duplicates were found by the file's hash only, so the same ride from two files (a file changed, a file fixed, a
friend's ride imported as one's own) counted twice everywhere.  The author chose to import such rides and warn, in a
line at the end of the import that cannot be lost among the advisories, rather than refuse or replace: two files of one
ride differ in ways only the rider can judge.  A duplicate is any overlap in time with another of the user's
activities.  `--duplicates` is a criterion, in `nch climbs` as in `nch activities`, as is `--retired`; one line of
each synopsis acts on what a search finds (`ACTION`).  The unwanted copy is retired, not deleted: deleting forgets the
file, and the next import would bring it back.  A retired activity had to stop counting everywhere, and some seventy
queries in a dozen packages read the activities: rather than filter each, the table became `activity_all` and
`activity` a view without the retired rows (the author's idea), and what spans rides (efforts, the climbs looked for,
the selection) is forgotten by triggers in the packages that keep it, as a change of FTHR forgets the impulses.  A
reviewer with no part in the design checked it against the code before it was built; it found the foreign keys that
cannot name a view, the spatial index found by its table's name, a delete that would have taken a retired session's
file, and a terrain fill that would have undone itself.  Testing the authorizer then showed that SQLite reports a
`count(*)` through a view as a read of the table under it, so a view reads only its own package's tables.  The author
allowed selections to hold retired things, then chose to keep them out once that turned out cheap (a trigger, and
`--retired --select` refused) and spared every reader of a selection the question.

## A selection keeps its order as places (2026-12-10)

The order kept with a selection was the text of its `--sort` keys, worked out again on every read, so `climb-time:X`
failed every listing once X named no climb, or none alone (a rename, a renumbering).  Of keeping the climb found at
`--select`, refusing such a key in a kept order, or falling back with a warning, the author chose none: keep each
thing's place in the selection instead, so nothing is worked out when it is read.  The order is then a snapshot (it
does not follow a figure worked out again), as the selection is; the kept keys no longer add their columns to plain
`nch activities` (the author chose to drop them, over keeping the keys for the columns alone).  The climbs selection
keeps its order the same way, and the models selection will when it has an order.

## Totals say what they are, and of how many (2026-12-10)

The last line of a list added only the rows with a figure and said nothing, so an impulse total over about 1,000 of
1,122 rides read as the whole.  Of three ways (say "(of N)" when some rows lack the figure; mark the total as partial
with a sign; give no total then), the first was chosen: it says the most, and changes nothing when every row has the
figure.  The author also asked for the count to be followed by a semicolon and for every total but distance and time
(the columns always shown) to carry its value's name, with spaces for dashes and no extra words: `max speed 74.2kmh`
(`kmh`, not `km/h`: understood, and a character shorter in compact displays).

## The author's own files in the cache are kept (2026-12-10)

`nch cache --delete system` removed the author's edited and added themes and templates.  A file in `system/` is now the
author's unless its hash is the one the manifest recorded when it was unpacked (so a file the program never wrote is
the author's).  The author chose: `--delete` keeps them and says which, `--everything` deletes them too; `nch cache`
and `nch cache KIND...` show them in `em` (no mark without colour for now: an idea, styles that keep their meaning
without colour); the other kinds are not tracked, and both say so.  To read the manifest, `cache` needed `bundle`,
which depended on it, so the two were merged.

## The wiring made visible, and the pgkinds (2026-12-06, dev/review-6/plan.md step 1)

The author found `nch packages --points` hard to understand (2026-11-17).  The question was whether the wiring needed
more than to be seen, so it was made visible first: `nch packages --point POINT` and each contribution's file and line
(1a); every call to `contribute` names its point's constant, ending in `Point` (1b, in place of a lint); every point
takes any number of contributions in dependency order, `priority` gone, and `names/rides` joins its contributors'
answers rather than refusing a second one (1c); each point declares its ptkind and `--points` is a table for each,
reach-ups last (1d); a package's pgkind is its directory, `pkg/<pgkind>/<name>/` (flat: the mapping should be visible in
an import), `packages/` shortened to `pkg/`, `util/` and `text/` folded into `library/`, `--kind PGKIND` and `--table`
(1e).  "Kind" alone named too many things: a package's is its pgkind and a point's its ptkind.  The trial: the author
followed `nch plot activity` to a heart-rate series and a summary line to its climb with `nch packages` alone, and found
the packages and the points easier to understand.  With it, the imports were put in one order by `nimble fmt`
(`tools/importorder.nim`: nph changes only the layout, and the order had drifted).

## The efforts of a ride in the summary, with medals (2026-12-03, dev/segments.md step 3)

One section, `efforts` (`segments`), replaced the climbs section: the efforts of the ride on any segment, a table for
each kind of segment (the point `segments/kinds`: a kind gives its headings, its cells and its order, the selected
first; `climbs` contributes), each with its time and its places (the last 12 months, all time, at the time).  Mixing
the two sections would have shown the same passes twice.  The colour is medals, as on Strava (the author chose them
over a heat scale like the calendar's shades, to see how they look): gold, silver and bronze backgrounds on any place
from 1 to 3, but only among at least three efforts, or the first ride over every new climb would be gold.  The climbs
section is kept, not contributed, in case the author wants it back.

## The places of an effort by period and at the time (2026-12-03, dev/segments.md step 2)

`segments/ranks.standings`: each effort of a ride with its place among its rider's efforts on the segment, all time, in
the last 12 months, and at the time (among the efforts up to its own start).  The 12 months are back from now, as
Strava's are, so an older ride has no place there.  "This year" was built and dropped the same day: the author found it
too close to the last 12 months, and its boundary, New Year, means little in the southern hemisphere.  One query with a
self-join on the segment, the counts of faster efforts in each period summed; not stored, so a ride imported later
changes them.  Among everyone's efforts is left until the summary wants it.

## Segments a package of their own, climbs a kind of them (2026-12-03, dev/segments.md step 1)

The summary's key part is a ride's efforts and their ranks, and the ranks by period (dev/summary.md, E) would have been
written in `climbs`, against `sector`, then moved when segments other than climbs came.  So segments became general
first, in three commits: (1a) `sector` became `segment` (the author did not like "sector"), and the FIT timer's
`Segment` became `TimerSegment`, so that a file, package or type called segment(s) always means this; (1b) a climb's gain,
gradient and category moved to a table of its own, `climb`, keyed by `segment_id`: **a segment's kind is the extension
table that holds it**, not a kind column (which would say it twice, and list kinds `segments` cannot know), and not
nullable climb columns in `segment` (which only `climbs` would write, and the access model forbids); (1c) the package
`segments` owns `segment`, `effort`, `segment_gate_cell` and `segment_name_number`, with matching, routes, numbering,
names as shown, renaming and retiring, overlap, making and deleting (`make.nim`: `climbs` calls it, then adds its row in
the same transaction) and the ranks (`ranks.nim`, the queries of `climbs/attempts.nim`).  `climbs` keeps detection and
the work over the rides (`climbs_done`, until hand-made segments need it elsewhere: step 4), the naming from places,
the near-copies report (it reads a climb's gain and category) and everything of `nch climbs`.  Nothing that is shown
changed; the database is rebuilt.

## Lines written as markup, `fmt` for values and messages (2026-12-03)

The author found the keys in the help of `--sort` plain where they should be `code`: the list was joined with `fmt` and
`join` into one string and put into a `~` line, where a value is plain text.  The rule of 2026-11-09 ("all printing uses
`fmt`") was older than `~`, and the author had expected `~` to replace it.  So: a line a person reads is written with
`~`, and a sentence or a list is never made as a string first (`codeList` for names that are typed: the subjects, the
shades, the sort keys); `fmt` stays for one value's text, for messages (strings, one colour), the log and files.  The
direct cases (`plain(fmt ...)`, six) and the done lines of `users`, `landmarks` and `ff` (a sentence made with `fmt`,
logged and shown) were converted; a test refuses `plain(fmt` and `span(fmt`.

## The summary's tables split by the selection (2026-12-03)

After trying the ranked blocks, the author split a table by the selection: its selected rows keep the tables' rank
(3), and the others (all of a table with none selected) come after the asides (5).  This ended point 11's distinction
between a selection as a lens (one row per selected model) and as an emphasis (every climb, the selected ones first):
a selection orders what is shown and never hides a row.  Still one table, drawn with all its rows' widths and the rows
placed in the order written.  Left open: a table where nothing can be selected (zones, totals) now always comes after
the asides.

## The summary's sections as blocks ranked by their styles, tables in the markup (2026-12-03)

After trying the three levels (a table all or nothing, a headline's style changing with the room), the author redesigned
a section's contract (dev/summary.md, F 22; marks of our own, `!` and `?`, and markdown or djot were weighed first).  A
section gives one block of lines in the markup; a line ranks by its styles (`em` 1, plain 2, a table 3, `hide` 4, a
blank line with no style only when everything else fits), and the view places the pieces rank by rank, round-robin
across the sections, so that a section of many headlines does not keep another out and a table's rows give way from the
bottom.  The markup gained tables, `<th a | b>` and `<tr x | y>` (`|` ends a cell inside them, `\|` is a bar), and
empty styles (`<em >`, a blank line that keeps its rank).  Columns of numbers are found and aligned to the right by
the view, which is why units moved to the headings first (the entry below).

## Units in the headings of tables, not in their cells (2026-12-03)

Asked while designing the summary's tables (dev/summary.md, F 22, which will right-align columns of numbers by
themselves): a unit repeated in every cell is noise, and a cell such as `5.5km` is not a number to line up.  So a
column of numbers says its unit in its heading, as the database's columns do, after a slash (`distance/km`, `gain/m`, `gradient/%`, `from/km`,
`radius/km`, `fthr/bpm`; first written `distance_km`, which read as code, and pct as `%`: the author), and its cells are bare numbers (`ui/units.kmNumber`).  Durations and sizes keep their units,
which vary from row to row (`22m00s`, `4h41m`; `12.3MB`).  The climbs' headings are written once beside their cells
(`climbs/describe.climbHeadings`), as are the activities' (`importer/describe.activityHeadings`); the near copies of
`nch climbs --duplicates`, which had no headings and so lost their units, now have them.  The guard is in `core/ruled`:
a right-aligned cell (a column of numbers) that is a number with a unit (`unitInCell`) is a Defect, so a table written
the old way fails its first test.  Sentences keep the units after the numbers.

## `nch summary`: the view, with the ride and its climbs (2026-12-03)

The summary's part F, first step (dev/summary.md, F 1-21): the `summary` package, its point `summary/sections` (a
section reads once a thing and gives up to three forms, `seq[Line]`, for a width: what is shown is the section's, how and
where the view's), the fitting of the forms to the window (`layout`, pure), the page redrawn from the top of the window
with the keys (`core/keys`: raw input, the arrows read whole, a resize as a key by `SIGWINCH` interrupting the read, so no
flag is kept; `core/ask` reads its key with it too), and `--full` (also when the output is not a terminal).  Two sections:
`ride` (`activities`) and `climbs` (`climbs`: every climb of the ride, the selected first, its time and personal rank, at
level 3 the user's best).  The title is the standard line of an activity (`importer/describe`), and the things of a
subject come in the selection's kept order (`activities/subject.pickActivities`: the `activities` subject has them now,
and the plot's `activity` shares them, so the plot's list is in that order too, its first ticked).  The sections are in
the order of their names until `--sections`.

## The heart-rate zones the user's, not each model's (2026-12-03)

The summary's part F, points 8 and 15 (dev/summary.md): the zones describe the person, beside the FTHR, so time in zones
(to come, a section of the summary) is one fact per ride, and every model's impulse reads the same zones.  `nch users
--add/--edit NAME --zones A,B,C,D,E` and `--edit NAME --clear-zones` (`user/zones.nim`: the type, British Cycling's
defaults, the reader and writer, which were `ff`'s); five nullable columns of `user_profile` (null: the default); `ff
--zones` and the models' zone columns go.  `ff`'s trigger on `user_profile` now deletes a user's impulses when the FTHR
or any zone changes.  `nch users` shows the zones, and its FTHR column is headed `fthr_bpm` (a column says its unit).
`Change[T]` (keep, set, clear) replaces `FthrChange`, for both.  The impulses with the default zones are unchanged.
Rebuild: yes, with the ceiling's step (`nch db --delete`, import again, then the FTHR and the landmarks by hand).

## The ceiling a constant of `ff`, not a setting (2026-12-03)

The summary's part F, point 15 (dev/summary.md): a heart-rate reading above 125% of the FTHR is a fault of the sensor
(2026-11-23, below), and the program does not expose its corrections of faulty data (the cadence's doublings have no
setting either).  `calc.ceilingPct` replaces the models' `ceiling_pct` column and `nch ff --ceiling`, and the check that
it is above the last zone edge goes (below it, the top of the scale is never reached: no harm).  The heart rate stored is
unchanged, and so are the impulses.  A fault is now said once an activity, not once a model.  Rebuild: yes (a column of
`ff_model`), with the zones' move to the user.

## `--first N`/`--last N` in place of `--newest`/`--oldest` (2026-12-02)

The summary's part A, step 2: the limits are the ends of the order in force (`--sort`, else the default, the newest first:
so with no `--sort` they do what `--newest` and `--oldest` did); `-n` stays, for `--first`.  `--last` is the order run
backwards (the values with none come first).  The kept order of the selection is not used by a search, even with
`--within`: only listing the selection itself shows it (as agreed).  `--delete` and `--rename` take no `--sort`, so their
limits are by start.

## `--sort KEY...`, and the order kept with the selection (2026-12-02)

The summary's part A, step 1 (dev/summary.md).  Activities and climbs take `--sort KEY...` (a verb, so singular, as
`--delete KIND...`): several keys, each with one direction, the better first (no `--reverse`: easy to add if wanted); a
thing with no value is last; ties by start, newest first (climbs: by gain).  `tag:PREFIX` orders by what follows the
prefix in an activity's tag (so `tag:sport` sorts by sport).  The first is printed last, next to the prompt, as the newest
was.  The order is kept beside the selection as its keys, not as positions (a retag or a rebuild would leave positions
stale); `--select` stores the order in force, the default if no `--sort`; `--sort KEY... --select` with no criteria keeps
the selection and changes its order; an import's selection has the default.  Climbs have no `category` key: it is made
from the gain.  The shared part is `subject/sort.nim`; each subject's keys are its own (`activities/sorting.nim`,
`climbs/sorting.nim`).

## The command line's modes, declared as the synopsis's lines (2026-11-30)

Each command's `Raw` took any option and a hand-written `finish` checked the combinations it thought of; one it forgot was
silently ignored (`--stop` with a subject; a repeated option kept the last).  No library fitted.  Now each command declares
its modes as the lines of its synopsis (`--edit NAME (--rename NEW | --auto)`, with named pieces such as `CRITERIA`), read
by `core/modes`; the parser finds the mode or says what is wrong in generated words, an option is given at most once, the
synopsis, its "where:" lines and the option list's groups are made from the same lines, completion offers what can still
fit, and a page's address is its worker mode's options.  The design, the review that reshaped it (nesting, one search,
the messages) and the decisions: dev/parser.md.  Decided on the way: `--within` alone is refused (it would only show the
selection); `--all` with `--names` etc. are refused by the modes, not by hand; an option's hand-set indent (`level`)
went, for the pieces' headings; "goes with" names a mode's key; the options before the command are not modes.

## A ride's altitude: the device's and a terrain model's, blended (2026-11-28 to 2026-11-30)

The device's altitude glitches (settling at switch-on, by hundreds of metres; swings in mid-ride where the GPS is poor,
among the tall buildings of Providencia and Las Condes; a level that drifts between rides) and made false climbs in flat
Providencia.  The design and every measurement are in dev/terrain.md.  The `altitude` package owns a ride's altitude:
the height of the ground under each position, from AWS's Terrain Tiles (SRTM), is stored once with the positions' times
(the rule of referring to samples by time holds), and the ride's altitude is the smoothed terrain plus the device's detail
(the device less its smoothed self) clipped to 15 m, over distance within each stretch, σ = 100 m.  Climbs and the plot
use it; nothing else works altitude out.  The climbs rebuilt: 184 to 166, every false climb in the flat part gone, long
climbs within a few metres of before.  Decided on the way: no version of the source (a change of source is a rebuild);
the download handle moved out of `names`; a clip, not a cut to the terrain (a cut makes a cliff a climb could start on);
σ by the consistency of a climb's gain between rides against the terrain's noise.  Tried and dropped: the author's ramp
from the terrain over the start (covers only starts, and needs about 1 km), a detector of a fast-changing difference.

## No version of the climbs method; worked-out data and future users (2026-11-29, the author's)

`climbs/work.nim` kept `algorithmVersion` (5), recorded in `climbs_done` for each ride looked at, and `ensureClimbs` refused
to go on when a row had another (run `nch climbs --all --delete`).  It came from when the method kept changing and the
climbs were worked out again without rebuilding: 2, a climb that repeats a stored one but earned the ride no effort is a
sector of its own; 3, the profile every 5 m, not smoothed; 4, a ride read as its stretches of riding, a climb or an effort
never crossing a break; 5, an effort's start measured from the start of the ride, not of its stretch.  Deleted
(`climbs/002-no-version.sql` drops the column): it was the only such check, though much else is worked out and kept
(impulses, climb names, `sector_gate_cell`, the names' cells, and everything the importer writes), and the database is
rebuilt from the FIT files whenever the method changes.  Found by `nimble unused` (exported, used only in its module).

For when there are users (not built: nothing needs it yet).  The data are of three kinds: the **source** (the FIT files),
what is **made by hand** (users and profiles, landmarks, tags, renamed climbs, `ff` models, selections), which cannot be
worked out again, and what is **worked out** from the source, which always can.  Most worked-out data are already made
when first wanted and kept (climbs, impulses, names), so to work them out again is to delete the rows; what the importer
writes needs the FIT files read again.  Options weighed: (A) each package says in its `package.nim` which of its tables are
worked out, and a version; the `db` package, when the database is opened, empties those of a package whose version
changed, and they are made again when wanted (the importer's: read the files again, or say which to import again); what
is made by hand is never touched.  (B) numbered steps, like the fragments, that say what to work out again: more
flexible, but code for each change.  (C) rebuild everything, saving and restoring what is made by hand: simplest, but a
second list of those tables to keep in step.  Chosen for then: A.  The one version of the climbs would not have grown
into it.  Rebuild: no (the fragment applies when the database is opened).

## A session is cut at a break of more than 12 hours (2026-11-26, the author's)

`~/fit/bike/bowman/2026-01-08-tyo.fit` held two rides: 25 minutes on 8 January, the Edge switched off without saving,
and on again 45 hours later for El Toyo and back on the 10th; one session, one lap, so one activity dated the 8th.
Options weighed with the author: cut at a power cycle (no: crashes log one, and so did four visits to the doctor, the
`-clc` files, each one ride), a power cycle with a long gap, any break over N hours, a break across a night.  Chosen:
any break over 12 hours (`extract.splitS`; from 7 h to 44 h gives the same answer on the 1,117 activities, this file
alone), as a rider on a very long ride may switch the device off overnight, and one left on or logging no power events
should cut too.  Each part is an activity (`extract.parts`; `activity.part` beside `session`, in the key), made as a
session is, which needed the summary's figures gone first (the two entries below).  `importer`'s fragments were
squashed into `001-schema.sql` (compared with the three they replace: only `part` and the key differ).  The file is
now 4.9 km on the 8th ("to Lo Contador") and 99.5 km on the 10th.  Later, if wanted: a way to keep a gap that was meant.

## Active time and distance are ours; a crash stops the timer (2026-11-26, the author's)

The file's timer total and distance cover the whole file (so a split cannot use them) and are the device's: `timer_s`
is dropped (`importer/003-active.sql`) and active time is the riding less the breaks of `timeBreaks` (manual, carried,
pause), worked out by SQL when asked (`importer/active.nim`; 37 ms for all 1,117 activities, the list 33 ms), never
stored beside the breaks.  It is always known, so the `Option` and the "no recorded active time" error went.  Distance
is ours too, stored at import: the device's `distance` field summed over its increases (a crash may start it again from
zero), the length of the positions along each stretch only for a file without it (`extract.distanceOf`); the author
rejected a length from the positions as straight lines between samples, and SpatiaLite's length of the route was too
slow to work out each time (0.23 s a listing, 8.7 s geodesic).  Measured after the rebuild against the old (Garmin's)
figures: distance within 0.1% for 1,111 of 1,117 and within 1% for all; active time within a minute for 993.  Of the
three farthest apart: 2021-11-27-cic (ours 3h05m, Garmin's 1h40m) is Garmin's error, its session total disagreeing with
its own timer events and its lap after a power cycle; 2021-09-26-vz and 2024-10-27-sur (24 and 16 minutes) were crashes:
the device logs no stop, and comes back with `power_up`, `event_type` `stop_all`.  So `power_up` and `power_down` are
read as stops of the timer by the device (`trPower`, judged as an auto-pause is: option 2 of two, the author's choice
over treating them as manual); now 50 s and 19 s from Garmin's.  In all three crash files the rider rode on while the
device was off, so the gap is `carried` (the rule cannot tell riding on from being carried; either way the time is not
active and the stretch ends), and three efforts across them are gone (4,534 to 4,531).

## The activity keeps nothing of the file's summary that is not ours (2026-11-26, the author's)

Found while looking at the file of two rides (8 and 10 January 2026): the session message is written when the activity is
saved and covers the whole file, so a file cut in two has no figures for each part.  Of what `activity` copied from it,
`calories`, `elapsed_s` (it is `end_epoch - start_epoch`) and `utc_offset_s` were read by nothing; `sport` and `sub_sport`
were a second copy of the `sport:` tag.  All five are dropped (`importer/002-summary.sql`: an `alter table`, so no rebuild:
every activity had its sport tag already).  The sport is the tag only (one fact, which the user may change): the import
steps are given the file's sport (`StepInput`, beside the samples and the labels) and `tags` makes the tag;
`tags/sport.nim` reads it for the list, the map's popups, the climbs' attempts, whether an activity is a run, and the
question before a delete, which moved to `activities` (`importer` is below `tags`).  A ride's own time zone should come
from where it was, not from the device (TODO).  Next: active time from our breaks and distance from the `distance`
channel (the device's, not a length of straight lines between our positions), then the split at a break over 12 hours,
for which power events were looked at and are no rule: crashes and visits to the doctor have them too.

## Options for one case: settled (2026-11-26, A5 of the consistency pass)

Of the options kept for one case (2026-11-20): `--latest` stayed, `together` went, `ff`'s scales and `--hourly` are in
dev/ff.md, and the calendar leaves out the months with nothing marked (a calendar like Farellones' needs it).  Left
open was whether its "N months omitted" warning (pointing to `--detail 2`) should go too: the author looked at it and
keeps it, as it says what is not shown and how to see it.

## Lag, and distance with one ride (2026-11-25, the author's)

The cursor lagged fast movements: Plot's tip looked for the nearest of every point (14,000 a ride a panel) on every
movement.  Now there is no tip of Plot's: when the pointer rests (100 ms), each panel shows a readout of its values at
the cursor, for every ride; and a line is drawn with at most two points a column of pixels (the lowest and highest there,
in order, so a spike stays; breaks kept), adapting to the width and the zoom (`thinned`: El Toyo's 18,000 to 1,751).  The
distance as a panel is drawn only with several rides ticked (the author: what it is for; a frame says `several`), as a
pause only with one.  Not measured how much each change did for the lag; the author looks.
The y axis of a panel no longer follows the zoom: it is the range of everything ticked, so a zoomed part reads against
the whole; except for a frame that grows along the ride (the distance), where following the zoom shows small differences
(the author).

## The breaks drawn by kind (2026-11-25, the author's look at El Toyo)

A line where each break began left a gap with a line on its left and nothing on its right, and a 1 s break a line with no
gap to see.  The author: a pause cannot be graded by its nature (noise, a light, a call of nature, lunch), so let its
length grade it.  Now a frame of rules says how each series is drawn (`RuleStyle`: colour, band or line, darkness by
length up to a number of seconds, drawn only when one thing is ticked), and the breaks are: a GPS error a red line;
carried an orange band (a line over distance); manual a green one; a pause a grey band darker the longer, barely seen
at 0 s and darkest at 60 s, and only with one ride ticked (with several, whose a pause is could not be seen; the author
went further than showing them all in one colour).  The rides' palette lost orange, red, green and grey, so that no ride
looks like a break (interim: an aesthetic rework is to come).  Checked with `plotcheck.js`: El Toyo's 87 pauses are grey
bands of opacity 0.07 to 0.70, and gone with a second ride ticked (then lowered to 0.2 at most, reached at five minutes: the author, after trying it).
The cursor did not follow the pointer, worse to the right (the author): the browser draws a chart a little smaller than
Plot made it, and the pointer's screen pixels were used as the chart's units; the wheel and the drag had the same fault.
Now the pointer is turned into the chart's units (`chartX`, the ratio of its viewBox to its drawn width), and the charts
are made as wide as the room there is.  For trying styles: the template is the author's to edit in the cache
(`system/templates/plot.html`, never overwritten once changed), or live in the browser's console (`frames`, `draw()`).

## A place's name means the place the search finds something near (2026-11-25, the author's `--near toyo`)

`nch activities --near toyo` failed: a name had to be whole ("El Toyo").  Now a place's name (in `--from`, `--near` of
`activities` and `climbs`) is a list of the places it may mean, those with the name, then those with it as a word of
theirs, then those with it in theirs, each the likeliest first (landmarks, towns, the biggest); and the first for which
the search (the steps from the filters to those that use `latest`, among what `--within` leaves) finds something is
taken, else the first, with a note (`names/places.nim`, `Match`, `Finds`).  The author placed it in the steps (4 and 5
of `activities`, the filters, `latest` and its filters repeated inside 5), so `--invert` comes after; two names are chosen
one at a time.  What is said names the place, how it matched, and up to three others with their country.  Measured on the
author's database: `--near toyo` 0.09 s, `--near san` (273 words) 0.74 s, `--near an` (2,222 parts) 0.76 s; every
candidate tried and none found (`--after 2030-01-01`, `--distance 900km-`) 0.14 to 0.30 s: so no limit on the
candidates (a cap of 30 was proposed, with no reason for the number, and dropped).  `landmarks --near`/`--at` have no
search: the first.  The usage's prose keeps an indented step in its numbered list (`stepMark`).

## The plot of an activity: a cursor, and the breaks as lines (2026-11-25, the author's)

A line at the pointer's x in every panel at once (they share the axis), moved without drawing them again and kept across a
redraw.  The breaks of a ride (step 1b) as a frame of a new mark, `mkRule`: not a panel of its own but a vertical line in
every panel where each break began, in its ride's colour, styled by kind (solid manual, dashed carried, dotted pause,
dash-dot error: a rule frame lists its series in order, `PlotFrame.styles`, so that a kind has one style whichever a ride
has), its kind and length said on hover; unticked at first (El Toyo has 87 pauses).  Lines and not bands (the author).
For the page, a frame of one activity keeps its own series names (the page knows which activity it asked for); `--file`
names each series by its activity, and by its own name too unless "default".  Found by `tools/plotcheck.js`: Plot takes
a dash pattern for a whole mark, not per line (all 87 came out solid), so a mark per style; the tool now says the
page's errors in one line and gives jsdom's svg a `getBBox` (the tip measures its text).  The TODO item done.

## The plot of an activity: colours that stay, distance only as an axis (2026-11-25, the author's look)

Ticking another ride changed the colours of those already drawn (Plot gives colours by the labels' order); now a ride
takes the first free colour when it is ticked and keeps it while ticked (the author; by the ride's place in the list, or a
hash of its name, would be fixed for good but could give two rides compared the same colour).  The distance is no longer
offered as a panel (a line rising from left to right): a frame that grows along the activity is only an x axis (`--file`
still writes it; but see below).  `tools/plotcheck.js` runs the page in jsdom with the real libraries, as `pagecheck.js` does the map's,
and prints the colours before and after a second ride is ticked.  Then the zooming (the author: dragging to zoom
seldom worked, and there was no way to move): Plot's tip stops a press on a line from going further, so the drag was
mostly never seen.  Now, as on the map, the wheel zooms about the pointer, a drag moves and a double-click shows
everything, the listeners on the panels' container in the capture phase (before the tip's), every panel drawn again at
most once a frame, the view kept within the data; `plotcheck.js` turns the wheel, drags and double-clicks.  And the
distance as a panel came back (the author: with several rides, distance against time shows who was ahead, and when),
unticked at first and hidden while the distance is the x axis (against itself it is a diagonal); a box that appears by
itself when a second ride is ticked was rejected (the page should not change under the user).

## The plot of an activity against distance (2026-11-25, step 3 of dev/plot-activity.md)

The page of `nch plot activity` offers the x axis as the time from the start or the distance: a frame of one activity may
say that its values grow along the activity (`PlotFrame.along`: the distance), and the page offers each such frame as an
x, placing every point by interpolating that frame's value at the point's time (fetched once per ride, when needed); the
choice is remembered, as the frames are.  The speed is drawn in km/h and the distance in km (`shownAs`, one place); the
distance is the device's, else the distance along the cleaned positions within each stretch (on the test ride within 5%
of the device's).  No rule of breaks for the distance axis was needed: the device's distance does not advance while the
timer is off, so every break is a gap of no width there.  Checked in jsdom on two of the author's rides: the axis
choice, both rides on km 0 to 109.5 (El Toyo's distance is the 109.5 km the list gives), the distance fetched once each.

## The breaks of a ride, with their kind (2026-11-25, step 1b of dev/plot-activity.md)

The import kept only the stretches of riding (`segment`): the gaps of the timer it joined (a pause where the rider stayed
put, a blink) were gone, so a plot over time could not show a café stop.  Now it keeps every break with its kind
(`ride_break`; `importer/stretch.nim`, `BreakKind`): `manual` (stopped by hand, or the file does not say), `carried` (too
far or too fast: a car, a train), `pause` (the device paused and the rider stayed within 30 m; or auto-stopped in a ride
with no positions: a trainer), `error` (a GPS jump that never came back: no time missing); a blink is noise and not kept
(the author).  The riding's edges are on `activity` (`riding_start_epoch`, `riding_end_epoch`), and the stretches are
the riding cut at `manual`, `carried` and `error` (`stretchesOf`, read by `track.readStretches`: the climbs, the impulses,
the route's parts); a plot over time breaks at `manual`, `carried` and `pause`, and the 15 s stopgap went.  The rule
(`joinable`) became `kindOf`; `joinStretches` and `splitAt` became `breaksOf`, which also drops the timer's empty bits at
either end of a ride (pieces with no position: 414 stretches under 10 s in the author's data, most the first, the timer
started before a fix; since 2026-12-26 only those in which nothing was ridden).  A table of pauses beside `segment` was proposed and rejected by the author as a bodge (it keeps one
kind and leaves the others implicit).  Compared on the author's 1,117 rides, a build before against one after: the same
184 climbs and the same 4,534 efforts (by ride, start, finish, climb); the impulses' total the same (172,476.435) in 1,295
rows where there were 1,731 (the empty bits held none); stretches 2,216 to 1,456 (742 activities the same, 370 only lost
empty bits, the other 4 are the rides with no GPS, now one stretch with pauses).  Breaks stored: 55,053 pauses, 284
carried, 55 manual, 1 error.  El Toyo's line breaks at its 87 pauses (the 15 s rule found 55).  All 14 invariants hold
(those on stretches restated over the riding and its breaks).  Squashed into the importer's 001 (new `not null` columns).
The import's log says "stretches" where it said "segments".  Rebuild: yes.

## The plot of one activity (2026-11-25, step 2 of dev/plot-activity.md)

`nch plot activity`: the altitude and channels of the selected rides over their own time.  A plot frame now says its
axis: over days (as before: the impulse, the fitness) or over the time of one activity, made for one ride by its id (the
page asks `&activity=ID`; `--activity` with `--frame`), a variant so that a frame cannot be one and be made as the other;
a test checks that a subject's frames share an axis.  A subject may give its things one by one (`Subject.pick`: id, start,
label); `activity`'s are the selected rides, the newest first.  `activities` makes the frames (`activityframes.nim`): the
altitude, and one for each channel of `channels/kinds.nim` (a channel added there is drawn with no more code).  The page
lists the rides to tick (the newest ticked, not remembered), overlays those ticked from their starts, with x as `h:mm`
from the start up to the end of the longest ticked (the author: no rescaling) and ticks on round times (the first had
0:33, 1:06: round numbers of seconds).  `--after` and `--before` are refused for it; `--file` writes every selected
ride, a series each.  Pauses: first broken at the stretches of `segment`, which join the pauses the device makes (on
purpose, for the climbs), so a 10-minute café stop on El Toyo was a straight line; then where readings are more than 15 s
apart (above smart recording's gaps), as a stopgap until the import stores its kinds of break (step 1b, decided with the
author: `manual`, `carried`, `pause`; blinks are noise).  Checked in jsdom with the real d3 and Plot on two of the author's
rides: the panels, the overlay, the legend and the requests.

## The channels: heart rate, cadence, temperature, power, speed, distance (2026-11-25, step 1 of dev/plot-activity.md)

The `heartrate` package became `channels`: one list of the record fields that are kept (`kinds.nim`: name, fields in
order of preference, unit, packing, step, the stored values that are readings), and the import step, the storage
(`channel_series`, a row for each activity and channel it has) and the readers made from it; a channel is added by a
line, with no fragment.  `ff` reads the heart rate from it.  The speed and the distance are the device's (why: the
survey in dev/plot-activity.md).  This also did the TODO item "a `speed` package".  The times are each channel's own,
as gaps from the reading before in LEB128 (`util/bytes/leb128.nim`), and the distance is stored as increments (zigzag,
LEB128): measured on the author's last 40 rides, the channels took 10.8 MB with 4-byte offsets (7.2 MB of it times, the
four channels sharing their times almost exactly) and take 4.5 MB now (the database 29.3 MB to 23.0 MB).  Measured on
choochoo's test files: devices record every second, or (Garmin's "smart recording") at irregular gaps of 2 to 10 s, never
at another fixed rate, so runs of 1 s gaps would not help every file; the author's idea of a negative number for a run
was left out for a simpler format.  Distances go back almost never (2 readings of 560,000, by 1 cm), but the increments
are signed so that what the device wrote is kept.  One step for every channel means the import's log line says "channel
readings" in place of "heart-rate readings".  The enum is `ChannelKind` (`Channel` is Nim's, for threads).  A NaN from a
damaged file is dropped before any arithmetic (with checks on, arithmetic on it is a Defect: found by a test).
Rebuild: yes.

## Columns say their unit, and a squash (2026-11-25, step 0 of dev/plot-activity.md)

The schema had three ways to name an instant (`start_t`, `imported_at`, `mtime`) and short names in the tables of arrays
(`track`'s `t0`, `t`, `lon` ...).  Now an instant is `_epoch`, an offset or a duration `_s`, an encoded value says its
encoding (`lon_semi`, `lat_semi`: FIT semicircles; `alt_fit`: FIT's 0.2 m from -500 m), and anything else is a word and its
unit; `activity.start` (a point) is `start_point`, and `ff_model.max_secs` is `max_gap_s`.  The table of renames is in
dev/plot-activity.md, step 0; a test (`tests/db/test_store.nim`) refuses a column ending in `_t` or `_at`.  Rows are
read by position, so only the SQL changed, not the Nim tuples.  Done as a squash (climbs' `002-selection.sql` joined its
`001`), which also took the items waiting for it: the stale comments of the fragments (climbs: `nch sector`, the
"(n/m) numbering", `-f`, "005 by hand"; names: the outlines are Natural Earth's, and a paragraph left from a migration;
ff: `nch models`; user: "TODO.md, Task 7").  Checked: a fresh database made each way, its schema (columns, keys,
indexes, foreign keys, triggers, geometry columns) dumped, and the old one with the renames applied is identical to
the new.  `sector.name` (and `activity.name`, `start_place`) keep null for "not looked at yet" and '' for "looked, nothing to call
it" (the author: two meanings, each written one way, which the rule against "" allows; a flag beside the name was
proposed and rejected).  Left for later (TODO.md): `sport` and `sub_sport` going.  Rebuild: yes (`nch db --delete`, then import).

## A shade's stops (2026-11-23, the author's)

A shade's colours are now stops, `NAME-0`, `NAME-1` and any between (`NAME-0.5`), in place of `NAME-lo` and `NAME-hi`: a
value is interpolated (in HSV) between the two stops either side of it, so a ramp can pass through chosen colours.  A
theme read checks that a shade's stops run from 0 to 1, each place once, each giving the same colours, `#rrggbb`; a style
name may end in a stop's place (`fitness-0.5`).  The built-in themes have `default-0` and `default-1`.

## The ceiling of a model: heart rate that is a fault (2026-11-23, the author's question about 2022-05-17)

The ride of 2022-05-17 had an impulse of 1,275 (others that month: 80 to 255): its strap (a Garmin HRM3-SS) recorded 242
to 245 bpm for all 11,179 readings, three hours of zone 6.  Measured over the author's 1,001 rides with heart rate: only
that ride is above 186 bpm for more than ten minutes; a few have minutes of 186 to 212 (943: minutes 7 to 13, a dry strap
at the start) or scattered spikes; "stuck at one value" was no test (169 rides have a minute of it, at ordinary rates).
Decided with the author: a model's `ceiling`, 125% of the FTHR by default (193 bpm for 154: above the top zone edge, 121%,
so zone 6 can be reached), above which a reading is dropped when the impulse is worked out (where the FTHR is known; the
stored heart rate is never changed), leaving a gap that counts for nothing if longer than `max-gap`.  Said once, when
the impulses are worked out: "2022-05-17 07:35: 11,179 heart-rate readings above 192 bpm ... ignored".  The three places
that worked out missing impulses share `impulses.ensureImpulses`.  Rebuild: yes (a column of `ff_model`).

## `--near` quickly (2026-11-23, the author's report: `activities --near providencia --select` took seconds)

The route test was the exact distance on the ellipsoid for every route whose box met the circle: 3.5 s for the author's
1,100 routes around Providencia, where nearly every route's box meets it (against 0.02 s for `--all`).  Now, in the same
query, the distance in degrees (planar: 0.18 s) decides the routes that are surely within or surely beyond, with bounds
worked out from the point (`near/distance`), and only those near the edge get the exact distance: the same answer (checked
at five points and radii on the author's routes, and in a test near the edge at three latitudes), 3.4 s to 0.21 s.  Used
by `activities --near` and `climbs --near`.  Also `--select` made the search twice (the ids to keep, then the rows to
show); the rows are now read as the selection they have become.  Rejected: `PtDistWithin` (as fast, but it found 1,113
routes where the exact distance finds 1,100).

## The calendar shaded by a value (done 2026-11-23, step 4 of the `ff` rework: the rework is done)

`nch calendar [SUBJECT] --shade NAME`: the background of each day shows a value (the point `calendar/shades`: `ff` gives
fitness, fatigue and form of the first selected model, each third of a day at its end; `activities` the impulse of the
selected activities, a day each), scaled from the lowest shown to the highest, with a legend line (what, the two ends and
a strip of the colours).  The subject's days stay in the foreground.  Exact colours, without a second way of styling:
the author's idea of a style named `NAME,FRACTION` (`line.shaded`), which `theme.lookOf` alone resolves, interpolating in
HSV between the theme's `NAME-lo` and `NAME-hi`, else `default-lo` and `default-hi` (both built-in themes have these; a
theme read checks the pairs); so truncating, wrapping, table bands and the alt rows pass it through (tested).  My first
proposals (16 named levels; a field on the span) were weighed with the author: the field would have been dropped by every
function that rebuilds spans.  `--detail N` replaces `-v` (and the `--full` planned): 1 the months with a mark, 2 every
month in their range, 3 to this month; the default is 3 for a curve, else 1.  `calendar/background` is now
`calendar/days`.  Without colour, or with a theme lacking the colours of a shade, `--shade` fails saying why (a theme
edited in the cache is never replaced by a newer system standard, so it does not gain `default-lo`).  `tools/look.nim`
shows each shade of a theme with the program's own interpolation.

## The plot view, and `nch ff` manages the models (done 2026-11-23, step 3 of the `ff` rework)

`nch plot [SUBJECT]`, the third view (`plot` package, point `plot/frames`): a live page that draws a subject's frames, a
panel each, with Observable Plot (lines, or bars a day wide, as each frame declares: no drawing scripts), and `--file`, a
CSV a frame (`time,series,value`).  The models are the subject `ff`: fitness, fatigue and form of each selected model,
scaled by its scales, exact at the day-ends and either side of every impulse (so each ride's jump is drawn where it is);
`--file` says each one's latest value and how it stands among the days before.  The activities give their impulse per
day, worked out with the first selected model.  `--after`/`--before` are in the page's address.  The author's choices
(2026-11-23): those, and the `model` package renamed `ff`, taking in the old `ff` (the chart: deleted, with its
`--hourly`, `--utc`, `--model`, `--stdout`); `nch models` is `nch ff`.  E7: what a view does with its web options is
`web/view.runView`, used by `map` and `plot`.  Found on the way: the server served a worker's page or GeoJSON only, so a
CSV frame could not have been fetched (now it can, tested).  Rebuild: yes (the `ff` fragment is the old `model` one).

## Models, the first editable type (done 2026-11-23, step 2 of the `ff` rework)

`nch models` lists, adds (`--add NAME [--base NAME]`: the base's values, then those given), edits (`--edit NAME
[--rename NEW]`) and deletes (what `--names PATTERN...` lists, after `ask`) the models, and keeps a models selection
per user with the steps of `subject/steps` (`--all`, `--select`, `--also`, `--within`).  Decided with the author: the
command stays `nch models` until step 3 renames it `ff`; the built-in `default` is selected for every user and otherwise like the others (edited, deleted; a rebuild makes it
again); the chart keeps
`--model NAME` until step 3.  A model gained its scales (`fitness-scale` 1, `fatigue-scale` 5, so the chart's options
went) and its tag patterns (`ff_model_pattern`: an activity counts if it has a tag matching each; `impulses.userLumps`
filters, so patterns change no impulse).  An edit that changes what the model makes of the heart rate (gamma, zero, one,
max-gap, zones) deletes its impulses (`calc.sameImpulse`).  Names are written and matched as tags are (unique case and
accents aside: `ff_model.folded`); the chart's cache file is named by the model's number, since a name may hold `:`.
The built-in models are selected for every user (a trigger on `user`, and the seed).  The shared piece is the
`editable` package (dev/editable-objects.md, "Built": a typed declaration, the SQL left to the type).  Also:
`calc.problem` is an `Option` (it returned "" for none).  `model/001-schema.sql` was edited in place: rebuild.

## The impulse per stretch, exact curves (done 2026-11-23, step 1 of the `ff` rework)

As decided in dev/ff.md: the impulse is kept per stretch of riding (`segment`), one lump at its impulse-weighted centre,
and fitness and fatigue are exact sums of decaying lumps at the times wanted, on no grid.  `model/calc.stretchImpulse`
replaces the hourly buckets; heart rate in a pause goes to the nearer stretch (cut half way through the gap), each piece
between two readings counts at its middle, and every stretch gets a row (0, at its middle, when there is no impulse), so
an activity with heart rate but no impulse is worked out once instead of on every run.  The table `impulse` is
`(activity_id, model_id, n, centre_t, value)`; `model/impulses.userLumps` reads a user's lumps for `ff` (which no longer
reads `activity` and `file` in SQL, so no longer depends on `importer`).  `ff/curve.curveAt` gives the curve at any
times; the rows are the ends of the timezone's days (a half-hour timezone's too, no longer the last whole hour before)
or of the clock's hours, and the latest values are as of now rather than of the last whole hour.  `tools/ffcompare.nim`
(the measurement, in dev/ff.md) went with the buckets it used.  On the author's database (997 activities with heart rate,
1,724 stretches, worked out in 0.3 s) the day-ends moved by at most 2.0 in fitness and 4.5 in fatigue, the hourly grid's
error as measured.  `model/001-schema.sql` was edited in place (a squash of `model`): rebuild with `nch db --delete`, then
import.

## Styled text, done once (done 2026-11-19)

The styling had grown six ways of saying a piece's style: `ui/style` spans (names checked when compiled), markup,
`core/ruled` cells (names as plain strings, since `core` could not import `ui`), backticks drawn as `cmd`, invisible marks
(shift out/in, for the option column and synopses, so that columns could be laid out before drawing), and box-drawing
characters drawn in `hide`.  The cause: help and views were built as strings and styled afterwards.  Chosen (option A of
three, with B's way of writing): one styled line type in `core/line.nim` (`Span`, `Line`, one wrap, used by the one table,
`core/ruled.nim`); the drawing (`lookOf`, `render`) in `core/theme.nim` and `show`/`showAll` in `core/globals.nim`, so that
`usageError` draws a usage; the usages and the views of `nch packages` built as lines (`usage.synopsisLines`,
`optionLines`, `usageOf`, `heading`; "usage:", "commands:" in `em`), so the marks, `Cell` and `wrapCell` went; the style
names one list (`line.programStyles`, adding `file`), checked when compiled and tested against the built-in themes;
markup delimiters `<style text>` instead of `[style text]` (`[` is in every synopsis), values never parsed; backticks
stay the shorthand for `cmd` in prose.  Rejected: (B) all printed text as markup (values would need escaping), (C) merging
`Cell` into `Line` only (the marks stay); `(:name ...)` as delimiters (`)` is common in prose).  Found on the way: in Nim
2.4.0 `unicode.strip(s, leading = false)` leaves a string of only spaces as it is (`strutils.strip` does not), so
`line.nim` takes only the rune functions from `unicode`.

## Styles, themes and markup (done 2026-11-18)

Colour on the terminal was a fixed palette of six colours named in code (`ui/palette.nim`, `span(text, red, bold = true)`).
The author asked for it to be formalised: a few named styles, their looks in a file, markup to write styled text, and a way
to switch between files.  Built in five steps, each discussed first:

* **Styles are names; looks are the theme's.**  A theme file (`core/theme.nim`) gives each style any of fg, bg,
  weight (bold, normal, dim: one attribute, as terminals switch bold and dim off together), underline, italic, reverse;
  what a style leaves out it keeps from the style around it, so styles nest (a style that only underlines keeps the colour).
  `default` surrounds everything, and inline goes back to the plain look.  Colours are `#rrggbb` (true colour), the sixteen
  of the terminal's palette, or `terminal`; booleans are `yes|no` (a bare flag could not switch underline off inside an
  underlined style).  The author tested what modern terminals show (true colour, bold, dim, italic, underline, reverse).
* **No fixed set of styles** (the author: "we don't need a fixed set").  The names the code may use are those of the built-in
  `dark.txt`, checked when compiled (`span(text, "bad")`, `styleName"select"`, `styled"..."`); a style that a chosen theme
  lacks changes nothing (option (a) of three: simpler than filling gaps from the built-in theme, or refusing a partial theme).
* **Markup** is `[style text]` (the author: less typing than open/close tags), escapes `\[ \] \\`; doubling cannot work
  since `]]` closes two styles.  A style may run over a newline, but each line is drawn on its own (it starts its look and
  ends with a reset), so a line can be cut or printed alone.  In code, `styled"[good imported] {n} files"` (a macro: the
  markup is read when compiled, errors point at the literal; the values are put in by `fmt` and are plain text, so a name
  with brackets is not markup).  Option (c), markup parsed at run time everywhere, was refused: escaping every value by hand,
  errors found late.
* **Which theme**: files `NAME.txt` in the cache's `system/themes/` (the built-in dark and light unpacked like the other
  bundles), chosen by `--theme`, `$NCH_THEME`, the relative link `system/themes/.current` (the author's choice of how a choice
  persists), `$COLORFGBG`, else dark.  A theme that cannot be used is warned of and the built-in dark used: how text looks
  is not worth stopping a command for.  The theme's type is in `core` so that `Globals` carries it (as it carries the log).
* **Everything a person reads is in the theme** (option (a) of two, the author's): `default` applied only to styled spans
  made some plain text look different, so commands write with `g.say`/`g.show`/`failure(g, ...)`, and a test forbids
  writing to the terminal any other way (except output for programs).  A selected row is one span (`style.merged`), so a
  style with a background runs on across the columns; the comma before "N match selected" is outside the style.
* **The web pages keep their own colours** (option (b) of three): they are always on white, whatever the terminal's theme,
  and most of their colours are drawing colours with no meaning (routes, heat, gates); a `web=` colour per style would have
  been the same in every theme.  `palette.nim` went; each template has its colours written in it.
* The tool `tools/look.nim` shows text (or a sample) in a theme, so themes can be tried without nch.
* **Where there is no colour** (NO_COLOR, a pipe) the selection is in brackets, as the calendar already marked a day
  (`[05]`; the author chose brackets for that, and a mark only without colour, option (a) of three): a selected row of
  `nch activities` is `[...]`, every line a column further in; a selected attempt of `nch climbs -v` has its `[` in the
  indent.  In colour, a marked day of the calendar is a band with the spaces either side of it (`" 05 06 "`), and `render`
  starts a look only where it changes.

## Overlap of climbs in SQL (done 2026-11-11; REVIEW.md step 12, first part)

`climbs/overlap.nim` asks SpatiaLite whether a climb found is a stored one (`isRepeat`) and which stored climbs are near
copies (`nearCopies`, for `nch climbs --duplicates`); `inHull`, `insideShare`, `overlapsBothWays` and the n-squared loop
in `duplicateGroups` are gone.  The rule the author gave for choosing: spatial work right after data leaves the
database (or just before it enters) goes to SpatiaLite; data that starts outside, is processed and stays outside does not,
and we do not rewrite spatial algorithms the library has.  Decisions and why:

* **Measured on the author's database (183 climbs)**: the Nim code found 28 near-copy pairs in 3.4 s, and 78 repeat pairs;
  the SQL found the same pairs both times.  `nch climbs --duplicates` printed identical output, 3.49 s before and 0.50 s
  after.  Speed came from the spatial index (463 candidate pairs instead of 16,653) and from `ST_Simplify` at 2 m, which
  changed no answer (1 m, 2 m and 5 m gave the same pairs; buffers with 4, 8 or 30 segments the same).
* **Metres**: each pair is projected to the UTM zone of the first (`ST_Transform`), where a 25 m buffer is 25 m.  Both
  climbs go into that one zone, not each into its own, so a pair that straddles a zone line is still found (own-zone
  was 0.52 s, this is 0.79 s for the whole table).  The buffer has round ends where the Nim hull had flat ones; no pair
  changed.
* **Gate crossings stay in Nim** (`match.overPaths`).  A prototype found the same crossing times as the stored efforts (24 of
  24 and 229 of 229 within 0.5 s) but had to build 2.4 to 3.9 million per-second segments from `coords` for one sector (3.5
  to 5.5 s, then 1 to 1.7 s to test them), left the length test, the shortest-first choice and the stretches still to do, and
  would stop working when the per-second data becomes arrays (TODO step 9): the ride is data that starts outside the
  database as a series, which is the author's rule for leaving it.
* **Route shape stays in Nim** (`names/shape.nim`; prototyped 2026-11-11, not built).  Nim: `shapeOf` over all 1,108 routes of
  the author's database is 274 ms (0.25 ms a ride; reading the positions is the cost, 1.2 s).  SpatiaLite resamples a route
  (`ST_Line_Interpolate_Equidistant_Points`) but returns NULL for a route in several parts (236 of the 1,108: a ride with
  pauses), and the rule is about the order of points (the index of the turning point, the first third of the way back),
  which SQL cannot index: taking the points out one by one is quadratic (187 points 6 ms, 546 points 46 ms, a 97 km ride
  about 0.6 s).  The author's idea, a single-part route stored beside the multi-part one for when segmentation does not
  matter, removes the first problem and the second too: with one line, `ST_Line_Substring` splits it at the turning point
  and the retraced share is the buffer-and-intersect of the climbs.  Tried with the parts joined by text (a stored
  single-part column would not need that): 1,076 of 1,108 rides get the same kind (97%), the 32 that differ are 16 mixed to
  out-and-back, 13 out-and-back to mixed, 2 mixed to loop, 1 one-way to out-and-back (a measure along a line is not the
  measure at sampled points, so the thresholds, settled on real rides, would need looking at again), but it takes 3.2 s
  against 0.27 s, and SpatiaLite has no function for *where* the farthest point is (`ST_MaxDistance` gives only the
  distance; I cut the circle out of the line with `ST_Difference` and located its centroid, a workaround).  The naming code
  also still needs the points and the turn in Nim afterwards.  So: not worth it.  The single-part route is still a good
  idea for the other consumers (TODO step 7, features along the route; step 9, a simplified `route`).
* **Features along the route stay in Nim** (`names/activity.nim`, the "via" of loops and mixed rides; prototyped 2026-11-11).
  SQL, on a single-part route made by joining the parts: features in the box of the route, kept if within 2 km of the line
  (`ST_Distance` with the ellipsoid) and not within a third of the furthest distance of the start, then the same ranking by
  kind and distance.  The answer: for the 560 loop and mixed rides it names the same place as the stored activity name for
  553 (98.75%; the 7 others pick another town, probably at the 2 km edge, where Nim measures to points every 50 m and SQL
  to the line, not looked at further), but it takes 16 to 60 s against a few seconds for all of naming in Nim (6.2 s for the
  1,112 activities, shape and everything else included).  A route covers thousands of features in its box and each costs a
  point-to-line distance on a line of hundreds of vertices; prefiltering by the coarse line or a buffer did not help
  (SpatiaLite's `ST_Intersects` does not use prepared geometries).  The Nim grid looks a feature up in constant time.
* **Cells of names stay as they are** (`names/features.nim`, `names/countries.nim`; measured 2026-11-11 on Chile, with copies of
  the real cached files and a fresh database).  `missingCells` (a count per cell) is under 1 ms for 20 cells; `countriesOfCell`
  (row-by-row inserts) is 0.15 ms per new cell (400 in 60 ms); `ensureCells` is 75 ms for a first new cell, 138 ms for another
  (the file is unzipped and parsed again for each batch of missing cells), 561 ms for a 5x5 box, 1.96 s for the whole country
  (38,480 features); `ensureCountries` is 1.8 s, once per database.  A cell already loaded is never read again (`coverage`).
  Nothing worth moving into SQL.  The author's idea, writing the rest of the file back in four quadrants around each cell read
  (a spatial tree built lazily on disk), and my simpler one, one indexed file per country, would only matter for a large
  country (US, Russia) with rides scattered over many areas, not timed; kept as a low-priority note in TODO.md.
* **`haversine` in `landmarkAt` and `featuresAround` stays in Nim** (`names/landmarks.nim`, `names/suggest.nim`; measured
  2026-11-11 on 14,203 Chile features, with `ST_Distance(..., 1)`, the ellipsoid, in a query per call).  `landmarkAt`: 5
  landmarks, 500 calls, 7 ms in Nim against 21 ms in SQL; 1,000 landmarks 0.8 s against 2.3 s.  `featuresAround` (box by
  the index, then distance, sort and limit 30): 300 calls, 20 ms against about 95 ms; the same rows in all but 7 of 300 (the
  distances differ by about 0.2%, ellipsoid against sphere; the 7 not looked at, probably features at the radius edge).  A
  query per call costs more than the arithmetic it replaces.  The data does start in the database, so this is not the
  author's rule against it; set-based SQL over many positions was not tried.  The loop that measures landmarks to the route
  (`names/activity.nim`, "via") was not prototyped: the route is a Nim value (the sampled shape in flat metres).
  See "For the next whole-system review" in TODO.md.
* **`attempts.summaries` is SQL now; `map climbsOf` stays** (`climbs/attempts.nim`, `map/command.nim`; measured 2026-11-11 on a
  copy of the author's database: 183 climbs, 4,493 efforts).  `summaries` was three queries per climb with the ranks in Nim:
  46 ms; the same as two queries for all the climbs (the attempts with `rank()` and `count() over`, each person's best with
  `row_number()` then `rank()`): about 11 ms.  Nobody notices 35 ms; the reason was the code it deletes (`rankOf`, `BestRow`'s
  table, both ranking loops, `sequtils`).  A person's best is the fastest ride, the earlier of two equal ones (the author's
  choice; the old code took whichever came first), and riders with equal bests are ordered by that ride, then by user.
  `climbsOf` (one query per climb) is 50 ms against 53 ms for one query for all: the time is `AsGeoJSON` writing 2.7 MB of
  geometry, not the number of queries.
* **Shrink, first part (2026-11-11, TODO step 8)**: `text/templating` keeps `{{name}}`, `{{{name}}}`, `{{&name}}` and comments
  (the pages use nothing else; `page.css` and `page-style.json` have comments); sections, inverted sections, lists and scopes
  are gone, and a flag is text (`true`, `false`): 292 lines to 182, its tests with it.  `fit/decode.nim`: the fast and the
  dynamic paths of `decode` shared the unknown/plain/other dispatch, now `emitSlot`; plan building (`ensurePlan`, `addSlot`)
  likewise; the CSV is identical to the SDK's on 26 of 26 files.
* **`map` and `ff` made consistent (2026-11-12, TODO step 8a)**: one convention for every command with a page.  The options
  allowed in an address are explicit (`--selection` was `--bits`), and `--state` (was `--check`) is the fingerprint of the
  data a plot is made from; both say "for urls" in their help.  A file is named by the command and 48 bits of a hash (proquint
  words) of the whole pinned address, because a selection is explicit and too long for a name; it is one way, which is enough
  since the address is always at hand.  `ff` spells its defaults out (the model, the last day) in the pinned address, and the
  computer's zone goes into the hash though not into the address.  `map`'s state is one fingerprint of the activities'
  content, their routes and the climbs, without the program's version (a plot remade after a new build is the same data and
  parameters); the climbs go when they become a layer.  A pinned address whose file is there is served without working
  anything out; if the file is gone it is made again only when the state is the same, else an error that gives the live
  address.  `--worker` stays (a live address has no state yet, so the server needs the command to say what the current one is:
  its third line is the pinned query, which the server redirects to); the author wants it for later plans.  No collision
  check anywhere (the author, "we aren't going to have 17 million plots in cache"): the loop, the request and the key of the
  inputs written into the GeoJSON, and the in-place rebuild are gone, and so are `fileStem`, `parseStem`, `cache.inputsKey`
  (now `stateKey`, no code part) and `selection.stateOf`.  Every page is pinned by `state`: `pageOf` lost its pin.  The class
  of bug "an input missing from the fingerprint" has its tests in `map` (each table it reads changes the state) and, for `ff`,
  in `model` (`inputKey`: the FTHR, the model, the activities with heart rate).
* **The efforts layer broke the page (2026-11-12, found by the author)**: "could not load the routes: TypeError: can't access property min, t is undefined".  The
  dots at the ends of an effort were added straight to the map (`.addTo(map)`) before the map had a view; that made Leaflet's canvas renderer early, and the
  layer groups added before them (the climbs) then added their lines to a renderer that was not set up yet.  Every older layer was inside a group.  The dots are in a
  group of their own now.  My stub of Leaflet could not have shown it; running the page in node with the real Leaflet 1.9.4 and jsdom reproduced it at once and showed
  that routes, climbs, gates and heat were fine (`tools/pagecheck.js`, by hand, needs `npm i jsdom leaflet`).  The lesson: look at the page with the real library
  before saying it works, and a layer that draws must be in a group.
* **Map layers `gates` and `efforts` (2026-11-12)**, to look at how climbs are matched (the gates have no direction, TODO 1b): `--layers routes,efforts,gates`.
  `gates` draws each climb's start and finish line from `climbs/match.gateLines` (the same gates `overPaths` uses, defined once); `efforts` draws the part of each
  selected ride between the stored start and finish time of an effort on a climb, thick, with a green dot at the start and a red one at the finish.
  Tried on activity 2 of the author's database: five efforts, and the one on climb 62 is 967.1 s, the stored time of the switchback example.  Both
  are inputs of the state only when drawn.  Found by the test of the new feature: `formatFloat(x, ffDecimal, 0)` writes "1253." and that is not JSON.
* **The scale of the grid, measured (2026-11-12)**, on the author's 6.2 M samples of 1,112 rides, to see whether 1/1024 degree (109 m by 91 m at Santiago) is the right
  stored size.  Visit rows written at import (distinct cells; samples that jump over a cell, which the visits-at-samples definition would miss):
  435 m 181 k (4.7 k; 16), 217 m 353 k (10.7 k; 34), **109 m 685 k (23 k; 65)**, 54 m 1.25 M (50 k; 47,434), 27 m 2.10 M (106 k; 310,377), 14 m 3.50 M (231 k;
  448,671): the rows roughly double as the cell halves; below about 100 m samples start to skip cells and the visits would need the cells a straight
  segment crosses filled in.  The overlap that matters (how much of one ride's cells another ride on the same climb shares, median over 25 rides of the three
  most ridden climbs): 109 m 88 to 93%; 54 m 62 to 85%; 27 m 33 to 82%; 14 m 15 to 63% (the narrow El Arrayán drops fastest, the wide Cerro San Cristóbal
  least): cells have to be bigger than the noise and the rider's wander across the road, so about 50 to 100 m is the floor for "the same road".  The climb
  candidates at coarser cells (3 by 3 blocks, from the stored visits): all 4,217 pairs of ride and climb with a stored effort found at every size from 109 m to
  1.7 km; the precision falls from 54% (7,879 pairs) to 9% (48,029 pairs) and the search from 0.8 s to 7.5 s.  The cost at import at 109 m: writing the cells took
  0.44 s of 3.9 s for 150 files (88,485 rows against 813,632 coordinates), about 4.9 us a row, 5 to 8 times a coordinate row because the cell index is written in
  random order.  Conclusion: 1/1024 degree stays, the sweet spot of overlap, size and the gaps between samples.  For a finer heat map the way is on the drawing side
  (smooth the counts, soft circles), or a finer level computed from the coordinates for the window in view (about 7 s over the whole library).
* **Cells step 5 not done (2026-11-12, the author and the assistant)**: moving the via search of loop and mixed rides to SQL on cells was dropped.  Nim measures each
  feature to the route resampled every 50 m (segments, a grid to skip the far ones) in 0.7 s for the 560 rides; SpatiaLite measuring to the true line
  took 16 to 60 s (and a coarse-line or buffer prefilter did not help: `ST_Intersects` does not use prepared geometries); the review's cell
  version took the same as Nim, and only because it measures to the centres of the cells the route visits (about 70 m off; 13 names change), with a place table
  to keep.  The author's reading: Nim wins because it can use a good enough approximation that avoids the slow exact GIS calculation, and doing that
  approximation in SQL means serious arithmetic there.  Revisit only if routes run through much denser places (the cost is the features in a route's box: local density, not the size of the country or of the
  data, which only the loading of cells depends on); a place table per cell is shared by all rides.
  The rest of the cells plan is done (cell functions, `route_cell`, the heat map, the climb candidates).
* **Cells step 5, the baseline (2026-11-12)**: naming all 1,112 activities of the author's database again (names cleared on a copy; online but with
  nothing to download; `NCH_PROFILE=1`; the 1,112 names come out identical to the stored ones: 1,056 with a name, 52 with only a start place, 4 with
  neither) takes **2.9 s**.  By phase: start place 1.30 s (45%, 1,108 calls of 1.2 ms: the features within the radius of the first point);
  the features along a loop's or mixed ride's route 0.54 s (732 calls) + making the names available (`prepare`) 0.12 s; the shape 0.35 s; reading the route
  0.24 s; the destination at the turning point 0.20 s; writing 0.07 s; the route grid 0.016 s; the author's landmarks 0.013 s.  So the "11 s" in TODO was out of
  date (reading `coords` as text is gone and the shape is fast), and the part the cells would replace (the via search over features: route grid, measuring,
  prepare: 0.68 s) is the same as the review's SQL prototype (0.16 s + 0.52 s).  SQL would be no faster; what it would give is deleting about 90
  lines of Nim (`RouteGrid`, the via block) at the cost of per-batch place tables.  The start place (the largest part) is a one-point lookup that stays.
  Timers for each phase are in `names/activity.nim` and `importer/naming.nim` (free when profiling is off).
* **Cells step 4 built: the candidates of the climb matching (2026-11-12)**: the box queries `sectorsNear` and `ridesNear` (a ride's box covers a city, so
  about 30 sectors a ride) are replaced by the cells.  `sector_gate_cell(sector_id, which, cell)` (`climbs/004`, a trigger on `sector` fills it for
  every writer; `005` fills it for a database made before) holds the cells within 100 m of each climb's first and last point (15 a gate at
  Santiago, more where a cell is narrower: `cell_dx`, `cell_dy`); a ride may have gone over a climb if it has a visit to the start block and, later, one to
  the finish block (`sectorsThroughSql`, `ridesThroughSql`).  The exact test `overPaths` is as before.  On the author's database (climbs cleared,
  1,112 rides) the **same 4,493 efforts and 183 climbs, byte for byte, in 17.4 s against 32.7 s**: the exact matching 13.1 s to 1.8 s (33,548 calls to 5,675), a new
  sector against earlier rides 2.0 s to 0.4 s, reading earlier rides 2.3 s to 0.5 s; the candidates query 0.3 s.  It remains: the repeat test 7.5 s, detection
  4.5 s, reading the rides 1.7 s.  Two lessons: the first version computed the gate blocks inside the query and SQLite scanned the ride's visits for
  every cell of every block (300 ms a ride, minutes in all): a table of the cells, indexed by cell, is what the join needs; and the author's earlier idea, that
  a stored footprint could go stale, is answered by the trigger.  A limit, accepted: a ride whose samples are more than 150 m apart where it
  crosses a gate (a GPS dropout) is not a candidate (146 of the 6.2 million gaps are over 100 m; none cost an effort on this data).  The test of the plan
  (`tests/db/test_plans.nim`) now says a `SCAN` of a subquery the plan made is not a table read.  The gates have no direction (TODO 1b): not changed here, so that
  this step could be checked against the efforts as they were.
* **Cells step 4, the baseline (2026-11-12)**: `ensureClimbs` on a copy of the author's database with the climbs cleared (1,112 rides, 183
  climbs, 4,493 efforts; `NCH_PROFILE=1`, two runs, 32.7 s each).  Matching each ride to each sector whose *box* meets the ride's: 13.1 s
  (40%; 33,548 calls, 30 sectors a ride, 390 us each); the overlap test "is it a repeat" (SpatiaLite buffer and intersection of a new climb
  against the stored ones the ride earned an effort on): 7.9 s (24%; 1,219 calls, 6.5 ms each); profile and detect: 4.7 s (14%); reading
  rides: 4.1 s (13%: 1.8 s the ride itself, 2.3 s earlier rides for a new sector); a new sector against earlier rides: 2.0 s (6%; 10,908
  calls); the box queries `sectorsNear` and `ridesNear`: 0.2 s (under 1%).  So the box queries are cheap; what costs is the number of exact
  tests that find nothing (the prototype's candidate passes by cells were 8,723 for every ride and sector, against 33,548 matches here).
  Timers for these phases are in `work.nim` (free when profiling is off).
* **Climbs are named at import, and `-f -f` (2026-11-12)**: the author found that after an import `nch activities --climb farell` said no climb
  had that name: the import found the climbs but only `nch climbs` named them (two steps).  The hook now does both, through one function
  (`climbs/naming.nameClimbs`, which `nch climbs` calls too), and says a second line ("named N climbs: ...").  `importer/after` gives a contribution an
  `AfterContext` (the run's `Globals`, the `Show` of the live lines, a `Say` for a line, as the downloads use) and a contribution
  returns the lines it has to say, and may raise a `DownloadError` (a warning, as for the activities' names).  `-f -f` skips the five-second pause of
  every delete: `confirm` has the one `forceOption` (a `Force`: no, yes, now) and `pause`, replacing four copies of the flag and of the countdown
  (`activities`, `users`, `db`, `climbs`; `landmarks --delete` has no pause and keeps a plain `-f`).
* **The climbs are worked out by an import (2026-11-12)**: `climbs` contributes to `importer/after` (`climbs/imported.nim`), so that the wait is
  at the import, which already names the activities, and not at the first `nch climbs` or `nch map`.  It works out every activity not
  yet in `climbs_done` (so a re-import catches up) and says "done: climbs for N activities: M new climbs, K efforts"; one that fails does not
  undo the import.  `nch climbs` and `nch map` still work out what is lacking (idempotent), for an old database or a failed step.  The import shows the same two live lines as `nch climbs` while it works ("climbing 120 / 1,112 activities", then the climbs and
  efforts), through a `Show` channel the importer gives each `importer/after` contribution (library code does not print; on a terminal the
  importer draws it, throttled, and leaves the last frame only if something was drawn; otherwise nothing).  Tried in a pseudo-terminal on a
  copy of the real database with the climbs cleared: the whole library 27 s.  One flaky test seen once under load, the download spinner's
  thread (`tests/download/test_fetch.nim`), passes alone and on a rerun.
* **The heat map, cells step 3 (2026-11-12)**: `nch map --layers routes,climbs,heat` (default routes,climbs; the layers are a set of
  the address, `layers=`, and of the file's name).  The cells of `route_cell` of the selected activities are counted at three levels
  (`cell_coarse`: about 100 m, 870 m, 7 km) into polygons with `visits` (rows) and `rides` (distinct activities); the page shows the
  level that suits the zoom (the style file says from which: 14 and 11), under the routes, shaded on a log scale, with a popup.  Only what is drawn
  is an input of the state: a heat map has the content of the activities only, so a change to the climbs does not touch it and it does
  not work the climbs out.  On the author's library (a copy): heat alone 0.84 s and 6.3 MB (23,445 + 1,980 + 115 cells), the default
  5.3 s and 18.8 MB.  The page script was run against a stub of Leaflet in node (the level chosen at each zoom, 16 to 5, with no
  flicker); it has not been looked at in a browser.  Found and fixed on the way: **`nch map` failed on any selection with a ride that
  has pauses** ("NumPoints(geom) is null"): `routesKey` counted points with `NumPoints`, which is null for a route in more than one
  part (236 of 1,108), and every test used single-part routes; it is `ST_NPoints` now, with a test.  And the server now redirects to
  one spelling of an address (a comma in a value was written raw by the command and percent-encoded by the server).  The heat is
  visits, not time (the author); colour along a route by speed is a way of drawing the routes layer, not a layer, and needs the
  samples (after the arrays).
* **Cells, steps 1 and 2 built (2026-11-12, TODO "Spatial data as cells")**.  `geo/cells.nim` (pure: the cell id, `coarsen`, `centre`,
  `reach`, sizes in metres) and the SQL functions of `db/functions.nim` (`cell`, `cell_coarse`, `cell_lon`, `cell_lat`, `cell_dx`,
  `cell_dy`; null in, null out; a level outside 0 to 16 or a negative radius is an error of the statement).  A property test (random
  points and bearings at ten latitudes) holds `reach` to metres at every latitude and fails if the reach is made fixed; it also
  found that `iy` shifted arithmetically (a grid number of 2^31 or more came out negative).  `route_cell(activity_id, cell, t_in,
  t_out)`, one row for each visit (a run of consecutive samples in one cell), is written by the importer in the same transaction as
  the samples (`importer/visits.nim` is the definition; samples off the Earth are skipped and the run goes on across them), and
  `importer/004-route-cell-fill.sql` fills it from `coords` for a database made before it (a legacy step like the others: delete at
  the next squash).  On a copy of the author's database the first open after the change took 13.6 s and the file grew from 472 to
  510 MB; the rows are the prototype's exactly (684,856 visits, 1,108 activities, 23,445 cells).  Three invariants hold over it
  (visits in order and disjoint; each starts at a sample in its cell; an activity has visits exactly when it has positions), and
  `nimble invariants [PATH]` now opens the database as the program does (it has the SQL functions) and passes the path on, which it
  did not.  A test holds the importer's rows to the shipped SQL's on a real ride.
* **Third review (cells): `/oppose`, and the decisions (2026-11-12).**  The objections: the speed claim is about a rebuild (a full
  import is about 150 s, the climbs 56 s once, naming 11 s; a new ride costs tens of milliseconds), and reading `coords` was most
  of that, which the arrays remove on their own; the "35 MB against 363 MB" row leaves out that the arrays are needed anyway; the
  climb row has no baseline; the place tables bake in the naming rules (a rule or GeoNames change needs a version key); the prototype's
  ±1 coarse cell (1/32 degree) misses a 2 km radius above about 55°N (3.48 km times cos of the latitude is 2.0 km at 55°); "a
  coarser cell is a shift" is false for the packed id (the two halves are shifted apart); dropping `route` would move the map's
  SimplifyPreserveTopology into Nim.  Checked and not a problem: gaps between samples that skip cells (146 jumps over 100 m in 6.2 M
  pairs) and visits at a cell boundary (1.49 visits per cell, at most 4.2).  The author's answer: the case for cells is the same
  speed with less Nim, and the heat map, which is wanted soon, so cells are a gain even where they are no faster.  The 13 of 560
  vias that differ from the stored names were looked at one by one: five rides of one loop (San Luis against Puente Alto, Pirque,
  El Peñón: the author finds the SQL names clearly better), five near La Florida (a 50 m gap; one by 12 m on the cutoff), three at 54°N
  (1 to 6 m ties); all are ties between places the ride passes, which the cell error (about 70 m) decides, so the same loop can
  get different names on different days.  The author's decision: accept (names are what the cells give; revisit with experience;
  the alternatives were an exact tie-break in Nim among candidates within the cell error, or a rule nearer the turning point).
  The heat map counts visits (rides per cell is close enough if cheaper), not time.
* **Small items closed (2026-11-12)**: the FIT target's replay of saved failures was already there (`tests/fit/test_fuzz.nim`; the
  directory is empty because nothing has been saved), so step 1 was done; a fuzz run of the FIT target after the `decode.nim` changes
  of step 8 was clean.  Tab completion: a test that every option's values, for every command, make no cache file and leave the
  database as it was (offline and read-only); a test that runs the bash function in a real bash against a stub with awkward
  names (spaces, quotes, `$`, `;`, `&`, brackets, `*`, `~`, `!`, `` ` ``, accents, backslashes), as candidates and as typed.  It
  found one bug: the words typed were unquoted by removing every backslash (a name with a backslash never matched); `_nch_unquote`
  now reads the quoting as bash does.
* A climb whose route cannot be read is still an error in the duplicates report (the sql would otherwise skip it).
* The "80.%" and "25. m" in the report and the `--duplicates` help (`:.0f` keeps the point) are fixed.

## Tab completion (done 2026-11-10; REVIEW.md step 10)

`nch --install-completion [SHELL]` writes the script where bash-completion finds it (new shells have it on the first tab,
nothing in `~/.bashrc`); `nch --show-completion` prints it; the hidden `nch __complete WORDS...` answers it.  Decisions and why:

* **Options describe themselves; the registry reads them**: `OptDoc`, `Completion`, `Arity` live in `core/optdoc.nim` and each
  command declares `options:` from the spec that parses it, so what the shell offers cannot differ from what is accepted.
  `core/complete.nim` is the algorithm (commands, options, fixed words, files, a provider's values).
* **A provider on the option, not a registry of sources** (the author asked why a new extension point; the answer was that there
  was no good reason): `Completion` is a variant, `ckDynamic` carries `proc(g: Globals, typed): seq[string]`, written next to
  the option (`--climb` rides on the existing `activities/criteria` contribution).  No names to keep in step.  A source below
  its data would need an extension point then.
* **Guards are structural, not conventions**: `__complete` makes its own `Globals`, `readOnly` and `offline`, so a provider
  cannot create a file, migrate a database, write, or download (found: `openStore` on a missing path made a 577 KB database).
  `openReadOnly` (`db/store.nim`) opens with `sqlite3_open_v2` because `db_connector` only binds `sqlite3_open` (no flags; URIs
  are not enabled in the system SQLite).  Rejected: `tiny_sqlite` (has `dbRead`, last updated 2023, would replace the whole `db`
  layer) and `sqlite3_abi` (bundles its own SQLite, which would meet SpatiaLite's).  Measured: a read-only session opens in
  1.2 ms, a read-write one in 12 ms; `nch packages` starts in 4.4 ms.
* **Silence**: nothing is written to stderr during completion (the prompt is not redrawn, so a message garbles the line); a
  provider's `StoreError` (no database, another version) is no offer.
* **Case and accents**: providers match whatever the case and accents, as `--climb` does; bash replaces the word typed with the
  candidate (`f` becomes `Farellones`).  (A first test seemed to show it appending: the raw terminal bytes hid the backspaces.)
* **`--climb` is offered the words of climb names, `climbs --edit` the whole names**, quoted by the function.

## Conventions

* **No compiler warnings** (checked 2026-11-04 with Nim 2.4.0, building everything from scratch with `-f`: the
  program, the debug build, the tools, the tests and `csvreport`).  Keep it so: a new warning is fixed when it
  appears (an unused import is removed; an import for its side effect is made explicit, as `useTestCache()`).
  `nimble csvreport` no longer hides warnings.

### Error handling

Four kinds of things go wrong, and each has one mechanism:

1. **Bugs are Defects.** A violated precondition or a "can't happen" case uses
   `doAssert`/`raiseAssert` (or the built-in bounds checks).  Never caught, never turned
   into a warning, so tests fail loudly.  A table lookup that must succeed uses
   `must`/`mustMut` (`src/nimchoo/lookup.nim`), which asserts instead of raising
   `KeyError`.
2. **Input we cannot use is an exception**: a corrupt FIT file, a bad profile, a file that
   is not an xlsx.  All are subtypes of `NchError` (`src/nimchoo/errors.nim`:
   `FitError` with `offset`, `ProfileError` with `sheet` and `row`, `XlsxError`), raised
   with the `raiseFit` / `raiseProfile` / `raiseXlsx` helpers, and listed in
   `{.raises.}`.
3. **Ordinary absence is an `Option`**: a bad (invalid) field value, an unknown base type,
   a missing field.  No sentinel values.
4. **Oddities we can recover from are warnings**, collected on the tokenizer/decoder
   (`warnings`; the reader merges them in file order), never logged or printed by library
   code.  Each is a `Warning` with a `WarningKind` (`src/nimchoo/warnings.nim`), so callers
   and tests act on the kind, not the text.

Rules that follow:
* `try` only at boundaries: the CLI, and where a third-party or `std` call is wrapped into
  one of our errors (`xlsx.nim` wraps `parsexml` and `zippy`).  Never
  `except CatchableError`/`KeyError`/`Exception`, and never turn a caught bug into a warning.
* Every module starts with `{.push raises: [].}`, so a proc can raise nothing unless it
  says so: procs that can raise declare exactly what (`{.raises: [FitError].}`; file
  readers also `IOError`), and the compiler checks it.  `std` calls that can raise are
  wrapped into our errors or declared.
* **CLI contract** (`src/nimchoo/cli/common.nim`): a command's `run(args): int` is
  `{.raises: [].}`; it returns 0 for success, 1 when the work failed (unusable input,
  I/O error) after one line on stderr and no trace, and 2 for a usage error.  Anything
  else that escapes is a bug and is allowed to crash with a trace.

### Coding style

What the code does today; new code should look like the code around it.

**Language and dependencies**
* Nim 2.2, standard library first.  One third-party dependency (`zippy`, for inflate);
  no C libraries.  Compiler-checked is better than convention (`raises`, `case` over enums).

**Layout**
* 2-space indentation, no tabs, an informal 80-column limit (wrap long expressions; a
  few lines run to 100), one blank line between top-level declarations.
* Every module opens with a `##` comment saying what it is for, and `##` documents each
  exported thing (and non-obvious private ones).  Comments say *why* (provenance,
  a choochoo behaviour we kept or dropped, a spec quirk), not what the next line does.

**Naming**
* `camelCase` for procs, variables, fields and constants (`fitEpoch`, `exitOk`);
  `PascalCase` for types; lower-case one-word module names (`basetype.nim`).
* Enum members carry a short tag of their type: `wkDataSize` (`WarningKind`), `vkInt`
  (`ValueKind`), `fkPlain` (`FieldKind`), `tkMapping` (`TypeKind`), `btUint8`
  (`BaseType`), `evRecord` (`EventKind`), `tokData` (`TokenKind`).
* Export with `*` only what other modules need.  `export` is used only to re-export a
  module's own public types (`errors`, `profile/model`).

**Imports** (one block at the top, after the module comment)
* `std/` first, as one bracketed list (`import std/[options, strutils]`), then project
  modules alphabetically: relative inside `src/` (`./`, `../`), `nimchoo/...` in tests.
* `{.push raises: [].}` comes straight after the imports (see Error handling).

**Functions and data**
* `func` for pure functions (43 of the 108 top-level routines today); `proc` for anything with effects,
  and where `std` forces it (`times.utc`).  Small and single-purpose; results are returned
  rather than written to out-parameters (the exceptions are `var` collectors such as the
  warnings list, and iterators).
* Data is plain value objects; kinds are `case` (variant) objects.  Objects refer to each
  other by name or index, never by `ref`.  No module-level mutable state, no globals.
  `let` by default, `var` only where something is mutated.
* Absence is an `Option`; lookups that must succeed use `must`/`mustMut`.  `cast` appears
  only for bit-level reinterpretation (`bytes`, `basetype`) and inside `lookup.nim`.
  Templates only where a proc cannot do it (three so far).

**Tests**
* `std/unittest`: one `suite` per area, `test` names are plain sentences, `check` and
  `expect`.  One `tests/test_<module>.nim` per area, imported from `tests/all.nim`;
  `nimble test` runs them from the project root (paths to the choochoo data are relative).
* Inputs are hand-built where the case is small (`tests/fitbuilder.nim`,
  `tests/xlsxbuilder.nim`) and real files where behaviour has to match the SDK
  (`../choochoo/data/test`).  Error paths are tested too (`expect`, exit codes), and a bug fix comes with a test.
* `nimble csvreport` compares our CSV with the SDK's for the files that have one.

**Working practice**
* Discuss before implementing (see `AGENTS.md`).  One logical step per commit, tests
  passing in each; the message has an imperative summary line and a short paragraph on why,
  and ends with the `Co-Authored-By` line.
* Refactors must not change behaviour: capture the CLI output for all test files before
  and diff it after.

### Output conventions

* **Units:** a table column carries its unit in its header (`km`, not `5.5 km` on every row);
  where a number stands in a sentence the unit is attached with no space, as in intervals
  (`842.2km`, `4h41m`, `within 20km`).  Input never takes a unit for distance (decimal km), and
  `m` always means minutes.
* **Intervals of time** (`ui/interval.nim`, one rule for every listing, now and in future):
  units `d h m s`, no leading unit that is zero, the first unit unpadded and later ones two
  digits: `45s`, `22m05s`, `4h41m`, `2d03h07m`.  Seconds are shown under an hour; from an hour
  the interval is rounded to the minute; from a day it is days, hours and minutes.  Rounding
  carries (`59.6 s` is `1m00s`).  Anything that prints a duration uses `interval`.
* **Words and looks** for what happened are in `ui/vocabulary.nim` (see Task 4); colour is
  used only where it means something, and never the status colours (green imported/saved, red
  failed/deleted, yellow advisory) for anything else.
* **Tests are fast enough to run often:** `nimble test` builds optimised with the run-time
  checks still on (`-d:release --checks:on`: about 6 s to run, against about 29 s for a debug
  build; the first build takes ~35 s, later ones a few seconds); `nimble testdebug` is the
  slow debug build, for tracking down a failure.  The slowest tests are those that decode
  many real FIT files.

### Code layout

```
src/nch.nim                  the one command: global options, then a thin dispatcher
src/nimchoo/
  errors.nim  lookup.nim  warnings.nim   NchError and subtypes; must/mustMut; typed warnings
  modules.nim                 the modules that have database tables: allFragments (in order)
  xlsx.nim                    xlsx reader (zip + xml, from memory); Row, cell
  cli/common.nim              exit codes, Globals, say/usageError/failure, openStore(g)
  fit/                        MODULE: the FIT format and `nch fit`
    bytes.nim                 getUint/getInt/getBits/canRead, readBytes
    basetype.nim              BaseType, bad-value markers, decode of base-type values
    crc.nim  time.nim         the FIT CRC; FIT time, expandTimestamp16
    header.nim                FileHeader, readHeader, problems
    tokens.nim                the tokenizer (definitions, data, timestamps; no profile)
    records.nim               FieldValue, Record, Event; field, valueName
    decode.nim                the Decoder: plans, scaling, composite/dynamic, developer fields
    reader.nim                Reader: tokenizer + decoder as events/records iterators
    csvout.nim                SDK-format CSV lines
    command.nim               `nch fit` (no tables)
  profile/                    LIBRARY: the FIT profile
    model.nim  load.nim       the profile as plain data; loading it from Profile.xlsx
    default.nim               the embedded Profile.xlsx
  db/                         INFRASTRUCTURE: the SQLite database, knows no module
    fragment.nim              Fragment, fragment() (embeds the .sql file next to the caller)
    store.nim                 Store, openStore (load SpatiaLite, apply missing fragments, find the user)
    statement.nim             re-runnable prepared statements, execScript
    001-schema.sql            the user table (everything hangs off it) and SpatiaLite's metadata
  ui/                         INFRASTRUCTURE: terminal output, knows no module
    style.nim                 styled spans, visible width, truncation, ANSI rendering
    live.nim                  a throttled, in-place live region on stderr
    logfile.nim               the log file: path, line format, rotation
  importer/                   MODULE: `nch import`, and the activity tables it owns
    extract.nim               readActivities: sessions, segments, coordinates (no database)
    route.nim                 the route as WKT: a part for each segment
    importer.nim              importFile: hash, skip repeats, write a file in one transaction
    batch.nim                 importPaths: find files, skip the unchanged, import, emit events
    seen.nim  failure.nim     the seen_file table (load/match/batch-write); kinds of failure
    events.nim                ImportEvent, Summary, Sink, fanOut
    sinks.nim  display.nim    plain lines (and the Report used by tests); the live display
    logsink.nim               the log lines for events
    command.nim               `nch import`
    ddl.nim                   its fragments
    001-schema.sql            file, activity, coords, segment, route, seen_file
  destroy/command.nim         MODULE: `nch destroy`; newer than importer, so it counts its activities
  selection/                  MODULE: `nch list`, and the selection table
    criteria.nim              the command line -> criteria (times, positions); criteria -> SQL (pure)
    command.nim  ddl.nim      `nch list`; its fragments
    selection.nim             selectionKey: a short hash of the selection's content
    001-schema.sql            selection
tests/                        mirrors src/nimchoo/: tests/<dir>/test_<file>.nim tests <dir>/<file>.nim
                              (a few cover neighbouring files); all.nim imports them all;
                              support/ is shared (fitbuilder, xlsxbuilder, csvcompare);
                              csvreport.nim compares our CSV with the SDK's
```

**A module is a directory with everything for its command(s):** the command (`command.nim`, thin:
arguments, choosing sinks, exit status), the logic, and, if it has tables, `ddl.nim` and its
`.sql` file(s).  We do not separate commands from the library code they sit on: the module
that first brings in a concept owns it (`importer/` owns activities, segments and
coordinates) and later commands use its library files.  The one rule, kept by a test
(`tests/test_structure.nim`): **only `nch.nim` imports a `command.nim`.**  A module's
directory is named for the concept it owns, and its commands are what it offers: `importer/`
(`nch import`; `import` is a Nim keyword, and neither `import_` nor backticks work for a
module name), `selection/` (`nch list`, which makes and shows the selection), `fit/`
(`nch fit`).  Where a command only works on its own, the directory is just its name
(`heatmap/`, `destroy/`, `log/`).

To add tables to a module: write `NNN-name.sql` in its directory (DDL only), list it in its
`ddl.nim` with `fragment("NNN-name.sql")`, and add the module's `ddl` to `modules.nim` after the
modules whose tables it refers to.  Aim for one file per module while nothing is released; once
a database exists, never edit a fragment that has been applied: add a new one.  A test fails if
a `.sql` file exists that is not listed.  The database records the fragments it has had (table
`fragment`, by name `module/file`, with the SHA-256 of its SQL), so opening it applies only the
missing ones, each in a transaction; a recorded fragment this build lacks means the database is
from a newer nch, and one whose checksum differs (a fragment edited since: allowed while nothing
is released) means it was made by another version: both are refused with "run `nch destroy -f`
and import again".  A fragment may carry a *seed*, code that fills its tables with data the
program carries (the places), run once in the same transaction.  Data (e.g. the default user) is inserted from Nim, not from SQL.

Dependencies run one way: `errors/lookup/warnings` -> `fit/bytes` -> `fit/{basetype,crc,
time}` -> `fit/header` -> `fit/tokens`; `profile/model` -> `profile/load` (+ `xlsx`);
`fit/records` -> `fit/decode` -> `fit/reader` -> `fit/csvout` -> `fit/command`; `db` ->
`importer`; `ui` is used by `importer` and `cli`; `nch.nim` on top.  Nothing below
`fit/records` imports from `profile/`, and `db` and `ui` import no module.

**Modules are roughly incremental: a newer module may use the library files of older ones**
(`destroy/` counts `importer`'s activities), never a `command.nim`.  A later module whose data
should be mentioned by `destroy` adds a line to its counts (its rows are deleted either way).

**`nch destroy [-f]`** (`destroy/command.nim`): without `--user`, deletes the database file (and
any `-journal`/`-wal`/`-shm`), so every user goes; with `--user NAME`, deletes that user's row
and everything under it, then `vacuum`s.  Without `-f` it changes nothing, says what it would
delete (`74 activities for all users`, `74 activities and user bob`) and exits 1.  With `-f`,
on a terminal, a red line counts down 5 seconds (`deleting ... in 5 s ... (Ctrl-C to cancel)`);
not on a terminal (scripts, tests) it deletes at once.  Everything a module stores hangs off
`user(id)` with **`on delete cascade`**, so a module needs no cleanup code; a new table must
declare its foreign keys the same way.  The count is "all data" if the database cannot be opened
(e.g. from an older layout), which is exactly when one wants to destroy it.  The default user is
recreated, empty, the next time the database is opened; any other user is gone (there is no
command to create users yet).  A missing database is not an error.  The log is left alone.

**Renamed in the structure revision** (Task 2 notes below use the old names): `activity/` ->
`importer/`, `commands/` -> `cli/` (only `common.nim` stays; `fit.nim` -> `fit/command.nim`),
the three SQL fragments `001-tables`, `002-segment`, `003-seen` squashed into
`importer/001-schema.sql` (and the first-release `user_version` upgrade removed: a database
made by an earlier build must be deleted and re-imported), the tests moved to mirror `src/`.

The Task 1 notes below use the module names of the time (`binary.nim` is now
`fit/{bytes,basetype,crc,time,header}`, `profile.nim` is `profile/{model,load}`, and so on).

## Nim 2.4.0 (checked 2026-11-04; the author asked whether to upgrade from 2.2.12)

Tried without touching the installed Nim: the official `nim-2.4.0-linux_x64.tar.xz` (its published SHA-256 matched)
unpacked in a scratch folder, and a scratch git worktree of the commit built and tested with it.  **Everything
passes:** it builds with no errors and no new warnings; all 841 tests pass (the run takes 12.5 s, as with 2.2.12);
the SDK CSV comparison is 26 of 26 identical; the import of the 300-file sample takes the same time (3.8 s with
1 thread, 2.3 s with 2); and the channel close/reopen bug is gone (the nine-line program is clean under the
sanitizer).  The dependencies (zippy 0.10.20, db_connector 0.1.0, checksums 0.2.2) compile unchanged.  To
upgrade: `choosenim 2.4.0`, then `nimble setup` (to remake `nimble.paths`), `nimble prod`, `nimble test`.  The
code still works on 2.2 (`nimchoo.nimble` says `nim >= 2.2.0`) and "open the channels once" is right on both.

## Task 11: a version (done 2026-11-04)

`nch --version` prints `nch 0.1.0 (a1b2c3d)`: the number from `nimchoo.nimble` and the short git commit the
program was built from (`-dirty` if tracked files had uncommitted changes; `unknown` outside a git checkout),
both found at compile time (`version.nim`).  Nim does not recompile a module because the repository moved on,
so `nimble prod` uses `--forceBuild`.  The log's `run` line starts with `[commit]`.  Not done: the cache manifest
does not record the build; rules for when the number changes (a schema change = a new minor version?) are still
to be agreed.

## Task 10: more idiomatic Nim (a review, 2026-11-04; each item is done only when the author agrees)

Asked for: "making this more idiomatic Nim is excellent, especially if it helps; consider where else, even if
it is not performance related."  Found by reading the code (counts are from grep).  Ordered by how much each
helps; the first is done as part of Task 9.

1. **(done) Shared, immutable descriptions instead of copied strings** (decoder).  Every decoded `FieldValue` copies
   its name, units and type name; a `Spec` / field description made once per message definition and pointed at
   (`ref`, `{.acyclic.}`) is the Nim way, and removes most of the 207 million allocations.  Records are
   borrowed (`lent`, templates) not copied (`let rec = ev.record` copies a whole record per message).
2. **(done 2026-11-04)** **Cleanup by destructor, not by hand.**  `Stmt` is a ref-counted handle that finalizes itself; `Store` shares a
   connection object that closes when the last copy goes (`close` stays for an early, idempotent close, used by `destroy`).
   `MultiInsert.release` and the `Option[Stmt]`s are gone.  A statement must not outlive its connection: make it in a
   narrower scope than the store.  (AddressSanitizer: no leak or error from this; a small leak of 73 bytes per
   `openStore` from `bundle/unpack.nim` `resolve` was there before: fixed, see below.)  Old text:  25 places call `finalize`/`close` by hand, and the importer keeps
   five `Option[Stmt]` with a `try/finally` to finalize them.  Giving `Stmt` (and `Store`) a `=destroy` hook,
   and no copying, makes cleanup automatic and removes the `Option`s and the `finally` blocks.
3. **(dropped 2026-11-04: complex for no real gain)** **Names as symbols, not strings, in the hot and the branching code.**  Messages and fields are compared by
   name (`case rec.name of "record"`) and found in tables keyed by string (`hash` is 4.7% of the decode time);
   the profile could hand out small integer ids (or enums for the few we use) once, and the code compare
   those.  The same for command names (`nch.nim` dispatches on strings, `commandRules`) -> an enum.
4. **(done 2026-11-04)** **Distinct types for numbers that must not be mixed**: FIT seconds and Unix seconds (an off-by-631,065,600
   bug waiting), metres and kilometres, activity/file/user ids (139 uses of `int64`).  `type UnixTime =
   distinct int64` and the like cost nothing at run time.  Done: `FitTime` and `UnixTime` (`fit/time.nim`):
   the tokenizer, `Record.timestamp`, the extracted activities, segments, coordinates and samples use them;
   only `fitToUnix` converts, and the database is bound with an explicit `int64(...)`.  Differences are plain
   `int64` seconds.  Ids too (`ids.nim`: `UserId`, `ActivityId`, `FileId`, `ModelId`; `bindInt` takes them), and `UnixTime` for the
   listing, the heatmap, the criteria and the heart-rate readings.  Left as plain `int64` on purpose: the
   `ff` curves (arithmetic on a grid of hours, and calendar days held as UTC midnight, a third kind of seconds),
   place ids, sizes and distances.
5. **(done 2026-11-04)** **One argument parser.**  `cli/args.nim`: a command lists its options (`flag`, `text`,
   `number`, `whole`, `custom`, `listOption`) and `parseOptions` walks the arguments (`--name=value` works for every
   option; `parseLeading` stops at the command name for the options before it).  Every command uses it: ff, heatmap,
   model, user, list, log, import, fit, destroy and `nch` itself; the web options are one shared list.  Messages are as
   before except: `unexpected option/argument` everywhere, `-n` of `log` without a value says `needs a value`.  Old text:  Five commands each hand-roll the same loop (`template value(name)`, `fail`, the
   web options now shared).  A small declarative parser (options, flags, values with checks, the messages) in
   `cli/` would remove the repetition and make help and errors uniform; `std/parseopt` tokenises but does not
   do this.
6. **(reviewed 2026-11-04, not done)** **SQL with bound parameters.**  Every value put into SQL text is a number we format (typed ids, times, limits, coordinates) except the sport names, which `inValues` quotes (and has tests).  `db_sqlite` binds every parameter as text, which SpatiaLite functions (`MakePoint`, `BuildMbr`) reject where they want a number, so the places that matter cannot be bound; real binding would need `Stmt` to read rows, a big change for little gain.  Old text:  `matchSql` and friends build SQL by concatenation and quote values by
   hand (7 builders); ids are numbers so it is safe today, but parameters are the idiom (and let SQLite
   cache the statements).
7. **(reviewed 2026-11-04, no change)** **`must` (29 uses)**  All are keys that have to be there (a missing one is a bug); the places that check `in` and then `must` are in the decoder's hot paths, where `lent`/`{.cursor.}` were chosen on purpose.  Old text: works around `Table[]` raising `KeyError`.  `getOrDefault` / `withValue` / `hasKey`
   are the idiom where a default makes sense; keep `must` where a missing key is a bug.
8. **Global state in `profiling.nim`** is cast to gcsafe; fine for one thread, but threads (Task 9, step 4)
   want thread-local accumulators merged at the end.
9. **(done 2026-11-04)** **Smaller:**  the decoder already uses iterators; the one enum `case` that ended in `else: discard` over a real enum (`reader.nim`) is exhaustive now; 8 procs in the pure modules were `func`s the compiler accepts (`ff/curve`, `heatmap/lines`, `selection/ranges`...).  Old text: `iterator`s instead of building a `seq` and returning it where the caller only loops
   (`walkDirRec` results, `rows`); `func` where nothing has a side effect (the compiler checks); `case` on
   enums with no `else` so a new value is a compile error (done for events, not everywhere).

## Task 9: profile a large import and make it faster (done; added 2026-11-04)

Asked for by the author, who suspects the database more than the Nim code.  **Measure first**, then change
the biggest cost, one thing at a time, keeping the numbers in this file.

### What is known (from reading the code, not yet measured)

* **One transaction per file already** (`importFileWith` begins and commits per file: not per row).  So
  "a single commit after writing a whole file" is how it works.  The cost is what each commit does.
* **No pragmas are set** except `foreign_keys` and `trusted_schema`: the journal is SQLite's default
  (rollback journal, `synchronous = FULL`), so **every commit waits for the disk twice or more**, for each
  of thousands of files.  **WAL with `synchronous = NORMAL`** commits without waiting for the disk each time
  (it is still safe against corruption; a power cut can lose the last commits, which a re-import repeats).
  WAL adds transient `-wal`/`-shm` files next to the database (`nch destroy` already removes them).
* **Which build is being used?**  A debug build is about 5 times slower than `-d:release` (see the note on
  the test task).  The `nch` that `nimble build` makes is a debug build unless asked: check this first.
* Other suspects: SHA-256 of every file in pure Nim (`checksums`); decoding; the nearest-place search
  (a SpatiaLite query, with a widening box, per activity); the spatial indexes (`route`, `activity.start`)
  updated on each insert; the heart-rate rows (about as many as the coordinates); `seen_file` batches.

### Plan

* **Measurements (2026-11-04).**  Sample: every 13th of the author's `.fit` files in `~/fit`: 300 files, 19 MB
  (129 of them are monitor files with no activity; 167 import).  Release build; `NCH_PROFILE=1 nch import ...`
  prints the table (the timers are `profiling.nim`, `timed "phase": ...`).  /tmp is tmpfs here, where fsync
  is free, so the database must be on the real disk (btrfs) to see commits.

      phase (ms)          journal (default)   WAL + synchronous=normal
      decode                    5033                  4777
      commit                    2988                   595
      route: insert              ~2300                1943     (GeomFromText + the R-tree index)
      insert coords               541                   521
      step: heart-rate            488                   445
      route: text                 ~350                  348
      hash                        124                   117
      nearest place                91                    87
      total                     11799                 ~9000

  **WAL is done** (`store.openStore`): commits fell from 25% to 6% of the time.  What is left is the
  decoder (53%: gprof says about 30% of the whole run is the allocator: 207 million allocations for 19 MB,
  because every decoded value copies its name, units and type name as strings and records are copied),
  and putting the route in (21%).
* **More detail (same sample, WAL, real disk; two runs gave 8.9 and 9.0 s).**  Per call: decoding a file takes
  16 ms on average (the event loop 14.5 ms and putting the activities together 1.7 ms), the route insert
  11.5 ms, a commit 3.5 ms, the coordinates 3.1 ms, the heart-rate rows 2.6 ms, hashing 0.4 ms.  By size of
  file (the 171 that reached the database; the 129 monitor files fail after decoding and are in the phase
  table only):

      files by size       files   imported        MB      ms   ms/file    ms/MB
      under 10 KB            11         11       0.1      86         7     1277
      10 - 50 KB             71         68       1.7     819        11      470
      50 - 200 KB            54         53       4.8    2078        38      432
      over 200 KB            35         35      11.6    5589       159      481

  So cost goes with size, about 430-480 ms per MB (2 MB/s) once a file is over 10 KB, and a small file costs
  about 7 ms whatever its size.  The full 3,909 files (320 MB) would take about 150 s now.
* **Decoder allocations (2026-11-04): done.**  A value now points at one shared `FieldMeta` (name, units, type
  name, kind, base: `{.acyclic.}` ref, made once per field of a message when a definition is first seen) instead
  of carrying copies; `interpret` and `decodeField` add to a `seq` they are given (no `Option`, no `seq` per
  value); the per-record tables (references for dynamic fields, the names for removing duplicates) are made
  only when the definition needs them (`hasDynamic`, `mayDup`); `extract` borrows the record (`template`) and
  does not copy it.  Same sample, WAL, real disk:

      phase (ms)            before   after
      decode                  4779    1873      (the event loop 4280 -> 1453)
      route: insert           1923    1869
      commit                   583     585
      insert coords            520     507
      step: heart-rate         438     427
      total                   8886    5870

  Cost by size is now about 275-325 ms/MB (was 430-480).  Checked: the 824 tests, the SDK CSV comparison
  (26 of 26 identical), and the CSV and warnings of 60 of the author's own files from `nch fit` (old and
  new builds: 0 differ).  Next in the table: putting the route in (31%).
* **Route as bytes (2026-11-04): done.**  Measured in SQL first: SpatiaLite takes 1,890 ms to parse the text
  of 166 routes (668,000 points) and 20 ms to read the same as WKB; the spatial index costs little.  The
  importer now builds the route as OGC **well-known binary** (`route.routeWkb`: byte order, type, counts,
  doubles; not SpatiaLite's own blob format) and the database reads it with `GeomFromWKB`
  (`statement.bindBlob`).  Points keep full precision (the text rounded to 7 decimals).  Same sample:
  route 2,200 -> 51 ms (insert 1,869 -> 31, the building 333 -> 20); **total 5,870 -> 3,898 ms** (8,886
  at the start; about 65 s for the 3,909 files).  Now: decode 51%, commit 14%, coordinates 13%, heart rate
  11%.
* **WAL checkpoint interval (2026-11-04).**  Commit time on the sample, by `wal_autocheckpoint` (pages): 1,000
  (default) 597 ms, 10,000 364, 100,000 216, never 211; a bigger page cache changed nothing.  Set to **20,000**
  (an 80 MB log at most).  **What the decoder still costs (gprof):** 48 million allocations for the 300 files
  (207 million before), about 7 for each of the 7 million field values: `basetype.decode` returns an `Option`
  holding a `seq`, `interpret` copies it into `vals` and again into the value.  Next: decode in place into the
  value (1-2 allocations a field), and find why 700,000 of the 766,000 records take the duplicate-name path
  (`mayDup`).
* **Decoder, second pass (2026-11-04).**  Read the numbers straight into the value (`basetype.readInt/readFloat`,
  no `Option`/copy chain); the field-name accessors return `lent` (they copied the name on every comparison:
  12.7 million copies a run); the plan no longer copies the profile's message and fields for every definition
  (`Slot` holds the few scalars the plain path needs, `withValue`/`{.cursor.}` look at fields in place, and the
  shared descriptions are cached per decoder); `extract` gives each session its samples as one slice (it hashed
  "heart_rate" for every sample); the duplicate-name check allocates nothing when there is no duplicate.
  Decode 1,908 -> 1,510 ms, total 3,380 -> ~3,000 ms; string copies per run 42 -> ~15 million, allocations
  48 -> ~30 million.  Checked as before (827 tests, the SDK comparison, and now 100 of the author's files
  through `nch fit`: 0 differ).  The decoder is now at the point of small returns; what is left is mostly the
  cost of a function call and a few lookups for each of 7 million fields.
  **Threads (the target machine has 16 cores)**: decoding is 50% of the run and independent per file; the
  writer (coordinates 17%, heart rate 14%, commit 7%, hash, nearest place) is then the limit, so the next
  steps are a pool of decoders + one writer, with the hashing, the route bytes and the nearest-place query
  (WAL allows readers) moved out of the writer, and then batching the row inserts.
* **Threads: the design (proposed 2026-11-04, agreed in outline).**  Target machine: 16 cores (this VM has 4).
  Only one thread (the main one, the writer) ever touches the database.  Workers take numbered jobs and do
  everything that needs no database: read, hash, decode, assemble the activities, build the route bytes; each
  loads its own copy of the profile (no objects shared) and sends back one result (the activities, or the
  failure with its kind and message, and the warnings).  The writer takes results in file order (a reorder
  buffer, with a bounded number of files in flight) and does what `importFileWith` does now: the "known?" check,
  one transaction, the inserts, the events -- so output and log are unchanged and `--jobs 1` and `--jobs 8`
  give the same database and events (a test).  `nch import --jobs N` / `-j N` (default: the number of cores,
  capped at 8 at first; `--jobs 1` runs the same code without threads).  Workers get the file hashes already in
  the database, loaded once, and skip decoding a known one.  Ctrl-C: the writer finishes its file, workers stop
  at their next, the seen-files record is saved.  `NCH_PROFILE` keeps a table per thread and merges them.
  Dependency: `threading`'s `Chan`, or the built-in `Channel` (deprecated) if a spike shows it works under ORC.
  Steps: (1) split the importer into a pure `decodeFile` and a `writeDecoded`, still single-threaded
  (no change in behaviour); (2) the worker pool with the ordered hand-back and `--jobs`, with the equality tests,
  a bad file in the middle, the same file twice, an interrupt, and a file that changes during the run;
  (3) per-thread timers, measure on 1, 2 and 4 cores; (4) if the writer is then the limit: the nearest-place
  query out of it, and batched row inserts.
  **Step 4, first part (2026-11-04): many rows to a statement.**  `db/multirow.nim` (`MultiInsert`: statements of 128
  rows, made once for each size) is used for the coordinates and the heart-rate rows.  Coordinates 507 -> 296 ms,
  heart rate 432 -> 220 ms on the sample; wall time, 1 thread 3.84 -> 3.34 s, 2 threads 2.4 -> 1.96 s.  The size
  was tried: 32 and 128 rows are alike, 512 and 1000 are slower (more to prepare and bind at once).  Tests:
  `tests/db/test_multirow.nim` (0, 1, 127, 128, 129, 255, 256, 257 and 1000 rows, NULLs, an error), and the
  threads-equal-sequential tests cover the rest.
  **Step 2 done (2026-11-04):** `importer/work.nim` (`prepareFile`: read, hash, decode, a failure is data),
  `importer/pool.nim` (the workers, two channels, results taken back in file order), `batch.nim` uses them,
  `nch import -j N` (default: processors, at most 8; 1 = no threads), per-thread timers (`takePhases`).
  `tests/importer/test_pool.nim`: the same database (ids included) and events for 1, 2, 3, 4, 8 and 16 threads
  with many files, real files, duplicates, bad and unreadable files.  Sample (300 files) on this 4-core VM:
  3.85 s with 1 thread, 2.5 s with 2, 2.6 s with 4 (the writer is then the limit).
  **The cost of keeping file order (measured, 300 files):** the writer waits for the next file in order, while others
  are ready, about 10% of the clocked time with a window of `2n+2` files and about 4% with 64 (0.1 s of wall time
  at best); it is never starved (no wait with nothing ready), so the **writer is the limit** and writing in the
  order of arrival would not help.  Kept the order; window now `4n+8`.  Timers `wait: order` and `wait: workers
  busy` stay in the `NCH_PROFILE` table.  Checkpoint interval re-checked in wall time (1 thread): 1,000 pages
  4.4 s, 20,000 pages 3.9 s, 100,000 pages 3.9 s.  Outside the profile's clock a run spends 0.22 s closing the
  database (the last checkpoint); a benchmark that makes a fresh database also spends 0.54 s on the places.
  **Lessons:** (1) Nim's built-in `Channel` frees its buffer on `close` but keeps the pointer, so opening it again
  frees it twice (a nine-line program shows it under `-d:useMalloc -fsanitize=address`; silent in a normal
  build): the pool opens the channels once and never closes them.  **Already fixed upstream** (nim-lang/Nim
  #26230, 2026-09-15; in Nim 2.4.0 of 2026-10-27, not in 2.2.14): no report needed; we run 2.2.12, and
  "open once, never close" is right on both.  Run threaded code under the sanitizer
  (`nim c -d:useMalloc --debugger:native --passC:-fsanitize=address --passL:-fsanitize=address`).
  (2) A refactor made a duplicate file (same content as one imported earlier in the run) get decoded and report
  its warnings: the sequential path asks the database before decoding, and duplicates report no warnings.
  (3) Tests run with a time limit; `NCH_TEST_TIMES=1 ./tests/all` lists the slowest tests.
  **Step 1 done:** `importer.nim` has `decodeFile` (no database; raises as before; warnings in `ws`; builds the
  route bytes), `knownFile` (the hash check) and `writeDecoded` (one transaction), and `importFileWith` is
  their composition (so nothing else changed).  Timing unchanged (about 3.0 s on the sample).
* **Step 1: a way to measure.**

  Phase timers in the importer (read and hash, decode, each table's inserts,
  nearest place, commit), switched on by an environment variable and written to the log or stderr; a
  repeatable benchmark (a directory of real files into a fresh database, several runs) as a nimble task.
  Record the first numbers here.
* **Step 2: the cheap, large things**, each measured alone: release build (and `-d:danger`), WAL plus
  `synchronous = NORMAL`, `cache_size`, `temp_store = memory`.
* **Step 3: transactions.**  Several files per commit, using a savepoint per file so a bad file still
  rolls back alone; commit every N files or every few seconds (and at the end and on Ctrl-C).
* **Step 4: whatever the numbers then show** (hashing, the nearest-place query, bulk inserts and the order
  of index creation, decoding on several threads).
* **Decisions (2026-11-04):** WAL with `synchronous = NORMAL` is fine (it is hidden from the user anyway; the
  author has found it helps before).  Several files per commit may be tried but is expected not to help much
  (one file is already a big chunk): only if it measurably helps, and not if it is messy.  **Data types may be
  changed; changing tables is discouraged and needs discussion** (the modular, incremental approach is worth
  keeping) -- but changes that **normalise or remove duplication are welcome** (candidates: the `route`
  geometry repeats the points of `coords`; `coords.alt` is always empty).  **Threads are fine** (WAL makes
  SQLite and threads safer).  **For later, in space management of the cache: include database clean-up**
  (`VACUUM`, a WAL checkpoint, and the like) beside the clean-up of old files in `user/`.
* **Data for profiling:** the author's own FIT files in `~/fit` (3,909 files, 320 MB; median 15 KB, largest
  728 KB): read only, imported into scratch databases and a scratch cache under `/tmp`, never into the
  author's database or cache, and never copied into the project.

## Task 8: one palette, the selection in the list, a calendar view, the cache split and templates (done)

Asked for on 2026-11-04 as a batch of independent ideas; questions answered the same day.  Each step is
done only when the author confirms it.

### Decisions

**A. One palette.**  The TUI uses five colours: **white** (the default text colour), **grey**, **red**,
**green**, **yellow** (an ANSI yellow, which some terminals draw as orange).  They are named in one
module (`ui/palette.nim`) and everything else says "green", never a terminal code, so a palette can be
replaced in one place.  (Different backgrounds are not wanted, but the abstraction should allow them.)
* The same palette gives the hex values the web pages use (fitness green and fatigue red in the chart are
  the TUI's green and red).
* Grey stays the terminal's "dim" attribute for now (an explicit grey may be tried later).  Bold stays a
  modifier.  The unused blue, magenta and cyan go.  The palette is code only, not a file.

**B. The selection in the list.**  A row of the list display that is also in the selection is **yellow**
(the whole row); with `--show` or `--save` every row is.  Otherwise rows are white.  Yellow already marks
a zero distance or active time (a warning): that dual use stays, deliberately (yellow is the colour that
stands out from both white and grey).  Transition (dim) rows stay dim.

**C. A calendar view** of the list (`nch list ... --calendar`; the criteria and `--save` work as now).
* One row per month: the month's 3-letter name, then the days `01`..`31`, each in a 3-character cell, set
  in the column of its weekday, so days line up vertically.  **Weeks start on Monday.**  A header of 3-letter
  weekday names is repeated across the top (a month can need 37 cells, so the header repeats 5 and a
  third times; about 111 columns with the month name and the year).  The **year is at the right end of
  every row**.
* Colours: **white** = a day with a matched activity (matched by the criteria); **yellow** = matched **and**
  in the selection (if any activity of the day is selected, the day is selected); **grey** = a day with no
  matched activity.  Several activities on a day are just a day with data.
* Days are the **user's local timezone** (everything displayed is local; UTC is only internal).
* Only months with data are shown; **`--verbose`** shows every month from the first to the last.
* Too narrow a terminal: print a warning (in yellow) and truncate each line.
* Without colour (a pipe, `NO_COLOR`): the cells are **5 wide** and carry marks so nothing is lost: a day with
  data `"  12 "`, a selected day `" [34]"`, a day with none `"  -- "` (each with its leading space).  With
  colour they are 3 wide (the 2 digits and a space).  So the width differs: about 111 columns with colour,
  about 185 without.

**D. The cache is split, bundled files are unpacked, pages come from templates.**
* `<cache>/user/` holds what commands generate (GeoJSON, CSV, pages); `<cache>/system/` holds what is
  unpacked from the executable.  `server-token` stays at the top, and so does the **manifest** (below).
  Files already in the cache root are ignored (a clean-up command comes later).  The server serves only
  `user/`.
* **Bundled files unpacked into `system/`:** `Profile.xlsx` (the FIT SDK profile), the cities list, the
  `NOTICE` text, the page **templates**, and a small file of the **library versions** (Leaflet, d3, Plot,
  tile URL, with their integrity hashes), so a library is upgraded by editing one file.  Not the SQL
  schema (it must match the code; its checksum is checked).  Leaflet, d3 and Plot themselves still come
  from the CDN.
* **Replaced files are noticed and used:** the manifest records the hash of each file as it was unpacked.
  A file that still matches is untouched, so a newer bundled version replaces it silently; a file that
  differs was changed by the author (say, a newer SDK profile) and is **used as it is and never
  overwritten**.  A missing file is unpacked again, so `system/` can be deleted safely.
* **Templates:** the pages (heat map, chart) become template files in the source, packed in the binary,
  unpacked to `system/templates/`, and filled in at run time from the cache.  The engine is our own, a
  mustache-compatible subset (`{{name}}` escaped, `{{{name}}}` or `{{&name}}` raw, `{{#flag}}..{{/flag}}`
  and `{{^flag}}..{{/flag}}`), about 80 lines; a library with more (conditionals, loops) may be wanted in
  the long term.  The values are the user's preferences, the data file's name, and the library versions.
* **Places are informational, so a changed cities list reloads them without destroying anything** (the author's
  reasoning: they are not needed for integrity, and others agree): the
  hash of the list loaded is kept in the database; when the list in use (embedded, or a replaced file)
  has another hash, the places are replaced and every activity's nearest place is worked out again.
  This takes the cities data out of the places fragment's checksum.

### Plan

* **Step A: the palette** -- built.  `ui/palette.nim` has `Color` = `white, grey, red, green, yellow`, with
  `terminalCode` (white none, grey `ESC[2m`, then `31`, `32`, `33`), `resetCode` and `hex` (for pages).  A
  `Look` is now `(colour, bold)`; there is no separate `dim` (grey is it) and no `cNone`/`cRed`... (they
  are `white`, `red`...).  `span(text, colour = white, bold = false)`.  `style.nim` re-exports the palette
  and draws lines from it; `ff/page.nim` takes the fitness and fatigue colours from `hex(green)` and
  `hex(red)`.  The heat map's route colour (`#c2185b`) is not a TUI colour and was left.
* **Step B: the selection in the list** -- built.  `ListRow.selected` (from `rowColumns`: the activity is in the
  current user's selection); a selected row is yellow all through (unrecorded `-` cells too), a transition
  row stays grey, the header stays white.  After `--save` every row is selected, so every row is yellow.
  The last line says why: `done: 1112 of 1112 activities, 35 match selected, 57,529.0km, 114d08h22m`, the
  ", 35 match selected" in yellow, when any row is selected (`footerLine`).  The final report line of a command
  starts `done: ` (as the end of an import does): `nch list`'s last line and `nch destroy`'s `done: deleted ...`.
* **The `nch` the author runs is a release build** (`nimble prod`: `nim c -d:release -o:nch src/nch.nim`);
  build that one for use.  `nimble build` and plain `nim c` make a debug build, which is about 5 times slower.
* **Step C: the calendar view** -- built.  `selection/calendar.nim` (pure: rows, zone, screen in; styled lines out),
  `nch list --calendar` (a display option that goes with `--save`, `--show` and any criteria; `-v` shows
  every month from the first to the last).  As asked, with these details: the weekday header is **two
  letters** (`Mo Tu ...`; a three-letter name does not fit a 3-character cell), the **year is on every
  row**, 37 cells a row; the same last line (`done: ...`) follows.  `Screen` (colour, width) is passed down
  from `run` (`isatty` and `terminalWidth`); a width of 0 means no limit (a pipe).  Tested with fixed dates
  and fixed-offset zones (`tests/support/zones.nim`).
  **Changed after trying it (2026-11-04):** green and red were tried for the days and given up: they are **white**
  (listed) and **yellow** (also selected), grey if none (`calendar.dataColour`, `selectedColour`); the footer's
  ", N match selected" takes the colour the selected ones have in that display; a
  **last line warns** when months were left out: `warning: 37 months with no activity not shown; use
  --verbose to show them` (yellow; `skippedMonths`).  The names of the months either side of a gap are yellow (a `*` after them without colour).
  **Grey is now a fixed dark grey, 256-colour 240 (`ESC[38;5;240m`)**, not the terminal's "dim", in the
  palette (`terminalCode(grey)`; 238 is darker, 242 lighter, `ESC[90m` is the theme's bright black).
* **Step D: the cache split, system files and templates** (the largest), in sub-steps, each a commit:
  D1 `user/` and `system/` directories (`cache.nim`, the server, the commands) -- built: `userDir`/`systemDir`
  (pure, in `cache.nim`), `makeCacheDirs` (in `serve/pages.nim`) makes both; `heatmap` and `ff` write into
  `user/`; the server serves only `user/` (`ServerConfig.cacheDir` is that directory) and keeps `server-token`
  at the top; nothing is written to `system/` yet (D2).  Old files in the cache root are ignored;
  D2 the manifest and unpacking of `Profile.xlsx`, the cities list and `NOTICE`, with replaced files used --
  built: `bundle/unpack.nim` (`Bundle{name, data}`; `decide` and the manifest are pure; `resolve(top, bundle)`
  or `resolve(bundle)` for the environment's cache; the manifest is `<cache>/manifest`, lines `hash  name`).
  A missing file is unpacked; one as unpacked is replaced by a newer built-in; one that differs (or has
  nothing recorded and is not the built-in) is the author's: used as it is, never overwritten; an unusable
  cache falls back to the built-in copy.  Used by: the default profile (`profile/default.nim`:
  `defaultProfile()` gives a note when the author's is in use, or falls back to the built-in with a note when
  it cannot be read; `nch import` says the note at the end, `nch fit` on stderr), the places list
  (`places/data.nim`: `placesList()`, gzipped or plain, an error naming the file if it cannot be read;
  used when a database is made), and `NOTICE` (`unpack.noticeBundle`: unpacked whenever anything else is, and by
  `makeCacheDirs`).  A changed
  places list is not noticed by a database that exists (D5).  **Tests must not touch the author's cache:** `tests/support/env.nim` points `NCH_CACHE` at a temporary
  directory, and a test that changes it calls `useTestCache()` afterwards (never `delEnv`): a first run without that
  left `cities-test.tsv` in the real `system/` (removed by hand).  `hashing.nim` replaced five copies of the hex
  SHA-256.  `tests/support/env.nim` gives the tests a cache directory of their own;
  D3 the template engine (pure, tested) -- built: `templating.nim`, a Mustache subset: `{{name}}` (HTML-escaped),
  `{{{name}}}` / `{{&name}}` (raw), `{{#name}}..{{/name}}` (shown for true, a non-empty text, or once per item
  of a list, whose items have values of their own and see the values around them), `{{^name}}..{{/name}}`,
  `{{! comment }}`; a section tag or comment on a line of its own takes the line with it.  Values are
  `text()`, `flag()`, `list()` in a `context()`.  A name nothing has, a tag not closed, sections that do not
  match: `TemplateError` with the line (a kind of `NchError`).  Parsed once (`parse`), filled in with
  `render`.  `htmlEscape` now lives here (`serve/pages` re-exports it);
  D4 the heat map and chart pages as templates, with the library versions file -- built: `heatmap/page.html` and
  `ff/page.html` (Mustache, see D3) are built in and kept as `system/templates/heatmap.html` and `ff.html`;
  `serve/libraries.txt` (`name = value` lines: the CDN addresses and integrity hashes of Leaflet, d3 and
  Plot, and the tile address) is kept as `system/libraries.txt`, and every name in it is a value in every
  template (`{{leaflet-js}}`).  `pageHtml` resolves both through the bundle (the author's files win);
  `renderPage` is the pure form.  Other values: `title`, `data`, and for the chart `hourly`, `green`, `red`
  (the palette's).  A mistake in an edited template is reported by the command with the line, and says
  which files to delete to go back.  The server's content-security policy is still fixed (unpkg.com for
  scripts and styles, tile.openstreetmap.org for tiles), so a library from another host needs it changed in
  `serve/handler.nim`.  (This also removed a stale second copy of the chart's script, left in the page by the
  zoom edit; it did nothing.)  `serve/pages.nim` no longer has `fill`/`replaceAll`;
  D5 reload the places when the list changes, and repoint the activities -- built.  A fragment can now have
  **replaceable data** (`Fragment.version`, `reseed`, `withReseed`): the data are not in its checksum; the
  database records which version it has (`fragment.seed_version`, a column added to old databases) and when
  the version wanted (a proc, worked out at each open) differs, `reseed` runs in a transaction, or the open
  fails naming the cause and the database is as it was.  For the places, the version is the SHA-256 of the
  list in use (`placesVersion`, from `resolve(...).hash`), and `reloadPlaces` drops and remakes the places and
  their spatial index and points every activity with a start at its nearest place again (nothing else is
  touched).  **Databases made before this are accepted** (`withLegacy`: the checksum that included the
  list, taken to have the program's own list): tried on a copy of the author's 475 MB database, it opened
  in 34 ms and migrated its record with no reload.  Opening a database now resolves the places list (about
  10 ms: it reads and hashes the file), and unpacks the cache's `system/` files the first time.

## Task 3: `nch heatmap` (GeoJSON) and a local web viewer (done)

Goal (AGENTS.md, "two layers"): something graphical that uses the selection (`nch list --save`).  Layer 1 writes files
in a format third parties understand (GeoJSON); layer 2 is a minimal local web server that
reads the URL after `localhost` as an `nch` command and shows the result.  Plotting stays
outside nch: Leaflet in the browser draws, nch only makes data and pages.

### The flow

1. `nch heatmap` writes `heatmap--...geojson` to the cache directory and prints its path.
   (Usable on its own: upload the file to geojson.io, QGIS, Kepler.gl ...)
2. `nch heatmap --web` runs the worker once itself (so errors, e.g. an empty selection,
   appear in the terminal), starts the server and opens the browser at a `localhost` URL, then
   serves until Ctrl-C.
3. The server turns each request into `nch heatmap --worker ...` (a subprocess).
4. `--worker` makes sure the output files exist (a cache hit does no work) and prints their
   paths on stdout, nothing else: the **first line is the page** (HTML), any others are data
   files the server may serve by name.  Errors go to stderr with a non-zero status.
5. The server returns the page; the page asks for the GeoJSON; the server serves it.

Why not `file://`: a page opened from disk cannot fetch another file (browser rule), and
tile.openstreetmap.org returns an "Access blocked" tile for requests without a Referer, which
is what `file://` pages send (checked with curl: 403 placeholder without, real tile with a
`http://localhost:...` Referer).  Serving over `http://localhost` avoids both.

### Decisions

* **The URL is the command line.**  Path = command, query = long options:
  `/heatmap?sel=ab12cd&style=lines&token=...` is `nch heatmap --sel ab12cd --style lines`.
  Meant to allow clickable links between pages later (an activity page, "show this on the
  map"); `--worker` is a convention for every command that makes files.
* **File names are the command line.**  `<command>` plus the options sorted by name, as
  `--name-value` pieces, in the cache directory: `heatmap--sel-ab12cd--style-lines.geojson`
  (and `.html`).  Values are limited to `[A-Za-z0-9._,-]`; anything else is refused, not
  escaped.  Cache directory: `$NCH_CACHE`, else `$XDG_CACHE_HOME/nch`, else `~/.cache/nch`.
  Same options, same files: nothing is recomputed.
* **Bookmarks, not shareable links:** a `localhost` link means nothing to anyone else, so what
  is shared is the files (the `.geojson`; perhaps later a `--standalone` HTML with the data
  inlined, which would need a basemap that works without a Referer).  A bookmark of
  `/heatmap?sel=...` is pinned and works while the server runs (the cookie survives restarts
  because the token is kept).  `/heatmap` with no `sel` means "my current selection": the
  server redirects it to the pinned form, so a reload never changes the data but the bookmark
  always shows the current selection.
* **A URL means one thing: the selection is pinned.**  `sel` = the first 12 hex digits of the
  SHA-256 of the sorted activity ids of the current selection (and the user).  Plain `nch
  heatmap` uses the current selection (and puts its `sel` in the file name).  With `--sel H`:
  if the files for H exist they are returned; else if the current selection hashes to H they
  are made; else an error: "the selection has changed since this page was opened; run `nch
  heatmap --web` again".  So an old browser tab never shows different data after `nch list --save`.
* **Styles.**  First `lines`: a `FeatureCollection`, one feature per selected activity, its
  route as `AsGeoJSON(simplified geom, 5)` (about 1 m), properties `id`, `start` (ISO, UTC),
  `sport`, `distance_m`.  Simplified with SpatiaLite (`SimplifyPreserveTopology`; `--tolerance
  M`, default about 5 m) because 3,000 rides of 2,000 points would otherwise be tens of MB.
  Later `cells`: the route points binned to a grid (`--cell M`), the number of *distinct
  activities* per cell as polygons with a `count`; small however many rides there are.
* **The page** (generated by the worker, tiny): Leaflet 1.9.4 from a CDN (unpkg or jsDelivr)
  with the `integrity` hash taken from Leaflet's download page when it is written; OSM tiles
  with attribution; fetches the GeoJSON from the server; `fitBounds`; lines drawn with weight
  2 and opacity about 0.25 on a canvas renderer, so overlaps glow.  Not embedded in nch: the
  tiles need the network anyway.
* **The server** (`serve/`, a library; commands call it for `--web`; stdlib only, no new
  dependency): `GET /<command>?...` runs the worker and returns its first file as
  `text/html`; `GET /files/<name>` returns a file from the cache directory (a plain name, no
  separators, only `.html .geojson .js .css`; `application/geo+json` for GeoJSON); anything
  else is 404.  Listens on **port 62466** (the keypad digits of "mchoo"; above Linux's
  ephemeral range 32768-60999, in no services list); `--port N` to change it; if it is busy,
  say so and stop (no silent fallback: bookmarks rely on the port).  Prints the URL, opens it
  with `xdg-open` (`--no-open` to skip; the URL is always printed).  Logs requests to the nch
  log.
* **Security** (the server runs commands named in URLs, and any web page open in the browser
  can send requests to `localhost`; binding to 127.0.0.1 only keeps other machines out):
  - bind `127.0.0.1` only;
  - a random token (128 bits from `/dev/urandom`), **kept in `<cache dir>/server-token` (mode
    0600), created on first use** (`--new-token` replaces it).  The URL that `--web` opens
    carries it once; the server then sets a cookie (`HttpOnly`, `SameSite=Strict`, so a request
    started by another site does not carry it) and redirects to the URL without the token.
    Every other request needs the cookie (or the token); without either it is 403 with a page
    that says to open the URL `nch heatmap --web` prints;
  - the `Host` header must be `127.0.0.1:PORT` or `localhost:PORT` (against DNS rebinding);
  - an **allowlist** of commands the server will run (`heatmap` only: read-only and safe to
    repeat; never `import`, `list --save`, `destroy`) and, for each, of option names and value
    characters;
  - the worker is started with an argument list, never through a shell.

### Refinements (sketched with the user, 2026-11-03)

* **Checked on the author's machine:** `xdg-open` and Firefox are installed; unpkg is reachable;
  Nim's `asynchttpserver` is in the standard library (no new dependency).  Leaflet 1.9.4
  integrity hashes, computed from the downloaded files: `leaflet.js`
  `sha256-20nQCchB9co0qIjJZRGuk2/Z9VM+kNiyxNV1lvTlZBo=`, `leaflet.css`
  `sha256-p4NxAoJBhIIN+hmNHrzRCf9tD/miZyoHS5obTRR9BMY=`.
* **Pieces:** `heatmap/page.nim` (pure: the page text; the data file name is a validated cache
  file name, so it is safe in HTML and JS), `--worker` (writes the geojson if missing and the
  page always, prints the page path then the data path), `serve/request.nim` (pure: request
  checks), `serve/token.nim`, `serve/server.nim`, then `--web`, `--no-open`, `--port`,
  `--new-token` in `heatmap`.
* **Redirect for a URL with no `sel`:** the server reads the key from the file name the worker
  returns, so `cache.nim` gets the inverse of `fileStem` (`parseStem`).
* **Hardening:** a Content-Security-Policy (scripts from the server and unpkg, images from the
  server and the OSM tile server, `connect-src 'self'`), `X-Content-Type-Options: nosniff`;
  request lines go to the nch log.
* **Integration test:** start `nch heatmap --web --no-open --port 0` (the OS picks a free port,
  printed) on a fixture database and use plain HTTP: 200 with the token and a cookie set, 403
  without, 403 for a wrong Host, 404 for other commands and for `..`, the GeoJSON content type,
  a clean stop.  It needs a built `./nch`, so the `test` task builds it first.

### Steps (each a commit; tests pass after each)

1. [x] `cache.nim` (cache directory, file names from options, the character rule,
   `isCacheFileName` for what the server may serve) and `selection/selection.nim`
   (`selectionKey`: 12 hex digits of the SHA-256 of the selected activities' file hashes and
   sessions, so it is the same in any database and does not depend on ids).  Tests: names,
   refusals, the key is stable, order-independent, and follows the selection.
2. [x] `heatmap/` with style `lines`: `params.nim` (command line; the defaults are written
   out because the options name the file), `lines.nim` (GeoJSON text, pure), `command.nim`
   (`nch heatmap [--sel KEY] [--style lines] [--tolerance M]`; prints the file's path; writes
   to a new name and renames, so nobody sees half a file).  Features carry `id`, `start`
   (UTC ISO), `sport`, `distance_m`.  Activities without a route are left out with a note on
   stderr.  Checked on the test rides: 6 routes, 154 KB unsimplified, 46 KB at 5 m, 25 KB at
   50 m.  An existing file is returned without any work, whatever else has changed; `--sel`
   for a selection that is gone and not current is an error.
3. [x] `heatmap/page.nim` (pure: Leaflet 1.9.4 from unpkg with the integrity hashes, OSM tiles
   with attribution, `fetch('/files/<name>')`, lines weight 2 / opacity 0.25 on a canvas, a
   click popup with start, sport and distance, a caption with the number of routes, `fitBounds`;
   the data name must be a cache `.geojson` name, the title is escaped) and `--worker` (makes
   the geojson if missing and the page always, prints the page path then the data path and
   nothing else on stdout; a note about routes left out is on stderr).  The page cannot be
   looked at from disk (it fetches from the server): that is step 4.
4. [x] `serve/` (a library: `request.nim` pure, `token.nim`, `handler.nim`, `server.nim`).
   - `request.nim`: `parseTarget` (a plain absolute path: no scheme/host, no whitespace or
     control characters or backslashes, at most 2,000 characters, percent-decoded),
     `hostAllowed` (Host must be exactly `127.0.0.1:PORT` or `localhost:PORT`), `cookieValue`,
     `sameToken` (compares every character; never matches an empty token), `route` (`/files/NAME`
     for names `cache.isCacheFileName` accepts, or `/COMMAND?options` for the commands in
     `commandRules` -- only `heatmap`, with only `sel`, `style=lines` and a numeric `tolerance`,
     each once -- everything else is nothing).
   - `token.nim`: 32 hex digits from /dev/urandom in `<cache>/server-token`, created empty with
     mode 0600 and then filled, kept across runs, replaced if it is not a token or on `renew`.
   - `handler.nim`: `handle(cfg, port, Incoming) -> Reply`, no sockets: GET only (405), Host (403),
     bad address (400); `?token=T` right -> 302 to the same address without it and
     `Set-Cookie: nch=T; HttpOnly; SameSite=Strict; Path=/`, wrong -> 403; otherwise the cookie must
     match (403 saying to open the address `nch heatmap --web` printed).  A command runs
     `nch [--db ..] COMMAND --worker ARGS` through an injected runner; the first path it prints
     must be an `.html` of the cache directory (else 500), and with no `sel` in the address the
     reply is a 302 to the pinned address, read back from the file name (`cache.parseStem`).  A
     failing worker is a 500 whose text is its message, escaped.  Every reply has a
     Content-Security-Policy (scripts from the server, inline and unpkg; images from the server and
     the OSM tiles; `connect-src 'self'`; no framing), `nosniff` and `no-cache`.  Each request is
     logged (events `served` / `denied`), never with the token.  `'unsafe-inline'` for scripts is
     there because the page's script is inline (it is generated by us from a validated name);
     other origins are still blocked.
   - `server.nim`: `serveForever(cfg, port, ready)` on 127.0.0.1 only with the standard library's
     `asynchttpserver` (port 0 = any free one, told to `ready`); `runWorker(exe)` starts the worker
     with an argument list, no shell, and a 2-minute limit.  A non-GET with no Content-Length is
     refused by the library itself (411) before our code.
   - Checked with the real server and `curl`: 403 without a token or with a wrong Host; 302 and
     the cookie with the token; the pinned redirect; the page (200); the GeoJSON with its type
     (20 features); 404 for `..`, `%2e%2e`, `/destroy`, `?db=` and the token file.
5. [x] `nch heatmap --web [--port N] [--no-open] [--new-token]` (`heatmap/web.nim`; `prepare` in
   `command.nim` is now shared by plain, `--worker` and `--web`): makes the files first (so an
   empty selection, no routes or a stale `--sel` is reported in the terminal and nothing starts),
   loads the token, starts the server on 127.0.0.1 (default port 62466; `--port 0` for any free
   one), prints the address, which pins what was made and carries the token once
   (`http://127.0.0.1:62466/heatmap?sel=KEY&style=lines&tolerance=5&token=...`) and
   `(Ctrl-C to stop)`, and opens it with `xdg-open` in the background (`--no-open` to print only;
   if it cannot open, a note says so).  The address line is flushed (stdout to a pipe is
   block-buffered, and a program reading it would wait for ever).  Ctrl-C ends the process with
   status 130 (`ui/interrupt.nim`; the dispatcher's `exit` log line is not written then).  A port
   that is taken stops it with `cannot listen on 127.0.0.1:PORT ... (is another ... running?)`.
   `--no-open`, `--new-token` and `--port` need `--web`; `--web` and `--worker` exclude each
   other.  Tests (`tests/heatmap/test_web.nim`) start the real `./nch` on a fixture database on a
   free port and speak HTTP: the cookie flow and pinned page and data, 403 for no/wrong token or
   Host, 404 for everything else, the token file (mode 0600, kept, renewed), an old cookie dying
   after `--new-token`, the empty selection, a taken port, Ctrl-C = 130.  `nimble test` builds
   `./nch` first (as an optimised build); without it those tests are skipped.  Not tried by the
   author's own eyes yet: the page in a browser.
6. [x] Docs here; tried by the author on real data in Firefox (2026-11-03): "very good".

### Open questions

* Later: `cells` style; named places (`select --near home`); a generic `nch serve`; links from
  one page to another (the cookie means links need no token); `--standalone` export.

## Task 7: training impulse, fitness and fatigue (done; the findings and plan are kept below)

Goal: the choochoo "FF model" (fitness and fatigue from heart rate), reusing its algorithm with a
much smaller database representation.  Read from `../choochoo/py/ch2` (`data/impulse.py`,
`data/heart_rate.py`, `data/response.py`, `data/lib.py`, `pipeline/calculate/{impulse,response}.py`,
`config/{impulse,profile}.py`).

### The algorithm, as the Python code does it

1. **Heart-rate zone, from FTHR (not max HR).**  FTHR is the *functional threshold* heart rate, the
   highest rate sustainable for about an hour.  The zone edges are percentages of it, the British
   Cycling values `BC_ZONES = (68, 83, 94, 105, 121)` (upper limits of zones 1..5).  The zone is a
   continuous number: at or below 68% of FTHR it is 1; in each band from 68% to 121% it runs linearly
   across a unit (68-83% is 2.0 to 3.0, 83-94% is 3.0 to 4.0, 94-105% is 4.0 to 5.0, 105-121% is 5.0
   to 6.0); above 121% it is 6.  FTHR is a **history** (a value from a date on) and per activity group
   (the author's default is 154 bpm).
2. **Impulse, per 10 seconds.**  Heart rate is interpolated (linearly in time) onto a 10-second grid;
   a gap longer than `max_secs` (60) gives no impulse.  `impulse = ((zone - zero) / (one - zero)) ^ gamma`,
   clipped at 0, with the defaults `gamma = 2`, `zero = 1`, `one = 6`: zone 1 is 0, zone 6 is 1 per
   10 s, zone 3.5 is 0.25.  (The code's `clip(..., inplace=True)` on a column probably does nothing;
   with `zero = 1` the value is never negative, so it does not matter.)  If HR is missing for part of
   an activity that has positions, the impulse is scaled up by `100 / coverage`.
3. **Response (fitness and fatigue).**  The impulses are summed into hourly bins, a zero is put
   in front, and an exponential decay is applied: `y[t] = y[t-1] * exp(-1/tau) + x[t]` with `tau` in
   hours, the first value replaced by `start * alpha` (`alpha = 1 - exp(-1/tau)`), the result
   multiplied by `scale`.  Fitness: 42 days, start 1, scale 1; fatigue: 7 days, start 1, scale 5.
   It is calculated every hour up to now (zeros after the last activity), so it is a smooth curve.
   Per activity it also keeps the change in each (and the time "earned" or needed to recover).
4. **Python's representation:** a database row per 10 seconds for the zone and for the impulse, and a
   row per hour for each response: millions of rows, with derived values stored as if they were data.

### The nch representation (decided with the author, 2026-11-03)

* **Heart rate** is a channel of its own, stored once: `heartrate(activity_id, t, bpm)`, `WITHOUT
  ROWID`, from the `record` messages (a `heartrate/` module, imported alongside the positions).
  Nothing per 10 s is stored.  An activity with no heart rate has no impulse.
* **The variables of the whole calculation are one named set, a row of one table**:
  `ff_model(id, name unique, gamma, zero, one, max_secs, zone1..zone5, fitness_days, fatigue_days)`:
  the impulse variables (gamma, zero, one, max_secs, and the zone edges, five percentages of FTHR,
  defaulting to the British Cycling 68, 83, 94, 105, 121) and the decay period in days of the two
  curves that are made from the impulses (42 for fitness, 7 for fatigue).  (The Python's `start` and
  `scale` are not in the model: see the decisions below.)
  `name` is for display.  A `default` row with these values is put in when the table is made (a
  seed, as for the places); more are added by a command, so that variants can be compared.  A model
  is never edited once it exists (a new one is added), because the impulses made with it would no
  longer match it; deleting one deletes its impulses.  (A model that differs only in the decay
  periods repeats the impulse rows: a handful an activity, so cheap.)
* **Impulse is stored per hour per activity per model**: `impulse(activity_id, model_id, hour_t,
  value)`, primary key `(activity_id, model_id, hour_t)`, `model_id` references `ff_model`.  A
  handful of rows an activity.  Zone and the 10-second grid exist only inside the calculation.
* **FTHR is the user's, not the model's, but every impulse depends on it.**  It is one value per user,
  and changing it is a very rare event that means starting again: `nch user --fthr` on a user who
  already has impulses deletes all of that user's impulses (every model), says so, and they are
  calculated again from scratch.  So nothing records which FTHR an impulse used.  A user with no
  FTHR gets no impulses (and is told so).
* **Fitness and fatigue are not stored:** a pure function of the hourly impulses of one model and the
  curve variables in the same model row, computed when asked (87,000 hours is ten years: trivial),
  with `--model NAME` choosing the model.

### Step 3: the model and the impulse -- built

`model/` (`001-schema.sql`, `ddl.nim`, `calc.nim` pure, `models.nim`, `impulses.nim`, `step.nim`,
`params.nim` pure, `command.nim`).

* **Tables:** `ff_model` (as decided: gamma, zero, one, max_secs, zone1..zone5, fitness_days,
  fatigue_days; checks that the values make sense; models belong to no user; `default` is a seed
  whose values are part of the fragment's checksum) and `impulse(activity_id, model_id, hour_t,
  value)` (WITHOUT ROWID, cascading from both).  A trigger on `user_profile.fthr` deletes the user's
  impulses when the FTHR changes, so the rule holds whatever changes it.
* **`calc.nim`:** `zoneOf`, `level`, `powIntegral` (the exact integral of `max(u,0)^g` along a
  straight line, with the clipping), `hourlyImpulse` (readings to hourly values, split at hour
  boundaries, nothing across a gap over `max_secs`, hours covered with no impulse stored as 0).
  `bucketSeconds` (3600) is a constant.  On the 2018-08-27 ride it gives 72.44 against 72.53 for a
  replica of the Python's 10-second grid (0.1%).
* **When impulses are made (changed 2026-11-03 after import proved slower; first built eagerly):**
  only when wanted, by `nch ff`, and only for the model it uses.  Import stores the heart rate and
  nothing else; `nch user --fthr` and `nch model --add` work nothing out.  `calculateMissing(db, user,
  model)` finds the activities with heart rate and no impulses for that model and fills them in (in one
  transaction), so the first `nch ff` after an import is the slow one.  A changed (or cleared) FTHR
  deletes all of that user's impulses by the trigger, and `nch user` says so.
* **`nch model`** lists the models; `nch model --add NAME [--gamma --zero --one --max-secs --zones
  A,B,C,D,E --fitness-days --fatigue-days]` adds one (variables not given are the default's).
  There is no delete yet.  `nch user --fthr` says if impulses were deleted.
* **Help:** `nch help` no longer repeats "(see `nch X --help`)" for each command: one line at the end.
* The schema changed: `nch destroy -f` and a re-import (the same one as for steps 1-2).

### Step 4: fitness and fatigue -- built

`ff/` (`curve.nim` pure, `params.nim` pure, `command.nim`).

* **`curve.response`:** `y[h] = y[h-1] * exp(-1 hour / tau) + x[h]` from the first hour with an impulse to
  the end of the last day asked for; starts from 0; `dayEnds` picks the last hour of each day of a timezone.
  Tested against the sum of what each impulse has left.
* **`nch ff [--model NAME] [--from DAY] [--to DAY] [--hourly] [--fitness-scale S] [--fatigue-scale S]`**
  prints CSV (`time,fitness,fatigue`) of the current user to standard output, for plotting elsewhere:
  a row a day (the value at the end of the day), or an hour (labelled by the end of the hour, with its
  offset: `2018-08-27T14:00:00-03:00`).  **Days are those of the computer's timezone** (`--utc` for UTC);
  `--from`/`--to` are days of that zone.  The impulses stay in UTC hours; a day's value is that of the
  last whole hour ending before its midnight (in a half-hour zone such as India's, the hour ending half
  an hour early: under half an hour of decay).
  `--to` defaults to today, so the curves fade out after the last activity.  The scales default to 1
  (the original used 1 and 5).  It works out the impulses that are lacking first (see above); an error if the user has no FTHR, or no activity with heart rate, saying what to do.
* **Output goes to the cache** (changed 2026-11-03): `nch ff` writes a CSV in the cache directory and
  prints its path; `--stdout` prints the CSV instead and makes no file.  The name is
  `ff--fatscale-1.0--fitscale-1.0--key-KEY--model-default--res-day--to-2018-09-05--tz-utc.csv` (plus
  `--from-DAY`).  **KEY** (`impulses.inputKey`) is 12 hex digits of a hash of everything the curves
  depend on: the FTHR, the model's values, and the file hash and session of each activity with heart
  rate (not database ids), like the heat map's selection key.  So a file that exists is current:
  `nch ff` then does nothing, not even the impulse calculation.  `--to` is always written out (today
  if not given), so a default run makes a new file each day; the zone is the UTC offset at the end of
  the last day (`tz-east-10800`).  Old files are not deleted (a cache clean-up command is wanted for
  these and the heat map's).  `csv` is now an allowed cache extension.
* **`nch ff --web` / `--worker`** (as for the heat map): `--worker` makes the CSV and a page and prints the
  page's path, then the CSV's; `--web [--port N] [--no-open] [--new-token]` serves them on 127.0.0.1 and
  opens `/ff?...` (the address carries the options that were given, so a reload follows the data).  The
  page (`ff/page.nim`, pure) loads **d3 7.9.0 and Observable Plot 0.6.17 from unpkg under their integrity
  hashes** (the CSP already allowed unpkg), fetches the CSV from `/files/` and draws fitness and fatigue as
  two lines with a pointer tip; days are drawn in UTC (their labels are already local dates), hours in the
  browser's zone.  **Whether Plot is fast enough for hourly data over years is not known**: try
  `nch ff --hourly --web`; uPlot is the fallback.  `--hourly` is chosen when the command is run (there is
  no switch in the page).
* **The server code was generalised for this:** `serve/launch.nim` (`serveWeb(g, command, options, cacheDir,
  query)`, moved out of `heatmap/web.nim`), and `serve/request.nim` has a `CommandRule` per command
  (options that take a value, flags that are `name=1`, and the option that is "pinned" in the address:
  `sel` for the heat map, none for ff).  `defaultPort` moved to `serve/request.nim`.  csv files are served
  as `text/csv`.
* **One idea, one name (consistency pass, 2026-11-03):** the heat map's `sel` and ff's `key` were the same
  thing (a hash of everything the file was made from, in its name), so now both are **`key`**, in file
  names, in the option (`nch heatmap --key K`, `nch ff --key K`: "the file with this key; if it is not
  there and the key is not the current one, the data have changed: say so"), and in the server's rule
  for both (the request lacking `key` is redirected to the same address with the worker's key, plus the
  options it had; the defaults are no longer written into the address).  Older notes in this file that
  say `--sel` / `sel-` mean this.  The printed address is `http://localhost:PORT/...` (the server still
  binds 127.0.0.1 only, and accepts either name in the Host header).  Shared code: `serve/webopts.nim`
  (`--worker --web --port --no-open --new-token`: parsing, their combinations and their help text, used
  by both commands), `serve/pages.nim` (`fill`, `htmlEscape`, `writeAtomic`), `serve/launch.nim`.
  Existing heat map cache files (`heatmap--sel-...`) are simply made again under the new names.
* **Latest values (2026-11-03):** at a terminal (not with `--stdout`, `--worker` or `--web`, and only for the
  current data) `nch ff` prints the path, then the latest value of each curve and the share of the earlier
  days (the day-end values from the first day with an impulse) on which it was higher, in one line:
  `2026-11-03 15:00  fitness: 71.5 (top 4%),  fatigue: 18.5 (top 56%)`, the number and the "top" part
  coloured (fitness green, fatigue red; `ff/stats.nim` and `curve.standingAt`, pure); "top 4%" means 4%
  of earlier days were higher.  "Latest" is the last whole hour for today (labelled with the date and
  time), or the end of the last day if `--to` is earlier (labelled with the date).  The value is scaled by the scale options; the share is not.  This
  needs the impulses, so a plain run calculates them if lacking even when the file is already there (the
  file is not made again).
* **The chart:** fitness green (`#2f9e44`) and fatigue red (`#e03131`), as in the terminal; **drag to zoom** (the
  chart is drawn again with the dragged span as its time axis, from the points inside it), **double-click to
  zoom out**.  Plot has no zoom of its own; this is a small brush written in the page (`ff/page.nim`).  The
  zoom is not kept in the address.  Not done: panning, wheel zoom.
* **A compiler trap met on the way:** `var p = ""` followed by `p = cacheFile(...).get` (`.get` of a temporary
  Option, assigned on to a var) left a dangling string in this Nim: the path became garbage (once it was
  another string's contents).  Keep the Option in a `let` and take `.get` from that.
* Not done: a form column (fitness minus fatigue); a switch between days and hours in the page.
* Not compared with the Python's output directly (no pandas here); the recurrence is the same as its
  `ewm` form (see `data/lib.py`), and the impulses it uses agree with the Python's grid to 0.1%.

### Step 1: `nch user` (per-user information) -- built

What the algorithm needs per user is the **FTHR** (agreed: not max heart rate; nothing in the
current Python code uses max or resting HR).  **One value per user, no history; one name** (the
existing `user.name`, the key for `--user`; no separate display name).

* **A `user/` module** (newer than `importer`, which it reads for counts) owning
  `user_profile(user_id primary key references user(id) on delete cascade, fthr integer)`, a row made
  when a value is first set; `user` itself stays in `db/`.
* **Command line** (options are enough):

      nch user                              the users: name, FTHR (blank if not set), activities
      nch user --add NAME [--fthr N]     make a user (never implicit: a typo must not make one)
      nch [--user NAME] user --fthr 154     set FTHR (of the current user)
      nch [--user NAME] user --clear-fthr
      nch [--user NAME] user --rename NEW

  Names: 1-32 characters, letters, digits, `_`, `.`, `-` (not first): they appear in `--user` and
  in comma-separated lists (`--users a,b`).  The `default` user cannot be renamed (it is made again
  whenever a database is opened).  FTHR is a whole number of bpm, 80 to 230.  `nch destroy --user`
  already removes a user.  Changes are logged (event `saved`).

  **As built** (`user/`: `001-schema.sql`, `ddl.nim`, `params.nim` pure, `command.nim`): exactly the
  above.  `nch user` lists `user fthr activities` (activities counted per user, with commas;
  FTHR `-` if not set); `--add NAME [--fthr N]` makes a user; `--fthr N`, `--clear-fthr`,
  `--rename NEW` act on the user given by `--user` (the default user if none) and may be
  combined; a bare `NAME` is refused and the message says to use `--add NAME` or `--user NAME`.
  A user is refused if the name is taken; `default` cannot be renamed; `nch --user nobody user ...`
  says there is no such user and makes nothing.  Names and FTHR are checked before the database is
  opened.  The FTHR change that must clear impulses is not there yet because there are no
  impulses: it goes in with step 3.

**Default user, changed after step 1:** `user.is_default` (a partial unique index: at most one is 1)
marks the user commands work on without `--user`.  An empty database gets one called `default`,
flagged; if the flagged user is deleted and others remain, the oldest becomes the default.  So the
default can be renamed.  `nch [--user NAME] user --default` moves the flag (`--add NAME --default`
makes a user and does so in one go); `nch user` has a `default` column ("yes").  `openStore` takes
`""` for "the default".  The schema changed, so an existing database needs `nch destroy -f` and a
re-import.

**Decisions on the impulse calculation (2026-11-03, discussed, not yet built):**

* The unit of time for bucketing is **one hour, a named constant in the code**: not a model column and
  not changeable by the user.  Changing it later means recalculating every impulse.  A bucket's lump
  is placed at its **midpoint** when the decay is applied (the error otherwise is up to about
  bucket/tau of that hour's impulse: under 0.6% for the 7 day fatigue constant).
* **No 10 s grid.**  The Python resamples the zone onto 10 s with pandas only for a regular index;
  its real job (irregular recording intervals must not weight the result) is done by weighting each
  reading by the time it covers.  We integrate directly: for each pair of consecutive readings no more
  than `max_secs` apart the zone is a straight line in time, and the impulse function is integrated
  exactly over the interval and added to the hour's bucket.  The **unit stays "per 10 seconds"**
  (the integral over seconds, divided by 10) because the fitness and fatigue scales were tuned to it.
* **A gap longer than `max_secs` gives nothing** (the Python's `limit` fills the first 60 s of every
  long gap; we deliberately do not).
* Check against the Python on a test file by comparing daily totals; the tolerance starts at **1%**
  and may widen to **10%** if the difference is explained by where the Python's grid points fall
  (these models are not precise, and when an impulse "kicks in" can matter more than that).

* **The curves have no `start` and no `scale`** (decided 2026-11-03).  The Python's `start` replaces
  the first hour's value (1 for both) and fades as `exp(-t/tau)`: it is an initial condition of no
  lasting effect, so the curves start from 0.  Its `scale` (1 for fitness, 5 for fatigue) is a
  multiplier of the finished curve only, to make the two comparable in size: it belongs to the
  display (an option of the command that shows them).  So the comparison with the Python has to
  ignore the first weeks (fatigue) or months (fitness), or run the Python from 0.
* **No coverage correction** (the Python scales an activity's impulse by `100 / coverage` where some
  records lack heart rate).  It amounts to filling missing values with averages, like a longer
  `max_secs`; where there is no heart rate there is no impulse.
* **The decay** is `y[h] = y[h-1] * exp(-1 hour / tau) + x[h]` over the hourly impulses `x`, as in the
  Python (a lump counts as at the end of its hour; placing it at the midpoint changes a value by
  `exp(0.5 h / tau)`, 0.03% for the 7 day curve, so it is only a comment in the code).

### Open

* Per sport (activity group) FTHR and models: later, if wanted.

### Later steps (each a commit)

2. Heart rate as a channel -- built.  `heartrate/` (`001-schema.sql`, `ddl.nim`, `step.nim`) owns
   `heartrate(activity_id, t, bpm)` (WITHOUT ROWID, cascades from `activity`), one reading per second
   at most, zero or invalid readings dropped.  The importer knows nothing of it: a module registers an
   `ImportStep` (`db/channel.nim`: the record fields it wants, and a function that writes its rows for
   an activity inside the import's transaction).  `extract.readActivities` collects the wanted fields in
   the same pass (sorted, last of a second kept, assigned to sessions as coordinates are), the importer
   calls each step per activity and counts the rows (`ImportResult.extras`, shown as "2,099 heart-rate
   readings" in the import line and the log).  Steps are listed in `modules.allImportSteps` and reach
   `import` through `Globals.importSteps`.  The schema changed, so an existing database needs
   `nch destroy -f` and a re-import.
3. (built, see above) The model and the impulse: `ff_model` (seeded with `default`), the zone and impulse functions
   (pure; tested on numbers worked by hand and against the Python code on a test file),
   `impulse(activity_id, model_id, hour_t, value)`, calculated for activities that have heart rate
   and whose user has an FTHR, and cleared when that FTHR changes; `nch model add/list`.
4. (built, see above) Fitness and fatigue: the decay (pure; checked against the Python output for the same impulses) and
   a command that prints or exports them for an external plotting service, as with the heat map.

## Task 6: places, and the start of an activity as a point (in progress)

Why: `list -v` should say where an activity started ("a ride in another continent"), `--near`
should mean "starts near" (how rides are named), and named places want a home in the database.

### Design (agreed 2026-11-03)

* **A `place` table** (`places/` module): name, country (ISO two-letter), population, `source`
  (`geonames` | `user`, for places the user names later), a `POINT` geometry (SRID 4326) with a
  spatial index.  Global: no user, so `destroy --user` leaves it.
* **Loaded when the database is made**, from a list the program carries: GeoNames cities5000
  (towns and cities of 5,000 people or more: 69,999 places; 1.2 MB gzipped in the program; about
  0.5 s to load, about 10 MB in each database).  Done by a **seed** on the fragment
  (`Fragment.seed`, run right after the fragment's SQL in the same transaction, once), because
  data is inserted from Nim, not from SQL files; the seed makes the spatial index *after* the
  rows (5x faster).  The 15,000+ list (34,197 places) would be half the size, 1,000+ (171,770)
  2.5x: `tools/makecities.nim` makes the list from any of them.
* **Tests** are built with `-d:nchSmallPlaces`, which carries a 34-place list
  (`cities-test.tsv`) instead, so a test database costs nothing; one test checks the real list.
* **Nearest place:** a bounding-box search on the spatial index, widened (1, 5, 20, 90, 360
  degrees) until something is found, then once more in a box that certainly holds everything as
  near (degrees of longitude are short away from the equator), and wrapped across the date line.
* **The start of an activity** becomes a `POINT` on `activity` (with its own spatial index),
  written at import; `--near` means "starts within the radius"; `latest` / `previous` use that
  start as the centre.  (Needs `nch destroy -f` and a new import.)
* **`list -v`** gets a `place` column before `file`: `Santiago, CL`; more than 10 km away
  `Coyhaique, CL (180km)`; `-` if the activity has no positions.  Columns are padded by
  characters, not bytes (accented names).
* Credit: `NOTICE` (GeoNames is CC BY 4.0).

### Steps (each a commit; tests pass after each)

1. [x] The seed hook (`Fragment.seed`, `withSeed`), the `places/` module (`001-schema.sql`,
   `data.nim` reading the carried list, `seed.nim` loading it and `nearestPlace`), `cities.tsv.gz`
   made by `tools/makecities.nim`, `NOTICE`, `-d:nchSmallPlaces` in the test builds.  A new
   database takes 0.55 s and is 11 MB.  Tests found a real bug on the way: the search box did
   not wrap round the date line, so a point just east of it was matched to Honolulu, not
   Auckland.
2. [x] `activity.start`, a `POINT` with a spatial index (`importer/001-schema.sql`), set at import
   from the first position (NULL without positions).  `--near LAT,LON --radius KM` is now
   "starts within": the index finds the starts in a box (two boxes if the circle crosses the date
   line: `boxes`), then the distance on the ground decides; `latest` / `previous` use where that
   activity started as the centre (`startOf`), and the line says `(the start of the latest
   activity)`.  The route and its index remain, for the map; "passes through" could come back as
   `--through`.
3. [x] **The nearest place is stored with the activity**: `activity.place_id` (references `place`,
   `on delete set null`, indexed), set at import with the start (`importer.nim` asks
   `places/seed.nim`'s `nearestPlace`), so `list -v` needs no lookup: a `place` column before
   `file` from a join, `Santiago, CL`, or `Coyhaique, CL (180km)` if more than 10 km away
   (`placeText`), `-` if unknown.  The places fragment now comes before the importer's in
   `modules.nim` (the newer module may use the older).  Table columns are padded by characters
   (`padLeft` / `padRight`; "Valparaiso" is 10 wide, not 11).  Import of the whole test tree
   (79 files, 74 activities) still takes about 2 s.  Needs a re-import.
   **Seen on real data (the test files), not decided:** the nearest place is often a district
   of the city (`Nunoa` for rides in Santiago, `Whitechapel` for London, `Wersten` for
   Duesseldorf), because GeoNames lists those as separate populated places.  Options: prefer
   the most populous place within some radius (say 15 km) over the nearest; or the 15,000+
   list (it still has Nunoa); or leave it (it is the nearest place).
   The nearest place being a district was seen on real data and accepted ("district is fine").
   **Seen by the author, fixed in 3b:** an old database used to fail with "no such column".
3b. [x] **A database that is out of date is recognised.**  The `fragment` table records the SHA-256 of
   each fragment's SQL (`Fragment.checksum`); opening a database whose recorded checksum differs
   from this build's, or whose `fragment` table has no checksums at all (made before this),
   fails with "the database was made by a different (an older) version of nch ...; it cannot be
   updated: run `nch destroy -f` and import again" instead of SQLite's "no such column".  (Why it
   was needed: while unreleased, a fragment is edited in place, so its *name* does not change.  A
   seed's data is not part of the checksum; a changed list of places needs a new fragment.)
   `nch destroy` (whole database) needs no schema, so it still works on such a database.
3c. [x] **District entries are left out of the list** (decided after the author's rides in Providencia
   were labelled Nunoa): `tools/makecities.nim` drops GeoNames feature code PPLX ("section of a
   populated place": suburbs and districts), 5,309 of 69,999, leaving 64,690 places (1.13 MB).
   On the author's 1,108 starts: nearest place = Santiago for 1,086 (was Nunoa for 1,084).  The
   biggest-place-within-15-km rule was tried and not needed.  Providencia, Las Condes, Vitacura,
   La Reina and Macul are in GeoNames only as administrative areas (ADM3, no population), so no
   list of populated places has them; the answer for those is the user's own named places
   (`nch place add`, item D: not needed yet).  The tool also writes `cities.version` (the SHA-256
   of the list), which is part of the places fragment's checksum (`withSeed(seed, version)`), so
   a database made with another list is refused like any out-of-date one.  The `test` task
   builds `nch-test` (short list, like the tests) for the subprocess tests, so `./nch` is never
   replaced by a test build.
3d. [x] **`list -v` says where each ride started in three columns, `position`, `place`, `file`**:
   `position` is the start as `-33.4362,-70.6090` (lat,lon, four decimals = about 10 m, as Google
   Maps takes it), or a dim `no GPS` if the file has no positions; `place` is the nearest place
   from the list (a name always exists when there is a start), with the distance if over 10 km
   (`Coyhaique, CL (180km)`), blank if there is no start.  Seen on the author's data:
   four rides (e.g. `2018-12-16-lyn.fit`: 195 records, a session and a lap, 856 m in 3 min) have no
   position field anywhere in the file, so nothing can be shown for them and a place is not
   guessed from neighbouring rides.
4. Docs.

## Task 5: `nch list` replaces `nch select` (step 1 built)

Why: `select` and a listing would take the same options, and you want to see what you pick.
One command: the criteria say *which* activities, `--save` says "and keep them", `--show` shows
what was kept.  What is printed is what is saved.

### Design

* **`nch list [CRITERIA] [--save]`**, **`nch list --show`**.  Criteria (as `select` has now):
  `--users A B C`, `--from`, `--to`, `--near LAT,LON|latest`, `--radius KM` (alone = `--near
  latest`), `--newest N`, `--oldest N`, `--latest`; new: `--sport A B` and `--sub-sport A B`
  (several values mean "any of them"; an unknown name is an error that lists the sports in the
  database).  No criteria: all of the current user's activities (so `select --all` goes).
  `--show`: the stored selection; an error with any criterion.  `--save`: replaces the
  selection with what is listed (also an empty list: then it says so).  `-n` is not needed:
  `--newest/--oldest N` limit both the list and what is saved.  `nch select` is removed.
* **Module `selection/`** (renamed from `select/`; the table is already `selection`): `list`
  is its command, in `command.nim`.  A module is named for the concept it owns (as `importer/`
  owns activities), its commands are what it offers (the layout rule in "Code layout" now says so).
  `selection/001-schema.sql` is the same table, so the fragment is now named
  `selection/001-schema.sql` (a database with the old name is refused: `nch destroy -f` and
  re-import, no data of value is at stake yet).  `heatmap` uses `selection/selection.nim` (the key).
* **One SQL builder:** the "which activities" `where` text is built once from the criteria;
  `list` selects rows with it, `--save` inserts the same rows (`insert ... select`).
* **Sport and sub-sport** are columns of `activity` (from the FIT session): `sport` is
  cycling, running, swimming, walking, `fitness_equipment`, `transition` (the gaps in a
  triathlon), `generic`; `sub_sport` is a refinement (`road`, `trail`, `open_water`,
  `virtual_activity` ...) and is often `generic` or missing (about half of the author's rides),
  so `--sub-sport road` misses some road rides: the help says so.  **A multisport file is
  several activities** (a triathlon is swim, transition, bike, transition, run; one test file
  has 19 sessions of a swim-run), so `--sport cycling` is the bike leg alone.  Nothing is
  excluded by default; `transition` rows are shown as they are.
* **The table** (pure function in `selection/table.nim`, tested without a database): one row
  per activity, oldest first: `date` and `start` (your time zone, as `--from`/`--to` are
  read), `sport` (`/sub_sport` added only if neither empty nor `generic`), `distance` (km, one
  decimal), `active` (timer time = active/moving time, h:mm, as Strava's moving time; a total
  elapsed time, pauses included, is stored too and could be an `elapsed` column, e.g. with
  `--elapsed`, later); a `user` column only if more than one user is listed;
  `--file` adds the file name (to see which rows belong to one multisport file).  No `id`
  column: nothing takes an activity id yet (add it with the first command that does).  Last line:
  the count, the total distance and time, and a count by sport when there is more than one
  (`13 running, 2 swimming`).  After `--save`: `saved 42 activities as the selection`.  No
  colour for now.
* **Log:** `list` is logged like other commands (`run`, `exit`); `--save` adds a new event
  `saved` (`42 activities`), in `ui/vocabulary.nim` with its look (green).

### Steps (each a commit; tests pass after each)

1. [x] `select/` is `selection/` (tests mirror it), `select` is `list` with `--save` and `--show`
   (`--show` takes no criteria and not `--save`), without `--all`.  One SQL builder:
   `matchSql(userIds, criteria, centre, columns)` is the query for the matching activities, used
   to count them and by `saveSql` (`insert ... select id from (<that query>)`).  The output is
   still a one-line summary (`matched 3 of 74 activities, ...` / `saved 3 of 74 activities as
   the selection, ...`); heatmap's messages, `commandNames`, usage and tests are changed.  Found
   on the way: `parseArgs` ignored its `zone` parameter (always the local zone): fixed.
   `nch log select` is no longer accepted (`select` is not a command), though old log lines
   still say `select`.
2. [x] `--sport A B` and `--sub-sport A B` (several values and repeats mean "any of them"; lower
   cased, so `Cycling` works; `none` means not recorded, i.e. NULL).  Checked against the
   activities of the users being searched: an unknown name is an error that lists what they have
   with counts (`they have: running 32, cycling 21, swimming 13, ...`), exit 1, nothing changed.
   Applied before `--newest/--oldest` (the newest *cycling* activity).  A sub-sport is checked
   against all of the users' sub-sports, not those of the sport given, so `--sport cycling
   --sub-sport open_water` is accepted and finds nothing.  The values are quoted in the SQL.
3. [x] The table (`selection/table.nim`, pure; the time zone is a parameter): header, a row for
   each activity oldest first (`date`, `start`, `sport`, `distance`, `active`; `user` after
   `start` only if several users are listed; `--file`, a display option that `--show` accepts,
   adds `file` last), then `42 of 310 activities, 2,013.4 km, 98:12 h (13 running, 2 swimming)`
   (the `of 310` is what the users have, left out for `--show`; the count by sport only when
   there is more than one, most first).  `--save` adds `saved 42 activities as the selection`
   and logs the new event `saved`.  `--show` of an empty selection says `selection: empty`.
   Then, as asked: `-n N` is `--newest N`; `-v`/`--verbose` (replacing `--file`, which was
   never in the help) adds the path the file was imported from (where it was last seen, else
   its name); `active` is shown by the interval rule above; looks: transition rows dim all
   through, `-` (not recorded) dim, a distance under 50 m or an active time under 30 s
   (a stray recording: `0.0 km`) yellow, the `saved N activities as the selection` line green;
   not done, by choice: colours per sport, a dim header.
4. [x] `--distance RANGE` and `--active RANGE` (`selection/ranges.nim`, pure): `a-b`, `a-`,
   `-b`, both ends inclusive, either end may be left out (not both), exactly one hyphen (so
   `1-2-3` and a bare `5` are errors with an example); a backwards range says so.  A distance
   is always km, a decimal number with no unit (`5`, `2.5`, `0.5`), digits and a dot only (not
   `1e3`); `m` is never a distance, it is minutes (so `500m` and `5km` are errors: write `0.5`);
   an active
   time is written as it is printed (`45s`, `22m`, `1h30m`, `2d`; units d h m s, largest first,
   each once, a unit on every number: `90` is an error).  Not recorded (NULL) is never in a
   range.  Applied before `--newest/--oldest`.  A value that starts with `-` is read as a
   value by every single-valued option (`--distance -5` is "up to 5 km"; tested).  Named
   `--active` after the column; dates stay `--from`/`--to` because ISO dates have hyphens.
   Idea, not built: `--longest N` (by rank, like `--newest`).
4b. [x] **`centre~tolerance` and `latest`.**  `--distance 42~2` is 40-44 km, `--active 2h~15m`
   is 1h45m-2h15m, the tolerance is an amount or a percentage of the centre (`~10%`); `~`
   never appears in the hyphen ranges, so there is no clash and no `+5` / `-5` ambiguity.  The
   centre may be the word **`latest`**, also for `--sport latest`, `--sub-sport latest` and
   `--near latest` (and `--radius` alone).  **Rule: `latest` is the newest activity among
   those that meet the criteria that do not mention `latest`** (users, dates, plain ranges,
   named sports; not `--newest/--oldest`, which pick afterwards), so the order of options does
   not matter and all uses of `latest` share one reference.  `--sport cycling --distance
   latest~10%` is cycling rides near the length of your latest cycling ride; `--sport latest
   --distance latest~10% --active latest~15%` is rides like your latest.  This changed `--near
   latest`, which used to take the latest of all the users' activities.  A line `latest: ...`
   says which activity it found.  Errors, with nothing changed: no activity meets the other
   criteria; the latest has no distance / active time / positions recorded.  Not built: a
   reference other than the latest (an id, a date, ...) beyond `previous` (see 4c).
4c. [x] **`previous`**: the other reference.  `previous` is the one activity in the selection
   stored before this command (so you pick any ride with `nch list ... --save`, then
   `--sport previous --distance previous~10% --active previous~15%`, `--near previous`).  An
   error unless exactly one activity is selected ("it has N"), nothing changed.  It is read
   before `--save` replaces the selection, so one command can find rides like it and keep them;
   running that command again then fails, as the selection has many.  It is explicit, not
   filtered by the other criteria; `previous` is resolved first, then `latest` is found among
   the criteria that do not mention `latest`, previous ones included, so they mix
   (`--sport previous --distance latest~20%`).  `latest` and `previous` cannot both be given to
   `--sport` or `--sub-sport`.  A line `previous: ...` says which one.  Internally a
   criterion carries a `Reference` (`refLatest` / `refPrevious`) instead of a flag each; the
   single resolution step is `resolve` in `selection/command.nim`.  (The name could be read as
   "the ride before the latest"; the help says what it means.)
5. Docs; try it on the test data (mixed sports) and on a real library.

## Task 4: one vocabulary for the log and the screen, and `nch log` (done)

Problem: the log has a free-text line with a "topic" and no convention (only `import` puts a
keyword first), colours on screen are chosen in the display code, and the hint after an import
is a `grep` over a log that accumulates.

### Design

* **A line is `time LEVEL command event text`.**  `command` is what the user ran (`import`,
  `destroy`, later `heatmap`, `serve`); `nch` is only for the dispatcher's own trouble (e.g.
  the log could not be opened).  The run and exit lines carry the command they belong to
  (`import  run  /home/andrew/fit/bike`, `import  exit  1`), so `nch log import` shows a whole
  run.  (The old name for `command` was "topic"; for `event`, "keyword".)
* **`event` is a value of an enum** in `ui/vocabulary.nim` (infrastructure, knows no command):
  `start run exit imported duplicate unchanged failed advisory note done deleted ...`, each with
  its text form and its one **look** (colour, bold, dim): imported green, duplicate and
  unchanged grey (dim), failed red (bold), advisory yellow, note/start/done/run/exit plain or
  dim.  The look is chosen by an exhaustive `case`, so an event without a colour does not
  compile, and the log call takes the enum, so an unknown event cannot be logged.  A new event
  is one new enum value in that file.
* **The screen uses the same table:** the counts line (`advisories 85`, `duplicates 1`,
  `failed 2`, `imported 1,112`) takes its colours from the event of the same name.  Plain
  (piped) output stays uncoloured.
* **Level** (INFO / WARN / ERROR) stays, separate from the event; nothing user-facing mentions it.
* **`nch log [COMMAND...] [EVENT...] [--last] [-n N]`** (`log/`, newer than the others): COMMANDs
  and EVENTs are told apart because the two sets never overlap; AND between the kinds, OR
  within one; an unknown name is an error that lists the known ones.  `--last`: only the latest
  run of the given command(s), from its `run` line to the end.  `-n N`: only the last N
  matching lines.  Output is the log lines with the event word coloured (no colour when piped
  or `NO_COLOR`); lines from older versions of the log are shown plain.  The file itself stays
  plain text: an escape next to the word would stop `grep -w` matching.
* **The hint becomes** `more: nch log import advisory duplicate --last`, naming only what
  happened.

* **Later: log level filtering in `nch log`** (e.g. `--level warn`: that level and above).  The
  level is already in every line (INFO / WARN / ERROR) and separate from the event, so this is a
  filter on the parsed line; note that failed lines are ERROR and advisories WARN, so it
  overlaps with the event filter and may matter mostly for new events.
* **Later: light and dark backgrounds.**  Only the basic ANSI colours plus bold/dim are used, which
  terminals remap through their theme, but `dim` can all but vanish on a light background and
  yellow is poor on white.  `look(event)` would take a theme (`light` / `dark`), from
  `NCH_THEME`, else guessed from `COLORFGBG` (set by some terminals), default dark; not by
  querying the terminal's background colour (fragile).  Every look is in `ui/vocabulary.nim`,
  and the live display and `nch log` both use it.

### Steps (each a commit; tests pass after each)

1. [x] `ui/vocabulary.nim` (`LogEvent`: start run exit imported duplicate unchanged failed
   advisory note done deleted; `look` is an exhaustive `case`; `parseEvent`; `span(text,
   event)`), the log API `log(level, command, event, text)`, the new line format (command padded
   to 8 columns, event to 9), every caller (`nch.nim` run/exit now carry the command, destroy,
   the import log sink), the display counts taking their looks from the events.  Tests: words
   unique and parseable, the important looks, the counts' looks equal the events', line format.
2. [x] `log/`: `lines.nim` (pure: take a line apart, filter by command and event, `--last` = from
   the latest `run` line of the given commands, `-n`, styled spans) and `command.nim` (`nch log
   [COMMAND...] [EVENT...] [--last] [-n N]`; names are told apart by what they are, an unknown
   one lists the known; colour only on a terminal, not with `NO_COLOR`; `nch log` itself is not
   logged, or `--last` would always find itself).  `commandNames` in `cli/common.nim` is the
   one list of commands.  Lines from before the format change are shown but match no filter,
   and `--last` says why it found no run.
3. [x] The hint is `more: nch log import <what happened> --last` (the grep recipe, the path
   quoting and the `~` helper are gone); the import usage text points at `nch log --help`.

## Task 2: database (steps 1-3 built: `nch import` with segments, fast re-imports, display and log; more is added piecemeal)

### Engine: leaning to SQLite + SpatiaLite

* User preference: no Docker (dislikes it more than they like Postgres); data volumes are
  small (personal activities), so Postgres's scale is not needed.  Postgres+PostGIS would
  mean a container (rootless Podman + compose/Quadlet) and `libpq`; SQLite means one file.
* choochoo's spatial use (py/ch2, geoalchemy2): routes stored as `Geography` lines with
  M / ZM values (distance, azimuth, elevation, time); queries cast to geometry and
  transform to a local UTM zone (`common/geo.py:utm_srid`) for sectors/climbs, route
  clustering, "nearby" and map display.  ~38 distinct `ST_*` functions.
* Probe of `mod_spatialite` 5.1.0 (GEOS 3.12, PROJ 9.5) on this machine
  (`/usr/lib64/mod_spatialite.so`; loads from Python `sqlite3`):
  * 27 functions exist under the same name (transform, length, distance, intersects,
    intersection, buffer, covers, hausdorff, concavehull, offsetcurve, locatebetween,
    x/y/z/m, start/end/pointn, ...).
  * 9 under another name: SetSRID, MakePoint, MakePointM, MakeLine (aggregate), CastToXY
    (force2d), CastToXYM (force3dm), ST_Line_Substring, ST_Line_Interpolate_Point,
    ST_Line_Locate_Point, DissolvePoints (dumppoints), ST_MakePolygon.
  * Missing: `ST_Dump` (do in Nim / SQL), `ST_ClusterDBSCAN` (cluster in Nim, or drop).
  * No `geography` type: store lon/lat geometry (SRID 4326) and use UTM or the ellipsoidal
    length (`GLength(g, 1)`).
  * Checked OK: XYZM linestrings keep M/Z, ellipsoidal length, line interpolation and
    point location, MakeLine aggregate.
* With `proj` installed (`/usr/share/proj/proj.db`) the remaining checks pass:
  * UTM (EPSG:32719) length of a 0.01 deg test line is 929.96 m vs 930.08 m on the
    ellipsoid (analytic answer 930.079): the 0.013% gap is the UTM scale factor.
  * Buffer + intersects, `ST_OffsetCurve`, and `Transform` between 4326 and UTM work.
  * R*Tree spatial index: `CreateSpatialIndex('act','route')` builds `idx_act_route*`
    tables, and a `SpatialIndex` bbox search finds the right rows.
  * **Loading from Nim works**: `db_connector` (official; `nimble install db_connector`)
    has `enable_load_extension` / `load_extension` bindings over libsqlite3; a Nim
    program loaded `/usr/lib64/mod_spatialite.so`, ran `InitSpatialMetaData`, and got
    the same UTM length.  Note `DbConn` is a `PSqlite3`, so qualify `db_sqlite.close`.
* **Gotchas versus PostGIS** (matter for choochoo's M-based routes):
  * `ST_Line_Substring` interpolates Z but **does not interpolate M** (new points get
    M = 0).  If a sub-route needs its M (time / distance), compute it in Nim.
  * `ST_LocateBetween` returned only the vertex at M=60 for range 30..90, where PostGIS
    returns the interpolated line portion.  Do not rely on it for ranges.
  * No `geography`; SRID 4326 geometry only (use UTM or `GLength(g, 1)` for metres).
### Step 1 as built: `nch import`

(Written when step 1 was built.  Step 2, below, moved the code into the `activity/` module
and replaced `db/migrations.nim` and `PRAGMA user_version` by SQL fragments in each module.)

```
nch [--db PATH] [--user NAME] import [-q] PATH...     (PATH: a file, or a directory searched
                                                       recursively for *.fit / *.FIT)
```
* **Database file:** `--db PATH`, else `$NCH_DB`, else `~/.local/share/nch/nch.db`
  (`std/appdirs.getDataDir`); created on first use.  `--user NAME` selects an existing user
  (default: `default`, created by migration 1); there is no `nch user` command yet.
* **Bootstrap:** every database command starts with `openStore` (`db/store.nim`): create the
  directory and file, `pragma foreign_keys = on`, apply the migrations the file has not had
  (each in a transaction; `PRAGMA user_version` is the schema version; a database from a newer
  nch is refused), find the user.  New tables = new entries in `db/migrations.nim`
  (`allMigrations`); never edit a released one.  SpatiaLite is **not** loaded yet (nothing is
  spatial); that comes with the `route` migration.
* **Schema (migration 1):** `user(id, name)`; `file(id, user_id, name, sha256, imported_at;
  unique user+sha256)`; `activity(id, user_id, file_id, session, start_t, end_t, utc_offset_s,
  sport, sub_sport, elapsed_s, timer_s, distance_m, calories; unique file+session)`;
  `coords(activity_id, t, lon, lat, alt; primary key (activity_id, t)) WITHOUT ROWID`.
  Times are Unix seconds UTC, lon/lat degrees, alt metres.
* **Import rules** (`fit/activity.nim`, pure): one activity per FIT session; a file with no
  `session` message is refused (monitoring, settings, workout and weight files are not
  activities); times below 0x10000000 FIT seconds (before 1998-07-03) are not calendar times
  (FIT spec: seconds since the device was powered on, not UTC; shown as 1990 dates) - such
  records are dropped with a warning and a session that starts then refuses the file; a record goes to the last session starting at or before
  it; records sorted by time; several in one second keep the last (warning); no position, no
  coordinate; `utc_offset_s` = `local_timestamp - timestamp` from the `activity` message.
* **Per file, one transaction** (`db/importer.nim`); a failing file leaves nothing behind
  and the others carry on; the same content imported again by the same user is skipped
  ("already imported"; the hash is of the file's bytes).  A truncated or corrupt FIT file
  fails as a whole: repairing badly broken files is out of scope (use an online FIT fixer).  Warnings are grouped per file: one line per kind, with "and N more".
* Output: `imported  PATH  (1 activity, 2099 coordinates)` / `skipped   PATH  (already
  imported)` / `failed    PATH: reason`, then `N files: a imported, b skipped, c failed`;
  `-q` shows only failures and the summary; exit 1 if anything failed.
* New dependencies: `db_connector` (official; wraps libsqlite3, DbError becomes `StoreError`
  in `db/store.nim`) and `checksums` (sha2).  New error types: `StoreError`, `ImportError`.
* **Results on the 79 test files** (`nch --db X import ../choochoo/data/test/source`, 2.4 s,
  4.5 MB): 42 imported (74 activities, 106,599 coordinates), 3 skipped (copies in
  `python-fitparse-fix/`), 34 failed: 24 have no session (monitoring / settings / workouts /
  weight scales), 5 truncated or corrupt, 4 with device-clock times (1990; `antfs-dump.63` and
  `compressed-speed-distance`, each in two directories) and 1 repaired file with a corrupt
  second session.  Largest ride (24k records): 0.45 s.  First/last coordinates of a ride match
  `nch fit`; `pragma integrity_check` ok.
* Not yet: `nch user`, `route` (SpatiaLite) and anything that reads the data back, other
  channels (heart rate, cadence, power, distance, ...), laps, events (pauses), `--dry-run`,
  device-folder watching.  Old-clock files (1990 timestamps) could be accepted with a
  warning if you have such rides; for now they are refused.

### Step 2 as built: segments, and modules that own their SQL

* **Segments.** A segment is a stretch during which the timer ran (a timer `start` to the
  next stop).  Found in the real files: the 42-minute test ride has 20 start/stop pairs and
  no records at all while paused; the time between segments (412 s) equals elapsed minus
  timer time; most pauses are auto-pause (712 `auto` vs 102 `manual` triggers); files have
  from 1 to ~100 segments; 13 of 43 have a repeated stop, one ends while running, one has
  no timer events.  Table `segment(activity_id, n, start_t, end_t)`, `WITHOUT ROWID`,
  closed intervals on the activity's time axis, disjoint, in time order.  **Samples do not
  refer to segments**: `coords` (and every later channel table) stay keyed
  `(activity_id, t)`, so a channel module never needs to know about segments and segments
  can be recomputed without touching samples; "the coords of segment k" is a primary-key
  range scan.  (Alternative not taken: a `segment_id` on `coords`.)
* **Derivation** (`activity/extract.nim`, `segmentsOf`): per session, from its `event`
  messages with `event = timer`: a start while stopped opens a segment, a stop (`stop`,
  `stop_all`, ...) while running closes it; a start while running and a stop while stopped
  are ignored (normal, no warning); a first event that is a stop means running since the
  session began; still running at the end closes at the session end; no timer events is one
  segment for the whole session; clipped to the session; segments that touch or overlap
  (stop and start in the same second) are merged.  **Every coordinate lies in exactly one
  segment** (tested on every importable test file): a coordinate outside all of them extends
  the nearest and warns (`wkOutsideSegment`).  This happens with older devices that write a
  record a second before the timer-start event (Edge 500: ~45 per file, harmless).
* **Laps are a different partition,** set by the user or the device and ignoring pauses (the
  920xt ride has 3 laps and 15 timer starts).  Not nested in segments; a later `lap` table of
  intervals with the same shape.
* **Why segments matter:** a route through all points joins the two sides of every pause with
  a straight line; moving time is the sum of the segments; and GPX's `<trkseg>` is exactly a
  segment, so the first exporter writes one per segment.
* **Modules own their SQL** (see "Code layout" for the mechanism): the schema is the
  `fragment`s of the database (`db/001-schema.sql`), then those listed in `modules.nim`
  (`activity/sql/001-tables.sql`, `002-segment.sql`).  Replaces `PRAGMA user_version` and
  `db/migrations.nim`.  A database made by step 1 (user_version 1) is recognised, marked as
  having `db/001-user.sql` and `activity/001-tables.sql` (the `legacy` field of a fragment),
  and gets the new `segment` table; **activities it already holds have no segment rows**
  (their files count as already imported), so delete and re-import them if they matter.
* Moved with `git mv`: `fit/activity.nim` -> `activity/extract.nim`, `db/importer.nim` ->
  `activity/importer.nim`, `commands/importfit.nim` -> `activity/command.nim`.  `Globals`
  now carries `fragments` (filled in `nch.nim` from `modules.allFragments`); commands call
  `openStore(g)`.
* Output: `imported  PATH  (1 activity, 20 segments, 2099 coordinates)`.
* **Results on the 79 test files** (2 s): the same 42 imported / 3 skipped / 34 failed; 74
  activities, 435 segments, 106,599 coordinates; no coordinate outside or in two segments, no
  overlapping segments, every activity has segments, `integrity_check` ok.
* **AGENTS.md display layers (recorded, not built):** (1) a command's output is data or files
  in a suitable format for third parties (SVG, GPX, GeoJSON, ...), written to a standard
  directory that also serves as a cache (file names derived from the command invocation, to
  see when a cached result can be reused); (2) later a simple local web server that reads
  the URL after `localhost` as an nch command and shows its result (possibly via a cached
  intermediate html file).  What it asks of the code now is what `fit` and `import` already
  do: computing the result is separate from printing it (`renderInto`, `importPaths`).  The
  output directory convention is settled with the first exporter.
* **Import extension point (not built):** when the first channel module arrives (heart
  rate), the importer gets a list of steps that modules register in `modules.nim`, each
  writing its rows for an activity; designed with that second module.

### Step 3 as built: fast re-imports, a live display, a log

* **Fast path.** Table `seen_file(user_id, path, size, mtime, file_id, failure, message)`
  (`activity/sql/003-seen.sql`), one row per path looked at: absolute, normalised, symlinks not
  resolved.  A file whose path, size **and** mtime match is skipped without being read (path
  alone would miss a file saved over under the same name, e.g. repaired by an online fixer).
  A matching known failure is also skipped and reported as "known"; it does not make the run
  exit 1 (only a failure *in this run* does).  `--slow` ignores the table: it reads and hashes
  everything, retries the failures and refreshes the rows.  A moved or copied file is not in
  the table, so it is hashed, found in `file`, counted as skipped and recorded, so the next
  run is fast.  Rows are written in batches of 200; imports stay one transaction per file.
  The embedded profile is loaded only when a file needs decoding.
* **Accepted limits.** A file rewritten within the same second at the same size is missed
  until `--slow`.  A database from before this step has no rows: the first run is slow once
  and fills the table.  Rows for deleted files stay.
* **Measured** (3,000 files, 381 MB): re-import with nothing new 2.6 s -> 0.02-0.03 s; one
  new ride among them 0.08 s; `--slow` ~2.5 s (SHA-256 runs at ~175 MB/s).
* **Events, not prints.** The importer (`importPaths`) emits `ImportEvent`s (start, file
  start, file done, finish) and prints nothing; a sink is `proc(ev) {.raises: [].}` and
  `fanOut` calls several.  `ImportError` carries a `kind`, so failures are counted by kind
  (`no activity`, `bad time`, `bad format`, `unreadable`, `not found`, `database`) without
  parsing messages.  The plain sink's text is a pure function (`plainLines`), and tests collect
  it with `importReport`.
* **Streams.** stdout carries results and the summary line; stderr carries the live region,
  failures, warnings and notes.
* **Live display** (`ui/`, usable by any command): the command renders its state to styled
  lines (any number); `ui/live` redraws them in place (it can also print permanent lines
  above, unused by import).  Throttled in the driver, not the file reader: first frame after
  150 ms, then at most 10 per second by a monotonic clock, one write per frame.  **The last
  frame is always drawn and left on screen** (so even a very short run shows the final,
  coloured counts), followed by a `done: ...` line on stdout and, on stderr, a `more: grep
  ...` hint (see "Words").  Nothing is printed per file on screen: failures are counted by
  kind and described in the log.  Height capped at terminal height - 1, lines cut to the width by visible width,
  cursor hidden while drawing and restored on exit and on Ctrl-C.  Only when stderr is a
  terminal, `TERM` is not `dumb` and not `-q`; colours only if `NO_COLOR` is unset; otherwise
  the plain lines.  Checked under a pseudo-terminal (frame counts, cursor handling, `NO_COLOR`,
  `TERM=dumb`, a 40-column terminal).  **How it looks to a person has not been checked.**
* **Words** (same on screen, in the log and in hints; "warning" is not used for files): a file
  is `imported`; a `duplicate` (the same content was imported before: found by SHA-256, and the
  log and plain output say which file); `unchanged` (path, size and time as last time: not read);
  a `known failure` (failed before, unchanged); `failed`; and an **advisory** is something
  noticed in a file that was imported anyway (duplicate seconds, a coordinate outside the
  segments, trailing bytes...), counted one by one, not by file.  Counts that are zero are left
  out except imported and failed.  Every log line's text starts with one of `start imported
  duplicate failed advisory note done`, so `grep -w advisory` finds one kind.  After a run, if
  anything failed or was a duplicate or an advisory, stderr gets `more: nch log import failed
  duplicate advisory --last` naming only what happened (and nothing without a log); a test
  checks the hint is a command line `nch log` accepts.  (See Task 4 for `nch log`.)
* **Log file.** `$NCH_LOG`, else `$XDG_STATE_HOME/nch/nch.log` (a relative value is ignored),
  else `~/.local/state/nch/nch.log`; `NCH_LOG=` (empty) switches it off.  One line per event:
  `2026-11-02T23:27:00Z INFO  import    duplicate  PATH  same content as OTHER` (UTC; INFO /
  WARN / ERROR; the levels are not mentioned anywhere a user is told what to do).  `nch` logs
  each `fit`/`import` command's arguments and exit status.  `import` logs the start, each file
  imported, each duplicate (with the path it duplicates), each failure, **every** advisory in
  full (the screen groups them) and the totals; unchanged files and known failures are not
  logged one by one (a re-import of thousands would fill it), only counted in the `done` line.
  `-q` affects the screen only.
  Rotation when opened: over 5 MB, `nch.log` -> `.1` -> `.2` -> `.3`, the oldest deleted.
  Appended in block-buffered mode, flushed on WARN/ERROR and at the end.  A log that cannot be
  opened is disabled with one warning, and the work carries on.  Two `nch` processes at once
  append whole lines safely; a rotation race could lose a few.  No `std/logging`: its rolling
  logger rotates by line count, never deletes old files, and `log` is declared to raise
  anything, against `raises: []`.  `Globals.log` is nil (disabled) unless `nch` opened it, so
  tests never touch the real log.
* **Output conventions that follow:** library code computes and the command prints; progress
  and logging go through events and sinks.

### Routes, `select` and the schema revision (as built; `select` is now `nch list`, see Task 5)

* **SQL file naming:** a module's first file is `NNN-schema.sql` (`db/`, `importer/`,
  `selection/`); a change after release is `NNN-<what changed>.sql`.
* **`activity` has no `user_id`:** the user is the file's (`file.user_id`).  `activity.session`
  is the FIT *session* number: a FIT file has one "activity" message with one or more "session"
  messages, each a stretch of one sport (a triathlon has three); our `activity` is a FIT
  session, hence the clash of words.
* **SpatiaLite is loaded by every connection** (`openStore`: `load_extension`, then
  `pragma trusted_schema = 1`).  Without that pragma SQLite refuses to run the triggers
  SpatiaLite attaches to geometry columns ("unsafe use of GeometryConstraints()"): since 3.31 a
  database's triggers and views are untrusted by default, because a hostile file could use
  them to run functions with side effects.  Safe here because the schema is ours; the
  extension is switched off again straight after loading.  Costs ~20 ms per run (a no-op
  re-import of 3,000 files is 0.05 s).  `db/001-schema.sql` calls `InitSpatialMetadata(0,
  'WGS84')` (0: already in a transaction; only SRID 4326 loaded).
* **`route`** (`importer/001-schema.sql`): one `MULTILINESTRING` (XY, SRID 4326) per activity,
  a part per segment, spatial index `idx_route_geom`, written by the importer in the activity's
  transaction from the same coordinates (so it cannot disagree with them; a lazy route was
  rejected: every consumer would have to remember to build it, a read command would write, and
  building it costs microseconds).  Parts of fewer than two points are left out; an activity
  with no part has no row.  7 decimals (~1 cm).  No M values (SpatiaLite's sub-line functions
  lose them).  An ordinary table, since SpatiaLite cannot put geometry on `WITHOUT ROWID`.
  Distances: `ST_Distance(geom, MakePoint(lon, lat, 4326), 1)` is in metres (ellipsoid).
* **`nch select`** (`select/`): replaces the current user's rows in `selection(user_id,
  activity_id)` (which may point at other users' activities; `on delete cascade` both ways).
  No arguments shows it (`--all` selects everything).  `--users A B C` (default: the current
  user), `--from` / `--to` (local time zone, so `TZ` counts; a `--to` date means the whole day,
  a `--to` minute the whole minute; compared with the activity's start), `--near LAT,LON` or
  `--near latest` (centre of the box around the latest activity of the users) with `--radius
  KM` (default 100; `--radius` alone means `--near latest`), "passes within": a bounding-box probe of the spatial index, then the exact
  distance.  `--newest N` / `--oldest N` (`--latest` = `--newest 1`) keep N of the activities
  that meet the other criteria, by start time.  Not handled: circles across the antimeridian
  (the box widens to all longitudes, so the result is still right, only slower).

### Ideas, and what became of them (checked 2026-11-04)

Built:

* Read the data back: `nch list` (the table, `-v`, `--calendar`, the selection); no separate `nch activities`.
* Channel modules: heart rate (`heartrate/`, through the importer's step list).
* `nch log`: the log, coloured like the screen, filtered by word, `--last`, `-n`.
* Maps: `nch heatmap` (GeoJSON and a Leaflet page), with the web viewer.
* Training load: `nch model`, `nch user --edit NAME --fthr`, `nch ff` (fitness and fatigue).

Still open, roughly in the order they would help:

1. **Named places** (high priority): `nch place add home LAT LON`, then `list --near home`; later perhaps
   looked up by name over HTTPS (OpenStreetMap's Nominatim: needs OpenSSL, a polite user-agent and at
   most one request a second; cache the answer in the database).
2. **`nch model`**: `--edit NAME` and `--remove NAME`, in the pattern of `nch user` (the target after
   the command, never a guess).
3. **More channels**: cadence, power, distance as `(activity_id, t)` tables, then laps and events, each a
   module with its own `sql/` and an `ImportStep`.
4. **More exporters**: GPX (a `<trkseg>` per segment) and the like, for external mapping and plotting
   services (preference: do not plot locally; generate input files).
5. **`nch ff`**: a fitness-minus-fatigue column; FTHR and models per sport.
6. **`nch log`**: a filter by level (INFO / WARN / ERROR).
7. **Look**: a light and a dark theme.

### Schema direction (agreed in discussion; built piecemeal, one `nch` command at a time)

* Approach for now: read an activity from a FIT file into the database; everything else
  (laps, other channels, processing) is added with the command that needs it, each as a
  new migration.
* **Everything per-sample is its own table, keyed `(activity_id, t)`**, `WITHOUT ROWID`
  (measured: 38.9 MB vs 57.5 MB per 1M rows with a separate index, ~32% smaller; a later
  conversion either way is a table rebuild, 0.7 s per 1M rows).  The first is
  `coords(activity_id, t, lon, lat, alt)`; later `heart_rate`, `cadence`, `power`,
  `distance`, ... in the same shape.  Position is just another channel (indoor and gym
  activities have none).  Always-NULL columns cost ~1 byte each in SQLite, so wide tables
  would also have been fine; this is for consistency.
* Tables for the first step: `user` (very lightweight - two people sharing a computer;
  a default user is created at bootstrap, `--user` later), `file` (name, sha256 UNIQUE,
  imported_at), `activity` (one row per FIT *session*: user_id, file_id, start_utc, sport,
  sub_sport, timer/elapsed time, distance, ...; a file can hold several sessions), `coords`.
* `route` (the whole path as one `LINESTRINGZM`, M = t, with a spatial index) is a **separate
  ordinary table** (`activity_id` UNIQUE): SpatiaLite refuses geometry columns on
  `WITHOUT ROWID` tables.  It is derived from `coords`, added by a later migration when a
  command needs it (maps, "near here"), and built at import from then on.
* Time as Unix seconds UTC (local offset kept on `activity`); coordinates as degrees,
  SRID 4326.  Two records in the same second: keep the last, record a warning.
* Import is one transaction per file and repeatable (same file hash = no-op); each FIT
  record goes to the session whose time range contains it.
* **Bootstrap:** one function (`openDb`) that every database command calls: create the file
  if missing, load `mod_spatialite`, apply pending migrations (tracked with
  `PRAGMA user_version`; SQL kept in code), ensure the default user exists.
* Data: test rides vary a lot (`personal/2018-08-27-rec.fit` has only position, distance,
  speed and heart rate; `python-fitparse/Edge810-Vector...` adds power, temperature and
  cadence; some records drop fields).  Unknown / device-specific messages and fields are
  not stored yet.
* Names so far: `coords` (not `position`: it has time), `route`.

## Task 1: translate the choochoo FIT parser to nim

Source: `../choochoo/py/ch2/fit/` (`profile/*`, `format/{read,tokens,records}.py`).
Profile: `../choochoo/data/sdk/Profile.xlsx` (keep this version for now - eases
validation against choochoo; update to current SDK later).

### Decisions

* Read `Profile.xlsx` directly in nim, at runtime, so users can supply their own
  profile transparently.  No C libraries.
* Default profile embedded in the binary (`staticRead`); `--profile PATH` to override.
* Cache parsed profile (keyed by hash of xlsx bytes) only if parsing proves slow.
* Std lib preferred; stable nimble packages ok (`zippy` is the key dependency).
* Wrap the xlsx library behind a small adapter ("rows of cell values for sheet X")
  so it can be replaced by our own zippy + `std/parsexml` reader if needed.
* Out of scope for now: fix/repair (`fix.py`, `repair_*`), output formats,
  garmin download.

### Update: own xlsx reader (replaced `xl`)

`xl` was only ever meant as a stopgap (HEAD-only dependency, loads from a path only so
the embedded profile needed a temp file).  `src/nimchoo/xlsx.nim` now reads xlsx from
memory: it parses the zip central directory itself (zippy's zip reader is path-only),
inflates entries with zippy, and reads the workbook / relationships / shared strings /
sheet xml with `std/parsexml`.  Handles namespace prefixes (the profile uses `x:`), a
BOM, rich-text shared strings, inline strings and entities.  Identical cells to `xl`
on both profile sheets (13,225 non-empty cells), ~17 ms; `xl` is no longer a
dependency (only zippy).  Tests use hand-made stored-zip xlsx files for the edge
cases.  `xlsxrows.nim` is now a thin layer over it; `loadProfileFromBytes` loads the
embedded profile without a temp file.

### Step 1 result (historical: how `xl` was chosen)

* nimble `xlsx` 0.4.8 does NOT compile on nim 2.2.12 (C codegen error in
  `parseOverride`); it also extracts to a temp dir.  Rejected.
* nimble `xl` (khchen/xl, HEAD, needs only zippy) works.  Use
  `load(path)` then `wb.cells(sheetName)` (fast, readonly iterator).
  Install into a local dir: `nimble --nimbleDir:DIR install -y xl`, compile with `--path`.
* Quirks: `rc` is 0-based (row, col); all values are strings (numbers too); empty
  cells come back as "" (and may be skipped, so build rows sparsely, keyed by col).
  Cells arrive in row order.
* Checked: `farmers_walk` -> value "1"; `Types` 3421 rows, `Messages` 1327 rows;
  dynamic/composite rows look as described in the notes below (components,
  ref_name/ref_value as comma lists).  Not yet checked: subfield rows of
  `session.total_cycles` specifically (do in step 3 tests).
* Timing: load + both sheets = ~38 ms (release).  No cache needed.
* Messages columns (0-based): 0 msg_name, 1 field_no, 2 field_name, 3 type, 4 array,
  5 components, 6 scale, 7 offset, 8 units, 9 bits, 10 accumulate, 11 ref_name,
  12 ref_value.  Types: 0 type_name, 1 base_type, 2 value_name, 3 value, 4 comment.

### Steps

1. [x] Experiment (in /tmp): read `Profile.xlsx` with nimble `xlsx` (fallback `xl`,
       then own reader).  Check known values (`carry_exercise_name.farmers_walk = 1`,
       `session.total_cycles` subfields) and time it.
2. [x] Project setup: nimble package, layout, test framework.
       `nimchoo.nimble` (deps: xl, zippy), `src/nimchoo.nim` (entry), modules in
       `src/nimchoo/` (first: `xlsxrows.nim`, the xlsx adapter), tests in `tests/`
       (`std/unittest`; one `test_*.nim` per module, imported by `tests/all.nim`).
       `nimble setup` once (generates `nimble.paths`, gitignored), then `nimble test`
       / `nimble build`.  Tests run from the project root (profile path is relative).
3. [x] Profile model and loader: `src/nimchoo/profile.nim` (plain-data `Profile`:
       `FitType` / `Field` / `Message` object variants, refer to each other by name;
       `loadTypes`, `loadMessages`, `loadProfile(path)`).  Tests in
       `tests/test_profile.nim`.  Loads 183 types, 87 messages, 1166 fields.
       Deferred: embedded default profile (`staticRead`) - `xl` only loads from a
       path, so needs a temp file or own reader; do when the CLI needs it.
       Notes: composite rows hold per-component comma lists (may contain newlines) in
       scale/units/etc, so the field's own scale/units are not parsed for them; dynamic
       choices keep sheet order (first match wins) with ref values resolved to numbers
       at load time; subfields are ordinary fields in `Message.fields` (number = none).
4. [x] Low-level binary: `src/nimchoo/binary.nim` (CRC, base type sizes/bad
       markers/decoding in both endians, strings, FIT time + `expandTimestamp16`,
       `FileHeader`/`readHeader`/`problems`).  Tests in `tests/test_binary.nim`.
       Conventions: `Option` for legitimately absent values (bad values, unknown base
       type byte); `FitError` only when we cannot continue; diagnostics returned
       (`problems`, `backwards` flag) rather than logged.  Behaviour follows choochoo
       (all-bad arrays -> none; isolated bad elements in arrays stay raw, as the SDK
       CSV does - revisit if it matters).  Timestamps are FIT seconds (int64);
       `fitToUnix` / `fitToTime` convert.  `crc16` over a whole valid file is 0.
       Scan of the 76 test .fit files: 67 clean; 9 report problems - 7 in
       `python-fitparse/` (some deliberately broken) and 2 in `other/` whose header
       data size is 0 (2018-02-24-10-04-10, 2018-04-15-09-18-20).  Step 5 should
       decide how to treat those (tokenise to end of file?).
5. [x] Tokenizer: `src/nimchoo/tokens.nim` (`Tokenizer`, `Token`, `Definition`;
       `initTokenizer(data, ts16)`, `next`, `tokens` iterator).  Tests in
       `tests/test_tokens.nim` (hand-built files + all sdk/personal files).
       * Tokens are small values: byte range + index into `Tokenizer.defs` (every
         definition seen; local type -> def via private `active` table).  Needs only a
         `HashSet` of timestamp_16 (message, field) pairs from the profile
         (`timestamp16Fields`); field 253 is the timestamp in any message.
         Developer field *definitions* (msg 206) are step 6; sizes come from the
         definition so tokenizing doesn't need them.
       * Uses header `dataSize` when it fits (else falls back to end of file - 2, with a
         warning), and handles chained FIT files (a second ".FIT" header after the CRC;
         definitions reset, timestamp kept).
       * Raises `FitError` (with offset) for: data with no definition, truncated
         definition/data message, compressed timestamp before any timestamp.  Tokens
         before the error have already been yielded.  Other oddities go in `warnings`.
       * Note: absolute timestamps in real files are not monotonic (sdk
         MonitoringFile: monitoring_info is stamped 61h before the preceding
         device_info), so no monotonic check.
       Scan of all 76 test files: 72 tokenize fully, 4 raise: python-fitparse
       `activity-settings-nodata` (truncated definition), `activity-unexpected-eof`
       (truncated data), and `other/2018-02-24-10-04-10`, `other/2018-04-15-09-18-20`
       (header dataSize 0 and cut off mid-record, no CRC) - all genuinely truncated
       (what fix/repair was for).  Chained-file handling reads `activity-activity-filecrc`
       and `python-fitparse/event_timestamp` as two files.  Warnings only in
       python-fitparse*/ and other/ files (`other/38014592427` has 17 timestamp_16
       small backwards jumps, as in choochoo issue 5;
       `python-fitparse-fix/event_timestamp` has 256 warnings from junk bytes inside
       the data).
       Decision: a truncated final record stays an error for now (could become a warning
       that stops tokenizing, no checksum token, if the truncated files turn out useful).
6. [x] Message decoding: `src/nimchoo/decode.nim` (`Reader` + `records` iterator;
       `Decoder.decode` for single tokens; `Record`, `FieldValue`, `field`,
       `valueName`).  Tests in `tests/test_decode.nim` (hand-built files, first
       records of sdk Activity/DeveloperData vs the SDK CSVs, all sdk/personal files
       decode with no warnings), plus a profile test that no dynamic field refers to
       another dynamic field.  Shared test builder in `tests/fitbuilder.nim`.
       All 76 test files: 166,689 records in ~0.65s (release); the 4 truncated files
       raise FitError from the tokenizer as in step 5; no decoder warnings.
       Design (differences from choochoo are deliberate - check them in step 7):
       * Values stay numeric (`FieldValue.ints/floats/strings` + profile `typeName`;
         `valueName` maps enums to names).  Bad fields are omitted.  Unknown fields /
         messages are kept with empty names.
       * The definition's base type drives binary decoding (choochoo used the profile
         type with the definition's count).  Enums never scaled; scale 1/offset 0 stays
         int; otherwise float `v/scale - offset`; isolated bad array elements unscaled.
       * Composites expand into their components, decoded as the target field; the
         composite itself is NOT emitted (the SDK CSV does emit e.g. `speed` next to
         `enhanced_speed`).  Outermost component scale/offset wins.  Components are bit
         ranges of the whole field, any size (byte arrays > 8 bytes work); components
         that do not fit are ignored (profile lists 10 x 12 bits for the 12-byte
         `hr.event_timestamp_12`; choochoo emitted zeros).
       * Dynamic fields: first matching choice, trying referenced fields in first-seen
         order.  Components can target dynamic fields (event.data16 -> data).  Decoded in
         three passes (plain, composite, dynamic) instead of choochoo's dependency sort;
         output keeps definition order.
       * Accumulators keyed by (message number, field name) (choochoo: name only), SDK
         rollover arithmetic; reset for chained files.
       * Developer fields registered from field_description records (also scale/offset,
         which choochoo ignored); undescribed ones are skipped with a warning.
       * 19 profile fields have non-integer scales (0.7111111 on *_power_phase,
         10430.38 on aviation_attitude.*).  Choochoo parsed scales as ints and silently
         used 1; we use the real values.
       * Duplicate names (eg altitude/enhanced_altitude both present) are separate
         entries; `field` returns the first (choochoo concatenated them).
7. [x] Validation: `nch fit` + comparison against the SDK CSVs.
       * Structure (decision): a single `nch` command; `src/nch.nim` is a thin
         dispatcher, each subcommand is a module under `src/nimchoo/commands/` with
         `run(args): int` (global options such as database connections are to be
         parsed in `nch.nim` before the command name).  Library modules stay in
         `src/nimchoo/`.
       * `nch fit [--csv] [--profile PATH] FILE`: readable dump (enumerations by name,
         times as ISO UTC, developer fields as `dev.name`) or SDK-format CSV
         including definition rows.  Warnings/errors go to stderr; output before an
         error is kept.  Default profile is embedded (`data/Profile.xlsx` copy,
         `staticRead`, loaded from memory).
       * `decode.nim` gained `events` (definitions + records, with developer field
         names as described so far), `Record.local`; `csvout.nim` writes the rows.
       * Harness: `tests/csvcompare.nim` (choochoo's CSVEqualContext rules: row by
         row, first three cells equal, per-field value/units, `unknown` skipped,
         `.0`/bool fixes, numbers as floats, header/checksum rows dropped, SDK-only
         composite fields skipped, `Activity.fit` ignores `timer_trigger`),
         `tests/test_sdkcsv.nim` (one test per file),
         `nimble csvreport` (differences grouped by message/field/kind, for triage).
       * Scope (decision): the comparison covers `sdk/` and `personal/` (26 files),
         whose CSVs match the SDK version of Profile.xlsx; all 26 match exactly.
         The CSVs in `python-fitparse/` and `other/` (21) are from an older SDK /
         profile and are no longer compared (the other 50 files just have to decode
         without warnings).  They differed only in: cycling `total_cycles` vs our
         `total_strokes`, `session.num_lengths` unknown to their profile, distance
         rounded to 2dp, and one choochoo-made CSV.  Regenerating them with the SDK's
         FitCSVTool (`../choochoo/dev/build-csv.sh`; no Java/SDK on this VM) would
         allow comparing all 76 files.
       * `timestamp_16` fields stay raw (as the SDK prints them); `Record.timestamp`
         has the expanded time.
       * Duplicate names (decision): one entry per name per record.  `FieldValue.bits`
         is the width of the source it was decoded from; the widest source wins (most
         precise; eg `data` 32 bits over `data16` 16 bits, `enhanced_altitude` over
         the value derived from `altitude`), the first on a tie; invalid values are
         dropped first, so a valid narrow value survives an invalid wide one.  Several
         values for one name from the *same* composite (eg the eight event_timestamps
         of `hr.event_timestamp_12`) are concatenated into one array.  The harness
         accepts the SDK's `x|x` (it merges the two sources) for our `x`.
       * Known and accepted differences from choochoo: composite fields themselves
         are not emitted; the 19 fractional scales use their real values; accumulators
         are per (message, field).  None of these showed up as a mismatch against the
         SDK output.

### Notes on the profile spreadsheet

* `Types` sheet (type_name, base_type, value_name, value, comment): a row with
  type_name starts a type; following rows are name -> value pairs.  Capitalised
  names are section headings (skipped).  Hard-coded: string, enum, byte, bool,
  [su]intN[z] / floatN (inferred from name), and overrides date_time,
  local_date_time, timestamp_16.
* `Messages` sheet (msg_name, field_no, field_name, field_type, array, components,
  scale, offset, units, bits, accumulate, ref_name, ref_value, ...): a row with
  msg_name starts a message (number from `mesg_num` type); following rows are
  fields.  Composite if `components` set (comma-separated parallel lists, each
  component delegates to a named field in the same message).  Dynamic if followed
  by rows with field_name but no field_no (subfields selected by ref_name/ref_value).

### Import "chunking" (numbers update, pause, update...)
Cause (full `~/fit`, `-j 4`): the writer stopped for SQLite's own WAL checkpoint every 80 MB (longest
commit 352 ms), and the window of `4n+8` files was too small for many tiny files behind a big one.
Fix: a second connection on its own thread (`db/checkpointer.nim`) does passive checkpoints once the
log passes 8 MB (the writer's autocheckpoint is off during an import); the window is bounded by
bytes (48 MB, 256 files) not file count.  Result: longest commit 352 -> 65 ms, longest order wait
44 ms; total time unchanged (22.6 s: the writer is the limit).

## Monitor files in `nch import` (2026-11-04)

A file that has no session and whose `file_id` type is not `activity` (monitoring_a/b, and types the profile
lacks, like Garmin's 44) is a **monitor** file: counted on its own (`11709 monitor`, grey in the live display),
not a failure, nothing printed per file, not logged one by one (the `done` line has the count), remembered in
`seen_file` as kind `monitor` so a re-run skips it, and the exit status ignores it.  Files that do not say what
they are (no `file_id`, or type `activity`) and have no session are still `no activity` failures.  Rows from
before are labelled `no activity` until a `--slow` run reads them again.  `nch user --create` is now `--add`.

## `nch empty` and `nch user --remove` (2026-11-04)

`nch destroy` is gone.  `nch [--user NAME] empty -f` deletes all the data of a user (the default user without
`--user`): their files, activities, selection and everything under them; the user and their FTHR stay.
`nch empty --all -f` deletes the database file (every user), and cannot be combined with `--user`.
`nch --user NAME user --remove -f` deletes the user and everything they have (acts on the current user, like
`--rename`); if it was the default another user becomes it.  Both need `-f` and count down 5 s on a terminal.
The code is `user/wipe.nim`; `userTables` lists the tables that `empty` clears, and a test fails if a new table
with a `user_id` is left out of it.  Two schema comments (`importer/001-schema.sql`, `places/001-schema.sql`)
still say `destroy`: they are not edited because a fragment's checksum covers its comments.

## Management commands name their target (2026-11-04)

`nch --user NAME` is for the commands that work on a user's data (list, import, ff, heatmap).  The management
commands take their target after the command and never guess: `nch user --add NAME`, `--edit NAME` (with
`--fthr`, `--clear-fthr`, `--rename`, `--default`), `--remove NAME -f`; `nch empty --user NAME -f` (the data,
the user stays), `empty --all -f` (the database file), `empty --cache` (the generated files in `user/` of the
cache; needs no `-f`: they are made again).  `--user` before either command is an error that says where it
goes.  `model` should follow the same pattern when it gets `--remove` and `--edit`.

## The leak in `bundle/unpack.nim` (fixed 2026-11-04)

`resolve` made its result from the program's copy at the top and then `return`ed a different value on
most paths; the hash string (64 characters, 73 bytes with Nim's header) of the first value was never freed,
once for each time a database was opened (found by AddressSanitizer: 59 leaks in the store tests, 0 now).
`resolve` now keeps the program's copy in a separate variable and only ever returns a value.  Lesson: in
`{.gcsafe.}` procs with many early returns, do not fill in `result` first and then return something else.

## Task 12: altitude and climb detection (planned 2026-11-04, from reading choochoo)

### What choochoo does (py/ch2/data/climb.py, data/elevation.py, pipeline/calculate/{elevation,climb}.py, srtm/)

* **Elevation per point.**  Three sources: the device's barometric altitude; an SRTM1 terrain model (30 m
  tiles `N45W123.hgt`, bilinear interpolation, tiles downloaded by hand from NASA/USGS: a login is needed
  and automating it failed); the raw GPS altitude.  With SRTM the elevation is the terrain smoothed along
  the route by a smoothing spline (scipy `UnivariateSpline`, `s = n * 3`), and the gradient is its
  derivative (median of 5).  With a barometer (special-cased for the Edge 130) the altitude is used and
  shifted by the difference of the medians from SRTM; if the SD of the difference is over 10 m the SRTM
  data replace it.  GPS-only altitude is the last resort.
* **Climb detection** (`find_climbs`), on distance and elevation:
  1. resample to even steps of distance (the median step);
  2. score of a candidate (start, end) = `gain / (distance_m ** phi)` (phi 0.7 in the code, 0.6 in the
     docs: 0 is pure gain, 1 is pure gradient); a candidate needs gain >= `min_elevation` (80 m) and
     gradient >= `min_gradient` (3 %);
  3. greedy: take the best candidate in the data (O(n^2); for long rides first search every 10th point,
     then refine around the hit), then recurse on the part before and the part after;
  4. a found climb is checked for a **reversal**: if the biggest descent inside it exceeds `max_reversal`
     (10 %) of the gain it is split either side of the descent and each part searched again; climbs
     steeper than `max_gradient` (40 %) are dropped as errors;
  5. a climb is its end time, gain, distance, duration, gradient, and a category from the gain
     (80 m: 4, 160: 3, 320: 2, 640: 1, 800: HC).
* **Sectors** (later addition): climbs are made global.  A climb found on one ride is a `SectorClimb` with
  its route; a climb on a later ride that mostly overlaps an earlier one (under half of its length is
  outside the other's hull, both ways) is dropped as the same climb, so "my climbs" are a catalogue and
  each ride gets a journal row per climb it covers (time, power...).  This needs PostGIS functions.

### What nimchoo has

`coords.alt` (metres, `enhanced_altitude` else `altitude`, nullable), `lon`, `lat`, `t`; the activity's total
distance; no per-point distance, no smoothing, no terrain model.  In the 300-file sample 150 of 167 activities
(90 %) and 83 % of the points have an altitude, ranging 37 to 2444 m.  SpatiaLite has the spatial functions the
sector step needs.  No SRTM tiles are on this computer.

### Decisions so far (author, 2026-11-04)

* Start with the device's altitude (the early data from a low-spec watch may lack it: those activities simply
  have no climbs); a terrain model comes later (Copernicus GLO-30, see step 8).
* Climbs **persist** and form a **catalogue** used to compare times across rides; this is the start of
  "segment time management", so the catalogue is general (a climb is one kind of sector).
* Detection does **not** cross a timer pause: a climb lies inside one `segment` (timer stretch), because the
  time over it must be continuous.

### How choochoo matches a ride to a stored climb (data/sector.py), which we copy

A sector has a route, a **hull** (the route buffered by 25 m with flat ends) and **gates**: a start line and a
finish line, 25 m each side, across the route at its ends.  A ride matches if it passes through the hull; its
start and finish times are where it crosses the gates (the position along the ride is found, and the time
interpolated); of the possible pairs of crossings the shortest is taken, and it counts only if the ground
distance between them is within 5 % of the sector's length (so a shortcut or a detour does not match, nor a
ride the other way).  A new climb found on a ride is dropped if an older sector already covers it: less than
half of its length lies outside the older one's hull and the other way round (`DISTINCT_CLIMB = 0.5`).  When
a sector is added, the earlier rides near it are matched against it as well.

### Steps (each a commit; the pure parts first, with tests on made-up profiles and routes)

1. **A clean profile** (`climbs/profile.nim`, pure): for one timer segment, the cumulative distance along
   the coordinates (haversine; no per-point distance is stored), resampled to even steps of distance, the
   altitude despiked and smoothed (there is no scipy: a median, then a moving average or a small cubic
   smoothing spline), the gradient.  Tested with synthetic ramps and noise.
2. **The detector** (`climbs/detect.nim`, pure): the score `gain / distance^phi`, the greedy recursion with
   the coarse-then-fine search, reversals, the gradient limits, categories; the parameters as an object with
   choochoo's defaults.  Tested on made-up profiles (one hill, two hills with a dip, a big dip splits a climb,
   a plateau, a short steep ramp ignored) and against the Python output on the `../choochoo` test rides, to
   settle phi (0.6 or 0.7) and the smoothing.
3. **Geometry and matching** (`climbs/match.nim`, pure): a local flat projection in metres, the hull test, the
   gates, crossing a gate between two consecutive points, the shortest start/finish pair within 5 % of the
   length, the time interpolated; and the overlap rule for new climbs.  Tested with straight and looping
   routes, a ride the wrong way, GPS offsets inside 25 m, laps over the same climb (each is an effort).
4. **Tables** (`climbs/001-schema.sql`, `ddl.nim`, registered in `modules`): `sector` (id, kind, route as
   geometry with a spatial index, length, gain, gradient, category, the activity it was found on, an optional
   name), `effort` (sector, activity, segment, start and finish time, elapsed seconds, start and finish
   distance and elevation; primary key by sector, activity and start), and a record of which activities were
   worked out with which parameters.  The name `segment` is taken by the timer stretches, so the catalogue's
   word is **sector**, as in choochoo.
5. **Working them out** (`climbs/work.nim`): like the impulses, done when asked for (`calculateMissing`
   pattern: activities not yet worked out, in time order, each against the catalogue so far, so the result
   does not depend on the order of import or the number of threads); new sectors are matched against the
   earlier rides near them.  `nch climbs --rebuild` throws the catalogue away and starts again (needed when
   the parameters change).
6. **`nch climbs`**: the climbs of the selected activities with their efforts and ranking ("3rd of 12 on
   this climb, best 8:41"); `--sectors` for the catalogue; `--csv`, and `--web` like the other commands.
7. **Show them**: an elevation profile with the climbs marked, and the sectors on the heat map, as input for
   external viewers (no local plotting).
8. **Better elevation** (only if the barometer data prove poor): see the note on Copernicus GLO-30 above.

### Settled (author, 2026-11-04)

* The work is **lazy and kept**: a command that needs climbs first brings the tables up to date (activities not yet
  worked out, in time order, each against the catalogue so far; a new sector is matched against the earlier rides
  near it), then answers from the tables.  Nothing is worked out at import.  (`ff` does the same with impulses.)
* **The parameters are constants**, those of the Python code: phi 0.7, minimum gain 80 m, minimum gradient 3 %,
  maximum gradient 40 %, maximum reversal 10 % of the gain, categories by gain (80 m: 4, 160: 3, 320: 2, 640: 1,
  800: HC), hull and gates 25 m, a match within 5 % of the sector's length, a repeat if under half of each
  climb lies outside the other's hull.  No options.  An algorithm version is stored with the record of what was
  worked out, so a change of the algorithm shows up.
* **A sector** is a stretch of road or track that can be ridden again (a climb, for now; later a stretch the
  author picks).  It is a **copy**: its own polyline (lon, lat, elevation; a spatial geometry with an index) and
  summary numbers (length, gain, gradient, category), and a plain note of the ride it was first found on
  (not a link), so it survives deleting or re-importing that ride.  Hull and gates are worked out when matching.
* **Sectors are shared** by all users of the database (people may compare and compete); **efforts are personal**
  (they belong to a ride, and go with it).  The catalogue is built from every user's rides in one global order of
  start time, so it does not depend on whose rides were worked out first.
* `nch empty --user NAME` leaves the sectors alone.  **`nch empty --sectors -f`** clears the catalogue, with
  every user's efforts and the record of what was worked out (so the next `nch climbs` starts again: this is the
  rebuild); it says how many sectors and efforts of how many users it deletes, and has the countdown.

### Still to settle

* The names (`sector`, `effort`) and whether `climbs` is the module (the rest is general).

### Steps 1 to 3 are built (2026-11-04): `climbs/{geo,profile,detect,match}.nim`, pure, 32 tests

* `geo.nim`: the flat projection (metres round a reference point), haversine, point-to-line distances, segment
  crossings, points along a line.
* `profile.nim`: distance from the positions (haversine), samples every **10 m** (fixed), altitude only where
  recorded (NaN otherwise; a gap between two altitudes is bridged, as pandas did), then a median of 5 and a
  mean of 5 (instead of the spline; a climb is 80 m or more so this is plenty).  A climb never crosses a stretch
  with no altitude (`findClimbs(profile)` works on each stretch).
* `detect.nim`: choochoo's detector as it is: score `gain / distance^0.7`, greedy recursion, coarse search every
  10th sample above 1000 samples then fine, reversals (10 %), gradient limits, categories.  Ends are brought in by
  a sample, as there.  3 ms for a 143 km ride.
* `match.nim`: gates 25 m, the shortest crossing pair within 5 % of the length, times interpolated; **laps are
  separate efforts** (choochoo kept one per ride); a hull with flat ends for the repeat rule (more than half of
  each inside the other's hull).
* Not compared with the Python output: numpy, pandas and scipy are not installed here (ask before installing);
  checked on made-up profiles with known answers and on real rides instead (a 4.8 % climb of 1.9 km, +93 m, and
  a 3.9 % one of 3.2 km, +124 m, in two of the author's rides).

### Settled: timer segments (author, 2026-11-04)

The 167 activities of the sample have **50 timer segments on average** (up to 327; a typical ride has a dozen or
more, the longest 20 to 60 minutes), because the device pauses the timer whenever the rider stops.  So climbs are
**detected on the whole route** (the profile is by distance and ignores pauses), and an effort is **ranked by its
total time**, gate to gate, stops included.  (Moving time and the seconds paused are not stored; they could be
added to `effort` later from the activity's segments.)  The earlier "a climb lies inside a timer segment" rule is
dropped.

### Step 4 is built (2026-11-04): `climbs/001-schema.sql`, `climbs/ddl.nim`, registered after `importer`

`sector` (id, kind, length_m, gain_m, gradient, category, found_at, route: XYZ linestring with a spatial index),
`effort` (sector_id, activity_id, start_t, finish_t, elapsed_s, start_m; primary key sector, activity, start_t),
`climbs_done` (activity_id, version).  Distances are metres in the database and kilometres on the screen.  No
altitude at the gates and no finish distance (dropped by the author).  Efforts go with their activity or their
sector; sectors refer to no ride.  Tested: the route and its index, the cascades, laps, the duplicate pass.

### Step 5 is built (2026-11-04): `climbs/work.nim`, `nch empty --sectors`

`ensureClimbs(store)` brings the tables up to date as planned (activities not in `climbs_done`, in start order, all
users; efforts on the sectors near the ride; new sectors from its climbs unless they repeat one; a new sector
matched against its own ride and the earlier rides near it; one transaction per activity; a method version).
`clearClimbs` and `nch empty --sectors -f` start again.  Real data: the 300-file sample (167 activities) takes
2.4 s (43 sectors, 220 efforts); the whole library (1,986 activities) takes 56 s once (161 sectors, 3,635 efforts:
117 of category 4, 30 of 3, 12 of 2, 1 HC), and a second pass 0 ms.  Reading coordinates was half the time, so the
rides read recently are kept (up to 3 million points); the profile shows `climbs: ...` phases.  Not yet:
`nch climbs` (step 6).

### Naming climbs (asked 2026-11-04): GeoNames, measured on Chile

What we carry: `cities5000`, about 70,000 populated places of 5,000 people or more (247 in Chile).  The full
GeoNames dump (`allCountries.zip`, 422 MB to download) has a feature class and code for each entry; one
country's file is small (Chile: `CL.zip` 1.4 MB, 46,467 features: 15,955 terrain, 12,426 water, 8,483 spots, 6,967
populated, only 34 roads).  Terrain in Chile: 5,354 mountains, 1,763 hills, 800 ranges, 569 passes, 229 peaks.
Against the 43 climbs of the sample (all in Chile): only 309 features (0.7 %) lie within 2 km of them, so filtering
by place helps a great deal; every climb has a terrain feature within 3 km, but only 8 within 1 km; the nearest
is mostly a "Cerro ..." hill or mountain (Cerro San Cristobal, Cerro Calan), not the name of the climb, and
GeoNames has almost no roads, so road names ("Camino a Farellones") would need OpenStreetMap.  The nearest
populated place (what we have now) is 3 to 15 km from a climb's start: it says where, not what.
Idea: fetch the country files on demand into the cache (like the terrain tiles), keep the best name on
`sector.name` (a pass or saddle near the top, else a peak or mountain within ~1.5 km, else "near <town>").

### Where we are (saved 2026-11-04) and what comes next

Built and committed: steps 1 to 5 of task 12 (profile, detector, matching, tables, the lazy work pass, `nch empty
--sectors`).  Not yet: `nch climbs` (step 6), the elevation profile chart (7), the terrain model (8), names.

Next, in this order:

1. **`nch climbs`** (to design with the author; proposed): `nch climbs` lists the climbs of the selected activities (or
   all of the user's: to settle), a block for each activity: sector id, start km, length, gain, gradient,
   category, the time, the rank of this effort among the efforts on that sector ("3rd of 12") and the best time;
   `nch climbs --sectors` lists the catalogue: id, length, gain, gradient, category, number of efforts, best time and
   whose.  Both call `ensureClimbs` first.  Distances are metres in the database and kilometres on the screen.
2. **Names for sectors** from GeoNames country files, fetched when wanted into `<cache>/data/` (left alone by
   `empty --cache`) with Nim's own HTTPS client (`-d:ssl`; OpenSSL 3.5 is installed here, and a test fetched
   `CL.zip` from geonames.org).  The countries are those of the few nearest places in the embedded list (a border
   can be near).  A nullable `sector.name`: a pass or saddle near the top, else a peak or mountain within about
   1.5 km of the route, else "near <town>".  Without a network the names fall back to "near <town>", once told.
   `-d:ssl` has to be added to the builds.  Later: the same files could name the starts of activities (6,967
   populated places in Chile against the 247 we carry), which needs per-country sources in the `place` table and a
   refresh of the stored place ids.
3. **Terrain model** (Copernicus GLO-30 from the AWS bucket) to correct a barometer's drift; only if the
   device altitude proves poor.
4. **Elevation profile chart** and the sectors on the heat map.

Also to remember: the full library's first pass takes 56 s (reading coordinates is the largest part, then
detection); a second pass is instant.

### Step 6 is built (2026-11-04): `nch climbs`

`nch climbs` shows, for each selected activity (see `nch list --save`; an empty selection is an error that says
so), the climbs it went up: sector id, where (km along the ride), length, gain, gradient, category, the time
(gate to gate, stops included), the rank among everyone's efforts on that sector ("3 of 12") and the best time.
`nch climbs --sectors` lists the catalogue, the biggest first: length, gain, gradient, category, efforts, the best
time and whose it is, and the user's own best.  Both first call `ensureClimbs` (a progress line on a terminal;
the work is logged as `done`).  `climbs/report.nim` has the queries and the (pure) formatting; the output is
plain text, to be tweaked once it has been used (the author's words).  Shown on the 4 newest rides of the sample:
`#42  at 30.5 km  7.6 km  +505 m  6.7 %  cat 2  56:46  5 of 6  best 48:41`.

## Task 13: names for places and climbs (plan, 2026-11-04; nothing built yet)

Aim: `lon, lat -> a name`, for climbs first ("Cerro San Cristobal", "Paso Los Libertadores", else "near Lo Barnechea") and
later for the starts of activities.  From outside it is one call; underneath it uses tables, a file cache and the
network.

### Country: outlines, not cities

GeoNames publishes simplified country outlines (`shapes_simplified_low.json.zip`, 1.3 MB zipped, 4.6 MB of GeoJSON,
247 countries as 28,198 polygons with 270,203 vertices; each keyed by `geoNameId`, which `countryInfo.txt` (32 KB, 252
countries) maps to the ISO code and name).  Tried on real points: Santiago CL, Mendoza AR, Lisbon PT, Bristol GB,
the pass on the Chile/Argentina border CL, and all 608 sampled points of the author's 43 climbs CL.  It lacks tiny
territories (Curacao gave nothing) and the sea, so a point with no polygon takes the country of the nearest place in
the embedded list.  Licence CC BY 4.0, as the places (NOTICE).  This replaces the earlier idea of finding the
country from the nearest town (wrong across a border) and makes a smaller embedded city list pointless.
**Fetched, not embedded** (the author's suggestion, adopted): the outlines are downloaded on first use and cached, like
the country files; naming needs the network anyway, and afterwards works offline from the cache.

### Shape (a functional shell over a mutable core)

* **Pure**: `pickName(candidates, route)`: the rules, tested on made-up features; the SQL queries are reads.
* **The handle** `Names` holds the store, the data directory and a `Fetcher` (a closure: url -> bytes or an error), so
  a test serves a made-up zip and no test touches the network.
* **One call**: `nameOfClimb(names, route)` -> `Option[string]` (and later `placeNear(names, lon, lat)`): find the
  country (polygon), make sure its names are loaded (download, import: the side effect), query the nearest
  features, pick.  The library never prints: it returns notes ("cannot reach geonames.org: ...") for the
  command to say once.
* **Offline**: nothing is marked as looked at, the name stays unset and is tried again next time; no crash.

### Tables (module `names/`, after `places`, before `climbs`)

* `country(iso primary key, name, geoname_id)` + `geom MULTIPOLYGON` with a spatial index; seeded from the embedded
  outlines (a small set for the tests, as `nchSmallPlaces` does).
* `name_source(country references country, loaded_at, features)`: which country files are in.
* `feature(id = geonameid, country references country, name, class, code, population, lon/lat as a POINT with a
  spatial index)`: the terrain features (class T: mountains, hills, peaks, passes, saddles, ridges, spurs, valleys,
  canyons) and the populated places (P) of the countries loaded: about 20,000 rows for Chile; the other classes
  (water, spots, roads: only 34 in Chile) are left out.
* `climbs/002-name.sql`: `sector.name` and `sector.name_checked` (unset and 0: not looked at; set: the name; 0 name and 1:
  looked and nothing near).  A sector is still a copy: the name is text, not a link.

### Data files

`<cache>/data/geonames/CL.zip` etc., fetched when a name is wanted (`std/httpclient` with `-d:ssl`: OpenSSL 3.5 is
installed and a test fetched `CL.zip`); `empty --cache` leaves them (they are downloads, not generated), a new
`empty --names` clears the `feature` and `name_source` tables.  Sizes: Chile 1.4 MB, Spain 3.3, Italy 4.4, Brazil 7.2,
France 7.3, Russia 15, China 32, the United States 71 (the largest, one-off).  The zip is checked (a zip, holding
`XX.txt`) before it is used.

### The rules for a climb's name (to tune on the 43 sectors of the sample)

1. a pass or saddle (PASS, SDL) within 400 m of the top of the climb;
2. else a peak or mountain (PK, PKS, MT, MTS) within 1 km of the top, else a hill or ridge (HLL, HLLS, RDGE, SPUR)
   within 1.5 km of the route; the nearest of the best kind;
3. else "near <the nearest populated place within 5 km>"; else none.
On the sample every climb has a terrain feature within 3 km but only 8 of 43 within 1 km: expect "near ..." and
loose names; they are labels, not facts.

### A download module first (the author's suggestion, adopted)

Bundle only what must travel with the program or be pinned: `Profile.xlsx` (restricted), `NOTICE` (the licences),
the page templates and `libraries.txt` (whose integrity hashes mean nothing if fetched).  Everything else that is
data is downloaded and cached: the country outlines, the country files, later more.  The embedded city list stays
as the offline fallback (and keeps `nch import` self-contained) until the names module has replaced it.
`download/` (a library, no command) is the one place that:

* fetches a URL (`std/httpclient`, `-d:ssl`, a timeout, a polite user-agent) through an injectable `Fetcher`, so
  tests serve made-up bytes and never touch the network;
* checks what came back (a zip with the entry that was expected, a size that is not zero) before it is used;
* writes it atomically into `<cache>/data/<source>/`;
* knows every source in one list (name, URL pattern, expected content, attribution), so there is no URL
  scattered through the code;
* **reports what happened as events to a sink** (as the import does), never prints: `downloaded` (url, file, bytes),
  `failed` (url, why: cannot reach, status, not a zip), `note`.  A command passes a sink that writes the events to
  the log (a new event word `downloaded`, green; failures are the existing `failed`, red) and says them once on the
  screen, so every download, from any command, is logged and reported in the same way.

### Steps (each a commit)

1. `download/`: the sources list, the `Fetcher`, the checks, the atomic cache files, the events and sinks (to the log and
   the screen), `-d:ssl` in the nimble tasks; tests with a made-up fetcher and a made-up zip; a manual check
   with the real `CL.zip`.
2. `names/` countries: fetch the outlines on first use (a small made-up set in the tests), fill the `country` table,
   `countryAt` (polygon, then the nearest embedded place), tests on known points.  The binary stays as it is.
3. Loading a country: the zip (through `download/`), the parser (tab-separated GeoNames lines), the import of T and P
   features, `name_source`; tests with a made-up zip; a manual check with the real Chile file.
4. Candidates near a route and `pickName` (pure), tests; run on the 43 sectors and look at the names with the author.
5. `climbs/002-name.sql`, `ensureNames` after `ensureClimbs`, the name shown in `nch climbs` and `--sectors`,
   `empty --names` and `empty --data` (the downloaded files), the NOTICE.
6. Later: the starts of activities named from the same features (6,967 populated places in Chile against the 247
   in the embedded list), which needs the `place` table and the stored place ids reworked; then the embedded city
   list can go or shrink to a fallback.

### To settle with the author

* Import every populated place and terrain feature of a country (about 20,000 rows for Chile, perhaps 600,000 for the
  United States), or only those near a climb?  Recommended: whole country, once.
* The rules above, and what to show when there is only "near <town>".

## Task 14: a calendar of fitness (idea, 2026-11-04; not planned in detail)

`nch list --calendar` (the day grid, a row per month) with the **background colour** showing fitness (or fatigue, or
form = fitness - fatigue) and the day numbers kept as they are (white listed, yellow selected, grey none).  The
author's detail: a day is three characters wide, and the background **varies across the three**, so each character
shows an 8-hour third of the day (the value at the end of 00:00-08:00, 08:00-16:00, 16:00-24:00 local; the hourly
curves of `nch ff` already have them).  Parts:
1. colour support in `ui/palette` + `ui/style`: background colours and RGB (truecolor where `COLORTERM` says
   `truecolor`/`24bit`, else the 256-colour cube, else 16 colours), `NO_COLOR` and pipes as now.  Common
   terminals: truecolor on GNOME (VTE), KDE (Konsole), kitty, Alacritty, WezTerm, iTerm2, Windows Terminal and the
   Windows 10+ console; Terminal.app only from macOS Tahoe (26); tmux needs a setting; the Linux text console
   is 16 colours.  Brightness is not a separate setting: 8 bits per channel (a grey is R = G = B, 256 levels), 24
   greys in the 256-colour mode, one bright bit in the 16-colour mode.
2. a pure scale value -> colour (one hue, light to dark, for fitness and fatigue; diverging for form), with a text
   colour that stays readable (light or dark by the brightness of the background); relative to the user's own
   maximum, or absolute (to settle).
3. the series per day-third from `ff` (needs the threshold heart rate, as `nch ff` does; days before the first
   heart-rate activity have no background; every day after it has one, since the curves decay), a one-line legend
   (a colour bar and the range), options `--fitness`, `--fatigue`, `--form`; the calendar shows every month in the
   range (as `-v` does) when a background is asked for.
Roughly a third of the size of the names work.

### Task 13, step 1 is built (2026-11-04): `download/`, and `zipbytes.nim`

* `zipbytes.nim`: reading a zip from bytes (the central directory, stored or deflated entries), moved out of
  `xlsx.nim` (which uses it and turns `ZipError` into `XlsxError`); `ZipError` in `errors.nim`.
* `download/sources.nim`: the list of what is downloaded (the GeoNames country files, the simplified outlines, countryInfo),
  with the address, the file, the zip entry expected, the largest size allowed and the credit.
* `download/fetch.nim`: `fetchSource(env, sink, dataDir, source, arg)` -> the path in `<cache>/data/<source>/`.  It returns
  a file already there without a word; otherwise it asks the server how big (HEAD), refuses what is over the source's
  limit, **checks the room on the disk** (the file three times over, for what is made from it, plus **500 MB kept
  free**; if the server does not say how big, the source's largest size is assumed; if the disk cannot be asked, it goes
  on), fetches, checks the content (a zip must be one and hold the entry expected; nothing empty), and writes
  atomically (`.part`, then rename).  `Env` holds the network and the disk, so tests serve made-up bytes and room.
  `dataUsage` and `clearData` say what the downloads take and delete them.
* `download/sinks.nim`: events (`downloaded`, `failed`) go to a `Sink`; `logSink` writes them to the log (`downloaded`, a new
  green log word, at info; `failed` at error) as the command that asked; `screenSink` says a line each; `fanOut`.
* `-d:ssl` is in the nimble tasks.  Checked against geonames.org: CL.zip (1.4 MB), the outlines (1.3 MB), countryInfo
  (32 kB), the cache hit, a 404 for a country that does not exist, 7.8 GB free reported.
* Not yet: `empty --data` (to clear the downloads), the names module (step 2 onwards).

### Task 13, step 2 is built (2026-11-04): `names/` countries

* `names/001-schema.sql` (`country`, `name_source`, `feature`; the last two for step 3), `names/ddl.nim`, registered after `places`.
* `names/outlines.nim` (pure): reads `countryInfo.txt` and the outlines GeoJSON into well-known text; reads that text back into
  polygons and answers "is this point inside" by **counting crossings (even-odd)**.
* `names/countries.nim`: the `Names` handle (store, data directory, network and disk, sink) and `countryAt(names, lon, lat)`:
  fetches the outlines and the list of countries the first time (1.6 s for the real ones), fills `country` (252 countries, 247
  with an outline), picks the candidates by the spatial index (bounding boxes), then decides with the crossing count; a point in
  no outline takes the country of the nearest place carried in the program if that is within 300 km, else none.  Without the
  network it still answers from the places and tries again next time; a file that cannot be read is said, deleted and fetched again.
* **Why not SpatiaLite's `Contains`**: GEOS calls **137 of the 247** GeoNames outlines invalid (they are coarse, about 100 m, with tiny
  rings and touching parts); `Contains` then threw topology errors and gave wrong answers (Santiago in Argentina, Lisbon in
  Spain), and `MakeValid` failed too.  A source of valid outlines (Natural Earth) would let SQL do it all.
* Checked on the real outlines: Santiago CL, Mendoza AR, Lisbon PT, Bristol GB, the Los Libertadores pass CL, Tokyo JP, Willemstad CW.

### Task 13, step 3 is built (2026-11-04): `names/features.nim`

`ensureNames(names, iso)`: makes sure the country's names are in `feature` (fetching `<ISO>.zip` through `download/` and the
outlines first if need be), once: it reads the GeoNames file, keeps class T of the codes MT MTS PK PKS PASS SDL HLL HLLS RDGE SPUR VAL
CNYN and all class P (villages and neighbourhoods too), inserts them in one transaction with a point geometry and its index, and
records the country in `name_source`.  A cached file that cannot be read is said, deleted and fetched again next time.  `parseFeature`
reads a line without making a string for each of the 19 columns.  The zip reader takes a size limit (the United States file unzips
to about 300 MB; the limit here is 1 GB; the whole text is held in memory, so very big countries are heavy: streaming is a later job).
Real Chile file: 16,223 features in about 1 s after the outlines (MT 5,354; PPLX 4,018; PPL 2,786; HLL 1,763; MTS 800; PASS 569; SPUR 291; PK 229);
a box round the Los Libertadores pass finds Portezuelo Navarro, Paso de la Iglesia and others.  Next: step 4, the candidates near a
route and the pure `pickName`.

### Task 13, step 4 is built (2026-11-04): `names/pick.nim`, `names/naming.nim`; `geo.nim` moved up from `climbs/`

* `pickName` (pure): a pass or saddle within 400 m of the top; else a peak or mountain within 1 km of the top; else a hill, ridge or spur
  within 1.5 km of the route; else the nearest populated place within 5 km as "near <place>".  **A feature more than 1 km away is shown as
  "near <name>"** (the author's suggestion).  The nearest wins within a kind.
* `nameRoute(names, lons, lats)` -> named / nothing / later: the country of the top (outlines), its names loaded (fetched the first time),
  the features near the route (spatial index, distances in a flat projection), `pickName`.  "Later" means the network stopped it: nothing is
  decided, ask again.  The library never prints.
* On the 43 climbs of the author's sample (Chile): 20 named for a hill, 20 "near <place>", 3 nothing, none for a pass or peak (they are
  city-edge climbs).  Good where the distance is small (Cerro San Cristobal at 155 m, Cerro Calan 242 m; the HC climb is "near Farellones",
  240 m); weak at 1 to 1.5 km, now shown as "near".
* **Settled (author)**: terrain (pass, peak, hill) is measured from the **top** only ("the climb ends at the mountain, it does not start
  there"); a place for "near <town>" is measured from the **middle** of the climb (half way along it), since it says where the climb is
  as a whole.  On the 43 climbs: 16 hills, 23 "near <place>", 4 nothing (the HC climb is "near Farellones").
  Not yet done: step 5, `sector.name`,
  the name in `nch climbs`, `empty --names` and `--data`.

### Task 13, step 5 is built (2026-11-04): names on sectors, in `nch climbs`, `empty --names`/`--data`, `--offline`

* `climbs/002-name.sql`: `sector.name` and `sector.name_checked` (0 until looked at, 1 after, with or without a name).
* `climbs/naming.nim`: `ensureSectorNames(store, names)` names the sectors not yet looked at; if the names cannot be had (no network)
  nothing is marked and the rest wait ("pending").  `nch climbs` calls it after `ensureClimbs`: downloads are logged (`downloaded`, `failed`)
  and said once on stderr; the name is shown last on each line of `nch climbs` and in `--sectors`.
* `nch --offline` (a global option, `Globals.offline`): nothing is downloaded; climbs are named another time.  Every test uses it.
* `cache.dataDir` (`<cache>/data`, downloads); `empty --names` empties `feature`, `name_source` and `country` (the files stay; names already given
  to climbs stay); `empty --data -f` deletes the downloaded files.  Both need `-f`.
* Real run (scratch cache): the 43 climbs of the sample named in about 15 s including three downloads (outlines 1.3 MB, countries 32 kB,
  Chile 1.4 MB): 39 named, 4 with nothing near; the second run takes 30 ms.  E.g. the HC climb is "near Farellones", #29 "Morro La Cabra",
  #3 "Cerro San Cristobal".
* Not done: a way to name again (`name_checked = 0`), the starts of activities named from the same features (task 13, step 6), streaming for
  the very big country files, the licence and README work.

### The display of `nch climbs` and the explanation of downloads (2026-11-04)

* While the climbs are worked out, two lines follow the work, in green (the word "climbing" in bold): `climbing 120 / 1,986 activities` and
  `climbs 12 · efforts 40`; the last frame is left on the screen, in white.  Only on a terminal; nothing if there is no work to do.
* Every download is preceded by a line that says why it is wanted (`Source.why`, a `starting` event): "need country shapes, to infer country from
  position", "need the list of countries, for their names and codes", "need names of places and mountains in CL, to name climbs"; then the
  `downloaded` line.  In the log the "need" line is a `note`.

### The cache directory (what is where)

* `user/`: made by commands (maps, CSV, pages); disposable; the web server serves only this; `empty --cache` clears it.
* `system/`: unpacked from the program (the profile, the cities list, the page templates, `libraries.txt`, `NOTICE`); the author may edit them
  (an edited file is never overwritten); unpacked again if deleted; no `empty` target touches it.
* `data/`: downloaded from the network (GeoNames); neither made by a command nor carried by the program; losing it costs a download;
  `empty --data` clears it.  `empty --cache` leaves it on purpose.
* Top level: `server-token` and `manifest`.
* To go back to before the climbs: `empty --sectors -f` (the climbs, their efforts and names, and the record of what was looked at);
  as well, `empty --names -f` (the tables of countries and place names, read again from the files in 2 s) and `empty --data -f` (the downloaded
  files) for a start with nothing fetched.  (A single `empty --climbs` that does all three is possible: to ask the author.)

### Resetting (2026-11-05): `empty --names` takes the files too; no `--data`, no `--climbs`

* `nch empty --names -f` deletes the place names and countries: the three tables **and** the GeoNames files downloaded for them
  (`<cache>/data/geonames/`: each source has a directory of its own, so a later source gets its own target, not a catch-all).  The names
  already given to climbs stay (copies).  `empty --data` is gone (it sounded like deleting the database).
* To go back to before the climbs: `empty --sectors -f` (the climbs, efforts, names, record) and `empty --names -f` (the tables and files);
  the next `nch climbs` works everything out and downloads again.  No `empty --climbs` (the author: sectors will become more general).
* `nch climbs` with an empty selection says so (what to do: `nch list ... --save`, or `nch climbs --sectors`) and exits normally.
* To compare with the import's display (the author felt they differ): import's first line is white (`importing` bold, the counts plain,
  the current file grey), the second line has coloured parts (imported green, the others grey/red/yellow) joined by grey dots, and a plain
  `done: ...` summary line follows the left-on-screen frame; climbs' first line is green throughout, its second line is green, and there
  is no `done:` line.  To be settled after the author has looked at both.

### `empty` with several targets, and the climbs display like the import's (2026-11-05)

* `nch empty --user NAME --sectors --names -f` (any of `--user`, `--sectors`, `--names`, `--cache`) is one run: **one** "would delete A; B; C; use
  -f to do it" message (the parts apart by semicolons), **one** countdown, one `done:` line and one log line; an unknown user fails before
  anything is done.  `--all` includes the user data and the climbs, so it stands alone, or with `--names` and `--cache` (the downloaded and the
  generated files, which are outside the database).  `--cache` alone still needs no `-f`.  With no database the files can still be emptied.
* `nch climbs` shows what the import shows: a plain first line (`climbing` in bold), a second line of counts in green joined by grey dots
  (`climbs 12 · efforts 40`), the same frame left on the screen, and a `done: 1,650 activities: 138 new climbs, 2,661 efforts` line
  after it (on stderr, so that `nch climbs --sectors | ...` stays clean).

## Task 15: climbs are known by name (DONE 2026-11-05; the first plan below was replaced by "REVISED PLAN" further down)

**In short, as built**: a climb's name comes from GeoNames by tiers (within 1 km of the end; within 1.5 km of the middle, "near ..." from 1 km; a populated place
within 5 km of the middle) with the kinds in strict order (pass, peak, hill, town, neighbourhood); climbs sharing a name are shown "name (n/m)" by gain, worked
out when shown; names may be given by hand (`nch sector --edit NAME --rename NEW`, `--auto` to hand back) and are then never changed; `empty --sectors` says how
many hand-given names it would lose; `--offline` names from what is already loaded.  Steps 1 to 6 are described below; no further work is planned.  Everything
under "Agreed" and the other sections of the first plan that mentions difficulty, phi, stored numbers or unique names is history.

### Agreed

* `nch climbs` shows **names, not `#n`**; the ids stay inside the database.
* Names are **unique** (compared without regard to case).  Climbs with the same base name are ordered by **difficulty**, the hardest
  first (ties by id): the hardest has the plain name, the next gets " (2)", then " (3)" and so on ("near La Florida (2)").
* **Difficulty = `gain_m × length_m ^ (1 - phi)`**, that is `gain × length^0.3` (phi 0.7), which is `length × the detection score`
  (`gain / length^phi`; the exponent applies to the length only).  It is stored on the sector.  The detection score stays what it is: it
  favours short steep climbs and is only used to choose where a climb starts and ends; difficulty is only for ranking finished climbs
  (HC near Farellones 19,800; the 400 m ramp 808; Cerro Calan 700).  It needs phi to stay as it is; a change of phi is a change of method
  version, which means `empty --sectors` and a rebuild.
* **Hand renames** are allowed.  A name set by hand is never overwritten.

### How (the proposal; the single-name version, the author's choice 2026-11-05)

Store the facts and **work the names out whenever they are shown**, instead of rewriting stored names when a harder sibling arrives:
* on each sector: `name` (the automatic base name, or the name the author set), `renamed` (0 or 1: set by hand) and `difficulty`; no second
  column for the old automatic name;
* a pure function from (name, renamed, difficulty, id) of all sectors to unique names: the names set by hand are reserved first and shown as
  they are; the others are grouped by base name, ordered by difficulty, and take the plain name and then " (2)", " (3)"..., **skipping any
  name already taken**.  A climb that is renamed leaves its group, so the rest close up: if "Foo" is renamed "Bar", "Foo (2)" becomes "Foo"
  (and the base name is free for the others); gaps filled by themselves; numbers shift when a harder climb is found;
* a name given as an argument (a rename) is looked up among the names as they are now; a name that is shown already is refused;
* undoing a rename sets `renamed` to 0 and `name_checked` to 0, so the next `nch climbs` works the automatic name out again from the places
  tables (offline if they are loaded; it waits otherwise).

### Steps (each a commit)

1. `climbs/003-difficulty.sql`: `difficulty real` and `renamed integer not null default 0`; difficulty filled in when a sector is made and,
   once, for the sectors already there (in code: SQLite may not have `pow`).  Sectors with nothing near them get the base name **"unnamed"**
   (stored in `name`: "unnamed", "unnamed (2)"...).
2. The pure function (`climbs/naming.nim` or a new file) with tests: groups, ties, case, a name set by hand that clashes with an automatic
   one, the group closing up after a rename, gaps.
3. `nch climbs` and `nch climbs --sectors` show the names (an aligned left column; a very long name is cut); `--sectors` sorted by
   difficulty.
4. **A `sector` command** (a new module `sector/` whose `command.nim` uses the climbs library files; the table stays with climbs), in the style
   of `user`: the target is named after the command, never `--user` before it (shared by all users).
   * `nch sector`: lists the catalogue (as `climbs --sectors` does);
   * `nch sector --edit NAME --rename NEW`: sets the name (`renamed` = 1); NAME is looked up among the names as they are now (without regard
     to case); NEW is trimmed, may not be empty or already shown by another climb;
   * `nch sector --edit NAME --auto`: the way back to the automatic name (`renamed` = 0, `name_checked` = 0);
   * logged (`saved`); room for `--remove` and `--add` (sectors the author defines) later.
5. `empty --sectors` says how many hand-renamed climbs it would lose.
6. Tests and docs.

### Settled by the author (2026-11-05)

* **A.** Nothing near a climb: the base name is "unnamed".  **B.** A `sector` command (`--edit NAME --rename NEW`).
* Small defaults (unless the author says otherwise): numbers freed by renames may be reused; `--sectors` is sorted by difficulty; the names
  of the 138 existing sectors stay as they are (they are the base names).

### Latest comments (2026-11-05, end of day) and what to settle tomorrow

* **Difficulty is written in terms of phi**: one function `difficulty(gain, length) = gain × length^(1 - phi)` using the same `phi` as the detector
  (one definition, in `detect.nim`; never a literal 0.3), so editing the parameter changes it.
* The flag is called **`immutable`** (not `renamed`): a name the system never changes.  A rename sets it; locking a name without changing it
  (`nch sector --edit NAME --lock`, `--unlock`) is possible and cheap.  The names of climbs that are not immutable may change when new sectors
  are found (the numbers shift).
* **Stored or computed numbers: to discuss.**  The author prefers the number **stored** (perhaps as a separate integer column, with `name` the
  base name), suspecting there is an advantage the assistant's preference for computing misses.  For: the database can enforce uniqueness
  (`unique (name collate nocase, number)`), the full name is visible to SQL, exports and other tools, and a name stays what it was between runs
  until something changes it on purpose.  Against: the numbers must be rewritten when a sibling is found, renamed, locked or removed (a rewrite
  pass in the same transaction as the change), and values can only go stale if that pass is skipped.  Either way the visible behaviour is the same.
  The same question for **difficulty**: stored (sortable in SQL; recomputed when the method version changes) or computed from gain and length
  (cannot go stale).  The author prefers stored.
* Everything else in the plan above stands (names not ids, the `sector` command, "unnamed", the steps).  Nothing is built yet.

### Resumed 2026-11-05: the naming reconsidered (the author), with numbers from the 138 real climbs

The author's new rules (to confirm, see the questions below; nothing is built):
* a name comes first from a feature **within 1 km of the end** (the top), **the closer the better**; else from one **within 1.5 km of the middle**,
  shown as "near <name>" when 1 km or more away;
* climbs that end up with the same name are shown with **"(n/m)"**, n from ranking by **length**, **worked out when shown, never stored**;
* **manual naming** is allowed.  (This drops the stored difficulty and phi coupling, the stored numbers and the unique-name constraint.)

Simulated on a copy of the real database (138 climbs, Chile names loaded): end within 1 km 52 (38 %); middle within 1 km 19; middle "near"
(1 to 1.5 km) 23; **unnamed 44 (32 %)**.  Terrain features only (no places): 26 / 6 / 12 and **94 unnamed (68 %)**.  The rule now in the code (up to 5 km
from the middle as "near <town>", kinds in a fixed order) leaves 12 of 138 unnamed.  "The closest of anything" often picks a neighbourhood
(Lo Contador, Monserrat) where a hill is also within 1 km (Cerro San Cristobal).

Questions: (1) kind priority inside the 1 km of the end (terrain, then places) or purely the closest?  (2) keep the 5 km "near <town>" fallback after
the 1.5 km tier?  (3) (n/m): the longest is 1?  shown only when m > 1?  ties by id?  (4) manual names: duplicates allowed (the suffix tells
them apart) and `nch sector --edit NAME --rename NEW` with NAME as shown, "(n/m)" included?  (5) drop the difficulty column and phi coupling?

### The kind of feature in the naming (recommendation, 2026-11-05; the author asked; not built)

Keep the author's tiers (tier 1: within 1 km of the end; tier 2: within 1.5 km of the middle, "near ..." from 1 km; tier 3: a populated place within
5 km of the middle as "near <place>"), but inside each tier take the **kinds in order**: pass or saddle, peak or mountain, hill / ridge / spur,
village or town, neighbourhood (GeoNames `PPLX`), the closest within a kind.  Tried on the 138 real climbs: chosen kind 4 / 9 / 30 / 42 / 45, **8 unnamed**
(against 44 for "the closest of anything" without tier 3); 42 names differ (Cerro San Cristobal instead of Lo Contador or Monserrat; Las Perdices
instead of Lo Canas).  Softer alternative if strict order proves too strong (a far hill beating a near village such as Farellones): scale the distances
by kind (pass x0.5, peak x0.75, hill x1, village x1.5, neighbourhood x2.5) and take the smallest.  Start strict, look at the names, change if needed.

### Task 15, REVISED PLAN (2026-11-05, after the author's answers; it replaces the difficulty, phi, stored number and unique-name parts above)

**Settled**
* Names, not ids, in `nch climbs` and `--sectors`.  Names need not be unique: climbs that share a name are shown **"name (n/m)"**, n the rank by
  **gain** (the biggest is 1; ties by id), only when m > 1, worked out when shown and never stored; the group is the name without regard to case.
* No difficulty, no phi coupling, no stored numbers (the ranking is by length).
* **Manual naming**: `nch sector --edit NAME --rename NEW`, NAME as shown ("(n/m)" included); duplicates allowed; `nch sector --edit NAME --auto`
  goes back to the automatic name; `nch sector` lists the catalogue; sectors are shared, so `--user` before the command is refused with a hint.
  A manual name is `manual = 1` and is never changed by the system.
* Climbs with nothing near them are called "unnamed" ("unnamed (n/m)" by length).

**The rules for the automatic name** (the author's tiers, with the kind of feature taken into account; strict order first, to be looked at on the real names):
* tier 1: within 1 km of the end (the top); tier 2: within 1.5 km of the middle ("near ..." from 1 km); tier 3: a populated place within 5 km of the
  middle, "near <place>";
* inside a tier the kinds in order: pass or saddle, peak or mountain, hill / ridge / spur, village or town, neighbourhood; the closest within a kind.

**Stored on a sector**: `name` (automatic or manual) and `manual`.  Nothing else new.

**Steps (each a commit)**
1. `climbs/003-names.sql`: `manual integer not null default 0`; every existing sector is marked not yet named (`name_checked = 0`, `name = null`), so the next
   `nch climbs` names the 138 again with the new rules (offline, from the loaded tables).
2. The rules in `names/pick.nim` (pure; the neighbourhood kind needs the GeoNames code), tests, and `nameRoute` passing both distances.
3. The pure display-name function (id, name, length -> "name (n/m)"), tests: groups, case, ties, m = 1, the group closing up after a rename.
4. `nch climbs` and `--sectors` show the names (an aligned left column; a very long name is cut).
5. The `sector` command (new module `sector/`): list, `--edit NAME --rename NEW`, `--edit NAME --auto`; looks the name up as shown; refuses an empty name and
   one that looks like a suffix ("... (2/3)").
6. `empty --sectors` says how many manually named climbs it would lose.
7. Tests and docs.

**Settled later the same day (the author)**: (a) **strict kind order, the first kind that matches wins** (no scaling of distances by kind); (b) tier 3 (the 5 km
"near <place>" fallback) stays; (c) **"(n/m)" is ranked by GAIN, not length** (the biggest gain is 1; ties by id), and `--sectors` stays sorted by gain, biggest
first; (d) the **categories stay by gain** (80, 160, 320, 640, 800 m).  Where this file says "length" above for the ranking, read gain.  Nothing is open;
nothing is built.

**Step 1 is built (2026-11-05)**: `climbs/003-names.sql` adds `sector.manual` (0 or 1) and, once, forgets the automatic names (`name = null`,
`name_checked = 0`) so that the next `nch climbs` makes them again.  It runs when a database is next opened, so on the author's 138 sectors it will:
until step 2 is built they are named again by the rules of that day, so nothing visible changes.  Tests: the column, the one-time reset, and that
names given afterwards survive the next opening.

**Step 2 is built (2026-11-05)**: `names/pick.nim` has the rules (tiers 1 to 3, kinds in strict order, the first kind that has anything in range wins; "near" from
1 km in tier 2 and always in tier 3; abandoned, destroyed and historical places are never used; saddle with the passes, ranges with the mountains, ridge / spur /
valley / canyon with the hills; `Pick` carries the tier and the kind).  `nameRoute` is unchanged (it already gave both distances).  On a copy of the author's real
database (138 climbs, through the real code path, offline): 52 named in tier 1, 42 in tier 2, 36 in tier 3, **8 unnamed**; by kind: 4 pass, 9 peak, 30 hill, 42 town,
45 neighbourhood.  The next `nch climbs` names the author's 138 again with these rules.  Next: step 3, the display-name function ("name (n/m)").

**Step 3 is built (2026-11-05)**: `climbs/display.nim`, pure: `displayNames(openArray[Shown]) -> seq[string]` (`Shown` = id, name, gainM), one text per climb
in the order given.  The group is the name without regard to case (each climb keeps its own spelling); n is the rank by gain (biggest 1, ties by id); the
suffix only when m > 1; no name (or blanks) is "unnamed".  Tests in `tests/climbs/test_display.nim` (8).  Next: step 4, showing the names.

**Step 4 is built (2026-11-05)**: `nch climbs` and `--sectors` lead each line with the name as shown (no more `#id`), in a column lined up by
characters (not bytes, so accents are fine); the old trailing name column is gone.  `report.shownNames` works the "(n/m)" over ALL sectors (a group
is global, not just the selected rides); a name over 30 characters is cut with "..." but keeps its " (n/m)".  `--sectors` is still biggest gain first.
On a copy of the real database: "Farellones", "Cuesta de Chacabuco", "Morro La Cabra (1/3)", "near El Arrayán (1/4)", "unnamed (1/8)", ...
**Noticed**: `nch --offline climbs` skips naming altogether, although the names can be made from the tables already loaded (`nameRoute` already says
"later" when data is missing); worth letting `--offline` name from what is loaded.  **Fixed (2026-11-05)**: `--offline` is now `Env.offline`, honoured in `download/fetchSource`: a file already in the cache is used, anything else is
refused silently (no request, no event), so the names are still made from what is loaded and `nch climbs` says "N climbs could not be named now (offline ...)".
Every download goes through `fetchSource`, so anything added later (the height correction) obeys `--offline` for free.  The pages of `--web` still load
Leaflet, d3 and the map tiles from the internet in the BROWSER; that is not `nch` using the network and `--offline` does not change it (open question).
Decided: `--web` is left alone under `--offline` (browsers keep the pinned libraries for a year: unpkg sends `max-age=31536000`; tiles need the network).

**Step 5 is built (2026-11-05)**: new module `sector/` (`params.nim`, `edit.nim`, `command.nim`; no tables of its own).  `nch sector` lists the climbs (biggest gain
first, "manual" against hand-given names); `--edit NAME --rename NEW` (NAME as shown, case ignored; a shared name needs its number, and the error lists them;
NEW at most 60 characters, no control characters, not ending in "(n/m)"; sets `manual = 1`, `name_checked = 1`); `--edit NAME --auto` (forgets the name,
`manual = 0`, `name_checked = 0`: the next `nch climbs` names it again).  `--user` before it is refused.  Logged as `saved`.  Tests: `tests/sector/`.
**`sector.kind` removed (2026-11-05)**: `climbs/004-no-kind.sql` drops it (it was written, never read).  Open for when a second kind of sector
(segments from overlapping activities) arrives: a type column (a CHECK, or a lookup table with a foreign key; SQLite has no enums) or a table for each kind
(a subclass-in-SQL question); every query of the climbs must then keep to its own kind so that other sectors do not appear in `nch climbs`.  Tried on a copy
of the real database: the migration runs.
**Step 6 is built (2026-11-05)**: `climbs/work.Counts` has `manual` (sectors with `manual = 1`); `describe` adds "; 2 names given by hand are lost" when there
are any, so `nch empty --sectors` (the message before the countdown) says it.  `--help` says so too.  (`--all` deletes the whole database; it says nothing new.)
Next: step 7 (docs; the tests came with each step).

**Idea (the author, 2026-11-05)**: `nch empty` with no arguments should show resource use (database size, cache size by part, ...), like `--offline` it gives
the user information and control over resources.  Today it is a usage error.  Fits the `cache.nim` convention (each module's `usage`).  Not built.

**Convention to consider (the author, 2026-11-05)**: a `cache.nim` in each module that keeps something to be emptied, so that what a module stores and how to
reset it is in one standard place and `empty` asks the modules instead of knowing them.  It covers modules that download (names now; the height correction
later) and those that only empty (each `empty` target: sectors, names, ...).  Likely shape: what it keeps (tables, folders under the cache), a `usage`, a
`clear`, and for downloaders the list of sources (the fetching stays in `download/`).  Not built; do it when the second kind appears, or as a refactor of `empty`.

## Where to read the code (a guide, 2026-11-05)

* **Climbs** (`src/nimchoo/climbs/`): `profile.nim` (positions to altitude every 10 m, smoothed) -> `detect.nim` (choochoo's detector; the
  score, the greedy search, reversals) -> `match.nim` (gates, a ride over a stored climb, "the same climb again") -> `work.nim` (the lazy
  pass: activities not yet looked at, in start order; efforts; new sectors; the version check) -> `naming.nim` (names for sectors) ->
  `display.nim` ("name (n/m)", pure) -> `report.nim` (the queries and the lines, pure formatting) -> `command.nim` (`nch climbs`); `001` to `004` `.sql`, `ddl.nim`.
* **Sector** (`sector/`): `params.nim` (the command line; which names are allowed), `edit.nim` (find a climb by the name shown, rename, hand back, the list), `command.nim` (`nch sector`).
* **Names** (`names/`): `outlines.nim` (GeoNames files, point-in-polygon), `countries.nim` (country of a position; the `Names` handle),
  `features.nim` (a country's file into the table), `lookup.nim` (generic: `prepare` a place's country and names, `featuresNear` a route),
  `climbpick.nim` (the rules for a climb, pure), `climb.nim` (`nameClimb`: lookup, distances from the top and middle, pick),
  `open.nim` (`openNames(g, st, command, say)`: cache, `--offline`, log and screen sinks; callers know nothing of downloads).
  Naming an activity will be a policy of its own beside `climb.nim`.
* **Downloads** (`download/`): `sources.nim` (the list), `fetch.nim` (room, checks, atomic write, events), `sinks.nim` (log and screen).
* **Other new parts**: `geo.nim` (flat geometry), `zipbytes.nim` (a zip from bytes), `cli/args.nim` (the one argument parser),
  `empty/command.nim` and `user/wipe.nim` (what `empty` and `user --remove` delete), `empty/cachefiles.nim`.
* Tests mirror the source tree under `tests/`; `tests/support/` has the made-up rides, zips and GeoNames data.
* The history of what was decided and measured is in this file, task by task (tasks 12 to 15 are the newest).

## Names refactor and activity naming (2026-11-05)

**Done**: `names/` split into the generic part (`lookup.nim`, `open.nim`) and the climb policy (`climb.nim`, `climbpick.nim`; `nameRoute` is now `nameClimb`,
`pickName` is `pickClimbName`); `nch climbs` uses `openNames`.  Next: the `cache.nim` convention and the height service (the author, in parallel).

**Activity naming (an idea of the author, to be designed)**: today the import names an activity from the nearest city (embedded list) to its FIRST point.
Three patterns to tell apart: A out and back (same route both ways; "<destination> and back"); B a loop (back at the start after a long way; "via <the most
significant feature along it that is also fairly far from the start>"); C one place to another ("<start> to <end>" or "to <end>").

**Decided (the author, 2026-11-05)**: an activity has a START (a place, standing alone: for finding rides from somewhere; today `activity.place_id`) and a NAME
(which need not repeat the start): A "<destination> and back", B "loop via <feature>", C "to <destination>"; no name when nothing fits.
**Order**: (1) `names/shape.nim`, a pure classifier (done), surveyed on the real rides; (2) the place service: `placeAt(names, lon, lat)` (GeoNames when the
country's names are loaded, the embedded list otherwise) and the import's start lookup moved behind it, `places/` becoming internal to `names/`;
(3) the naming rules and a lazy pass that fills the name (not at import: the names need downloads); the embedded city stays as the start until then.

**Step 1 is built (2026-11-05)**: `names/shape.nim`: `shapeOf(lons, lats)` -> local (never 1.5 km from the start), out and back, loop, one way; the route taken
every 50 m; the turning point is the furthest from the start; closed if the end is within 0.25 of that distance of the start; of the way back, the share within
50 m of the way out is `retraced`, out and back from 0.7.  Survey of the author's 1,650 activities with positions (1,123 cycling, 357 swimming, 170 training;
4.7 s): 546 local, 645 loop, 383 out and back, 76 one way.  Closed or not is clean (of 1,103 rides that go 1.5 km out, 961 end within a tenth of the way out,
about 60 are one way, few between).  Out and back or loop is NOT clean: `retraced` of the closed rides by tenths is 305, 62, 62, 52, 60, 65, 39, 67, 81, 186, 49
(a peak below 0.1 for loops, one above 0.9 for out and back, and about 440 in between: loops that share a road out, or out and backs with a detour).
Open: where to cut, or whether a middle class ("out and back with a loop") helps; to be looked at with the author on real rides.

**Decided (the author, 2026-11-05, after the survey)**: the shapes and their names: local "at <start>" (swimming and training too); A out and back
"<destination> and back"; B loop "loop via <feature>"; C one way "to <destination>"; **mixed** (a new class: closed, neither of the above) "around <feature>".
Thresholds on the share of the way back over the way out: under 0.1 loop, 0.9 or more out and back, between mixed (on the real rides 305, 235 and 488 of
1,028 closed ones).  `shapeOf` has them (`skMixed`, `loopBelow`, `outAndBackFrom`).
**The feature or destination**: something with spatial extent that the rider explores (a town, a valley, a range, a park, a lake), not a point (a pass, a bridge,
a peak).  Looked for within HALF the distance from the start to the furthest point, round the furthest point (for A and C the destination; for B and "around" the
features along the route, at least a third of the way out).  **Option 2**: kinds in a fixed order, the first kind with anything in range wins, the closest within a
kind (towns, then parks and reserves, then lakes, then ranges and valleys; to be settled on real picks).  The features table has only populated places and the
terrain subset: parks, reserves, lakes need more GeoNames codes loaded (class L `PRK` `RES` `RGN` `AREA`, class H `LK` `RSV`, and ranges/valleys/plains/plateaus in T; check the code list)
and the table rebuilt once.

**Step 2, first half, is built (2026-11-05)**: `names/place.nim`: `placeAt(st, lon, lat) -> Option[Place]` (name, country, distanceM, id), the one way to ask "which
place is near this position".  The import's start lookup and the country fallback in `countries.nim` both call it; `places/` (schema, the carried list, `nearestPlace`)
is now read only through it.  Behaviour unchanged: the answer is still the nearest town or city of the list carried in the program.
**Second half, to decide**: GeoNames in front of the list when a country's names are loaded.  `activity.place_id` points at the carried list's `place` table, so a
GeoNames start cannot be stored there.  Options: (a) keep `place_id` (offline, at import) and add a text `start_place` (name, country) that the lazy pass upgrades
from GeoNames, `nch list` showing it when there; (b) one text column only, filled at import from the list and replaced later; (c) leave the start as it is.

**Decided (the author, 2026-11-05)**: the built-in list of towns and cities (`places/`, 64,000 rows) is to go.  Starts and country come from the downloaded GeoNames
files only.  `activity.place_id` goes; the start becomes text on the activity, filled in later (the nearest populated place within 5 km, "near ..." further out,
nothing if none), the 1,650 existing starts being made again when the names are loaded.  Sea positions get no country.
**Principle (the author)**: do not work around a bad connection.  Code that needs the internet and refuses, with a clear message, when there is none is
fine, and simpler than code full of "later" and null cases.  **Simplifications this allows, to do when `places/` goes**: no `nsLater`/`rdLater`, no
`pending` count and "could not be named now" note, no `name_checked` half-states (a sector is named or has been looked at); `--offline` may go (the tests
already inject a fake network, which stays); download failures stop the command with the reason.  Names that really are absent (nothing near) stay null.

**Cleanup done (2026-11-05)**: no more back-filling when the internet returns.  A name is decided in the run that needs it, or the command stops with the reason
(`DownloadError`, new in `errors.nim`; `ensureCountries`/`ensureNames`/`prepare`/`countryAt` raise it, `Names.couldNot` builds the message from the last failed
download).  `--offline` (`Names.offline`, set by `openNames`): every question is answered "nothing", no fetch, no error; climbs found then are "" (shown "unnamed") and
stay so.  Gone: `nsLater`/`rdLater`, `NameResult`/`NameStatus` (`nameClimb` returns an `Option[Pick]`), `Named.pending` and its note, `Env.offline`, and the column
`sector.name_checked` (`climbs/005-names-now.sql`: name null = not named yet, which the next `nch climbs` does; "" = nothing near / offline).  `nch sector --edit NAME
--auto` forgets the name and names the climb at once (if the names cannot be had it says so, and the next `nch climbs` does it).  **Care**: running `nch --offline
climbs` on a database with unnamed (null) climbs gives them "" for good; use it for tests and trips, not before the names are first loaded.
**Left from this principle**: `places/` and `activity.place_id` still exist (the start and the sea fallback), and `countryAt` still falls back to them.

**More kinds of feature loaded (2026-11-05)**: `names/features.nim` keeps, besides all of class P, codes of class T (now also valleys, plains, plateaus, volcanoes,
deserts, gorges, peninsulas, islands), class L (`PRK`, the `RES*` reserves, `AREA`, `RGN`) and class H (`LK`, `LKS`, `RSV`, `BAY`, `GULF`, `FJD`, `GLCR`): the places
with an extent that an activity can be named for.  `names/002-more-kinds.sql` forgets the loaded features once, so each country is read again from its cached file
(no download; Chile took 1.5 s on the real database).  The climb names are unchanged (the climb rules ignore the new codes): 8 unnamed as before.
Next: the rules for naming an activity (the extent features: kinds in a fixed order, within half the distance to the furthest point), then the start from the
downloaded names and `places/` going.

**Shape rule changed, farms and bridges loaded (2026-11-05)**: `shapeOf` now measures `retracedNear`, the share of the FIRST THIRD of the way back over the way out; out
and back is 0.9 of either that or the whole way back; loop is under 0.1 of the whole; the rest mixed.  Reason: the author's many "El Toyo and back" rides come home another
way for the last stretch (whole-way share 0.37) but retrace the first part exactly (0.98+); `retracedNear` over the author's closed rides is bimodal (394 under 0.1,
462 at 0.9 or more).  Counts: out and back 460, loop 305, mixed 252, one way 76.  `names/003-spots.sql` + class S codes `FRM` `FRMS` `BDG` (El Toyo is a farm;
there is no bridge of that name in GeoNames) loaded, the countries read again from the cache.
**The destination rule tried in the survey (not yet in the code)**: anything within 1 km of the turning point first (kinds in order: town, section, park, lake,
range, spot), else within half the distance out (at least 1.5 km), kinds in the same order, the closest within a kind.  Result: "El Toyo and back" 35, "Farellones
and back" 42, "Corral Quemado and back" 72, "Lo Barnechea" 49, "El Arrayán" 30, "San José de Maipo" 23.  Open: the 72 rides that turn at the Estero de la Yerba Loca
(a stream, class H `STM`, 0.3 km from the turning point) are named Corral Quemado (a section, 0.6 km); streams are not loaded.

**Names by cells (2026-11-05)**: `names/features.nim` reads a country's GeoNames file by CELLS (one degree by one, named by the south-west corner as SRTM tiles are,
`floor` not truncation; longitude wraps at the date line, latitude clamps at the poles) when a name is wanted in them, and records each in `coverage`
(`names/004-cells.sql` drops `name_source`).  EVERY feature in a cell is kept, of every class and code: no filter, so no more reload migrations; the rules (`climbpick`,
the activity rules) choose.  `lookup.prepare(lons, lats, marginM)` takes the box round the positions (a margin in METRES, so wider in degrees of longitude towards the
poles), finds the countries it touches (the middle, corners and edge middles; so a border is covered) and `ensureCells` each; `featuresNear` has no country.
On the author's real database: 3 cells, 5,229 features (the whole of Chile is 46,467), the climb names unchanged (8 unnamed), 0.8 s.  The same cell function is
the SRTM tile of the height service (choochoo's `srtm/file.py` uses `floor` and the south-west corner too; its tiles overlap by one sample at each edge); to be
extracted when that is built.  Next: the 0.7 km first tier and the own-names command with suggestions (a query on the table), then the activity naming rules.

**Landmarks, `nch landmark` (2026-11-05)**: new module `landmark/` (`001-schema.sql`: `landmark(name unique, lon, lat, radius_m)`; `landmarks.nim` the library: add, remove,
list, `landmarkAt`; `suggest.nim`: `searchByName` and `featuresAround` on the `feature` table, every kind, so streams, farms ... appear; `params.nim`; `command.nim`).
`nch landmark` lists; `--search TEXT` and `--near LON,LAT` list numbered suggestions; `--add NAME --search/--near ... --pick N [--radius M]` or `--add NAME --at LON,LAT`;
`--remove NAME`.  **Shared by all users** (the climbs are shared, so a personal landmark could not name a shared climb).  `nameClimb` checks `landmarkAt` the top FIRST
(`pkLandmark`, tier 0), even offline.  Only places whose cells are read can be found by `--search`; `--near` reads (fetches) the cells round the position first.  The name of
the command avoids `places/`, which is to go.  Activity naming (tier 1 at 0.7 km and the shapes) is next and will use `landmarkAt` the turning point the same way.
On the author's database (a copy): `--near -70.364,-33.344` lists "Estero de la Yerba Loca" first; as a landmark it names 3 climbs whose tops are within 1 km.

**Activities are named (2026-11-05)**: `names/activity.nim` (rules, pure pieces tested apart; `nameActivity(names, lons, lats)` -> start place and name),
`importer/002-names.sql` (`activity.start_place`, `activity.name`: null = not named yet, "" = nothing to say / `--offline`), `importer/naming.nim`
(`ensureActivityNames`: every activity with a null name, in start order) run at the END of every `nch import` (so the names are decided in the run that imports;
a DownloadError says why and the activities are named by the next import).  Forms: "<dest> and back", "to <dest>", "loop via <feature>", "around <feature>",
"at <start>" for a local ride; the start place is the nearest populated place within 5 km, "near ..." to 20 km.  Landmarks first, then anything within 700 m of the
turning point, then within half the distance out (at least 1.5 km), kinds in order (town, section, park, lake, range, farm/bridge).  `nch list -v` shows `place`
(the start) and `name`.  On the author's real database (a copy): 1,650 activities, 1,115 with positions; the rest ("" start and name) have none; "Providencia" is the
start of 1,051; "Corral Quemado and back" 72, "Farellones and back" 42, "El Toyo and back" 35; 21 s the first time (Argentina and Britain fetched).
**Mistake caught**: the import command tests built `Globals` without `offline`, so the new naming step fetched `US.zip` (71 MB) into the real cache; removed; every
Globals in the tests now says `offline: true`.  **Left**: `places/`, `activity.place_id` and the importer's call to `placeAt` are unused by the display now; remove them
(and the country fallback in `countryAt`) next.

**`places/` is gone (2026-11-05)**: the carried list of towns and cities (`cities.tsv.gz`, `data.nim`, `seed.nim`, `tools/makecities.nim`, `names/place.nim`, the `nchSmallPlaces`
test flag, the tests of the list, the country fallback for the sea in `countryAt`, the import's `placeAt`/`place_id`) is deleted.  Starts and names come from the downloaded
GeoNames cells only.  The `place` table and `activity.place_id` STAY in the schema, empty and unused (`places/002-empty.sql` deletes the rows from databases that had them):
`place_id` has a foreign key and SQLite cannot drop such a column without rebuilding `activity`; both can go with the next rebuild of that table.  NOTICE now says GeoNames data
are downloaded.  Sea positions have no country.

**First squash of the schema (2026-11-05)**: every module's fragments are now one `001-schema.sql` with the final schema (see "squashing" in AGENTS.md for the rule: only while
the author alone has a database).  Gone: the `places` module (list, `place` table, `activity.place_id` and its index), `names/002` to `004` (`name_source` never exists),
`climbs/002` to `005` (`kind` and `name_checked` never exist), `importer/002`.  `activity` has `start_place` and `name`; `sector` has `name` and `manual`
(`manual in (0, 1)` now checked).  Checked first: a database built from the old fragments and one from the squashed files have the same tables, columns, indexes and foreign keys
except `place`, `activity.place_id`, its foreign key and `activity_place` (52 of 54 tables identical, the 2 differ only in those).  The author starts from zero:
`nch empty --all -f` (a copy of the old database file kept first), then `nch user --edit default --fthr N`, the models, and `nch import`.  An old database is refused with
"run `nch empty --all -f` and import again".  The test migrations of the old fragments are gone (nothing to migrate); the fragment names and count are in `tests/db/test_store.nim`.

**`empty --downloads` replaces `empty --names` (2026-11-05)**: it deletes the downloaded files (the whole `data/` part of the cache) and nothing in the database: the
tables read from them (`country`, `coverage`, `feature`) stay, and so do the names on climbs and activities, because those are copies, not links.  It needs no -f (the files
are fetched again when a new cell needs them), like `--cache`; it combines with the others (`--all` stands alone or with `--downloads` and `--cache`).  Reason: the files are
the only big part; deleting the tables too would gain nothing, as the copied names would not change; to make everything again from newer GeoNames data, `empty --all -f` and
import again (about 1.5 minutes).  `--downloads` also covers the height tiles when they come.  `countNames`, `clearNames` and `NameCounts` are gone (nothing used them).

**`nch list --name` and `--start` (2026-11-05)**: criteria on the text made at import.  `--name TEXT...` finds the text anywhere in `activity.name`, `--start TEXT...` in
`activity.start_place`; several words (or comma-separated) are alternatives; "none" is no name/start (null or ""); `latest` / `previous` mean the same WHOLE name/start place
as that activity (resolved in `resolve`, like `--sport`).  Case and accents are ignored in SQL by turning the typed text into a `glob` pattern in which each letter is a class
of its forms (`selection/fold.nim`: "arrayan" finds "El Arrayán", "ñuñoa" finds "Nunoa"); no schema change.  Nim 2.4 quirk met: `runes` on a constant string crashes (copy it to a
`let` first).  `-v` help now says it shows the start place and the name.  Not done: the same filters for the other commands that take criteria (none do yet).

**`nch list --path`, and the `file` column is `path` (2026-11-05)**: `--path TEXT...` finds the text (case and accents ignored, as `--name`) in the file's name or in ANY path the
file was seen at (`seen_file`; a copy has two); alternatives, commas; no `none`/`latest`/`previous` for it.  `-v` calls the last column `path`.

**`nch list --invert` (2026-11-05)**: the activities that do NOT meet the criteria taken together (not (a and b and c)), including those where a value is not recorded (the SQL
is `not coalesce((1 and ...), 0)`, so an unknown counts as no match).  `latest` and `previous` are found before inverting (`withoutLatest` clears `invert`); `--newest` and `--oldest`
apply after; it needs a real criterion to invert (`hasFilter`: not the users, the limits or the display); counts as a criterion for `--show`.  A per-criterion `--not` was the
alternative (kept out: "not this OR that" cannot be said with it, and "everything except X" is `--name X --invert`).

**OPEN QUESTION (the author, 2026-11-05): should `nch list --users A B C` exist?**  The global `--user NAME` already says whose data a command works on.  `--users` lets one listing (and so
one selection) hold activities of several users, which is why a selection can point at other users' activities, and every command that works on "the selection" has to decide
what to do with those that are not the current user's (`delete` deletes only the current user's and says how many it left; `climbs` shows the ranks among everyone anyway).  Keeping
it costs that complication; removing it makes a selection one user's, and comparing users would be done another way (the climbs already rank everyone's efforts).  Not decided.

**`nch delete` (2026-11-05)**: new module `delete/` (`remove.nim`: `planDelete`, `deleteActivities`; `command.nim`).  Deletes the CURRENT USER's activities in the selection (others' in the selection
are left alone and counted in the message), with everything that hangs off them (cascade: coords, route, segments, heart rate, impulses, efforts, climbs_done, the selection rows); the
climbs (sectors) and their names stay.  A file left with no activity is FORGOTTEN too (its row and the `seen_file` paths), so importing the folder again brings the activities back
(the author's choice).  A file with several activities stays until the last goes.  `-f` to confirm, 5 s countdown on a terminal.  **Idea, not built**: `exclude` would delete the
activities but KEEP the file record, so the import skips the file for good (a bad recording, a ride that is not yours).

**`nch delete` shows its progress (2026-11-05)**: deleting costs about 9 ms for a ride with a track and about 0.1 ms for an activity with none (5 rides 0.05 s, 500 activities 4.6 s, 1,381 mostly
rides 12.7 s), so the activities go in chunks of 25 (still one transaction) and, after the countdown, the same live display as the import and the climbs draws two lines, the first plain with the
word in bold, the second the counts in RED joined by grey dots (`deleting 340 / 1,381 activities` / `activities 340 · files 120`); nothing is drawn if it takes less than 150 ms; the last frame
stays on the screen, then the "done:" line.  A file is forgotten as soon as its last selected activity goes.  Checked under a pseudo-terminal: bold, red and grey codes, no green.

**Climbs: a ride that stops short makes a climb of its own; retiring; the duplicates report (2026-11-05)**.  The author's Farellones sector had ONE effort: climbs are worked out in
start order, the oldest ride (2017-03-03) went furthest and defined the sector (16.7 km, +1,211 m), and every later ride found a climb that overlapped it (14.0 to 15.1 km) and stopped
1.5 to 2.5 km of road short of its finish gate, so it earned no effort and was thrown away as "a repeat".  choochoo does exactly the same (`DISTINCT_CLIMB = 0.5`, the later climb is deleted):
the limitation is inherited, not a porting error.  Tried on the author's 1,108 rides (scratch copies): shortest-first order gains little (+69 efforts); the rule below finds 61% more
efforts.  **Rule (`algorithmVersion` 2)**: a climb found on a ride is "the same again" only if the ride EARNED AN EFFORT on that stored sector (a sector made from this ride counts, so laps
are not new climbs); otherwise it is a sector of its own, made at once (the author does not want to wait for votes: anyone riding to Farellones wants to see that climb) and matched to the
earlier rides.  On the real rides: 138 sectors / 2,661 efforts become 179 / 4,295 (rebuild: `nch empty --sectors -f`, then `nch climbs`, 32 s).  Known: a longer ride after a shorter one
crosses the short climb's gates and makes no sector (the common part is the sector; pinned by a test).
**Never delete a climb**, but **retire**: `sector.retired` (`climbs/002-retired.sql`); `nch sector --edit NAME --retire` / `--unretire` (one at a time), `--retired` lists them.  A retired climb
is hidden from `nch climbs` and `nch sector` but keeps its efforts and its place in the (n/m) numbering (so the gap shows: the author's wish), still takes the efforts of new rides and still counts
as stored (or the next short ride would make it again).  The lists say how many are hidden.  `nch sector --duplicates` groups the climbs that largely overlap (`isRepeat`: more than half of each
within 25 m of the other; the group can be a chain), the most ridden first, and offers `hide:` only for a climb that directly overlaps a MORE RIDDEN one (the author's 16.7 km Farellones
climb, one effort, is offered: the report decides nothing).  On the real rides: 44 suggestions among 179 climbs, ten of them in the Farellones road's chain (16.7 km down to 2.8 km).
**Ideas kept for later**: candidate climbs that need votes before they are real (rejected for now: delays the first sight of a climb), overlap-first discovery of segments (the bigger project:
stretches ridden by many rides; also for non-climb segments), `--retire` for all the suggested at once, near-miss tools (how far along a sector each ride got) and drawing sectors on the map.

**`nch list --climb TEXT...` (2026-11-05)**: the activities that have an effort on a climb whose name AS SHOWN ("Farellones (2/3)", retired climbs too) contains the text, case and accents ignored
(`fold.nim`: `foldText` in the program, `foldGlob` in SQL, one letter table).  The names are turned into sector ids when the command runs (`shownNames`), the SQL asks for an effort on them; no match
is an error.  It composes with the others: `--climb "corral quemado (2/9)" --save`, then `nch climbs`, `nch heatmap --web`, `nch delete`.  Real rides: `--climb farellones` finds 10, `--climb "farellones (1/3)"`
the one 98 km ride of 2017-03-03.
**Next, for a user who wants to plot and compare (the author, 2026-11-05)**: (1) `nch sector --efforts NAME`: each ride on a climb (date, name, time, rank); (2) `nch heatmap --climbs`: draw the climbs
(named, or those the selected rides rode) over the rides, in another colour, which also shows where rides turn round compared with a climb's finish; (3) an elevation profile of a climb; (4) **a cross-section
comparison of rides up a climb: plot the efforts against distance along the climb and show how each leads or lags the others (time gap by distance)**.  Also the near-miss report (how far along a climb each ride got).

**One standard description of an activity and of a climb (the author, 2026-11-05)**: `importer/describe.nim` and `climbs/describe.nim` (each module says its own things; the number formats are in `ui/units.nim`; see AGENTS.md).  Applied to: the `nch list` table (columns `start`, `sport`, `distance`, `active`,
`place / name`, `path`; the position coordinates are no longer shown, "no GPS" is said in the place/name column with -v), the `previous:` / `latest:` lines, the heading and the climbs of `nch climbs`
(the climb first, then `at 1.7km` and how it went), `climbs --sectors`, `nch sector`, `--duplicates`, the landmark lists (`0.7km`).  The columns of the climb tables are now name, cat, length, gain, gradient.
`nch list` shows the place and the name in every listing (it read them only with -v).  Not changed: messages that are not a description (the countdown "in 5 s", the help texts).

**WHERE WE STOPPED (2026-11-05, the author is changing editor)**: exploring the data as a user would.  Done in this stretch: `list --climb`, the standard descriptions (`importer/describe.nim`,
`climbs/describe.nim`, `ui/units.nim`), `nch delete`, retiring climbs, `--duplicates`, `--invert`, `--name/--start/--path`.  **Pending, not built**: `--efforts NAME` (the rides on one climb, best first, with `--by date`),
`heatmap --climbs`, an elevation profile of a climb, the lead/lag cross-section comparison, the near-miss report, `exclude`, retire-all.
**An open confusion to settle first**: the user sees both "climbs" and "sectors" (`nch climbs`, `nch sector`, `climbs --sectors`).  Proposal (1), liked in principle: for the user climbs are climbs; "sector" stays the table
name inside (where other kinds, e.g. segments from overlapping rides, will be added later with their own command); fold `nch sector`'s modes into `nch climbs` (`--all` for `--sectors`, `--edit NAME --rename/--auto/--retire/--unretire`,
`--retired`, `--duplicates`, `--efforts NAME`) and drop `nch sector`.  But the author thinks the confusion is DEEPER ("we need to look at fundamentals and maybe change very basic ideas"): to be discussed before any rename.

**THE SHAPE OF THE COMMANDS (the author's theory, agreed 2026-11-05; the guide is in AGENTS.md)**.  Plural commands for the types in the database, a common grammar, the selection as the default for activities, `--all`
for everything, singular for what is outside, `cache` and `db` in place of `empty`.  **Steps** (each a commit, tests and help updated, nothing kept for compatibility):
1. `climbs` takes over `sector` (`--all` for `--sectors`; `--edit NAME` with `--rename/--auto/--retire/--unretire`; `--retired`; `--duplicates`); `nch sector` goes.  **DONE 2026-11-05** (`sector/` is gone, its code is `climbs/params.nim`, `climbs/edit.nim`; `--all` lists with a `manual` mark; `--user` is allowed on `climbs`).
2. `list` becomes `activities` (`--select` for `--save`; no arguments = the selection, `--all` = all; `--show` goes), `delete` becomes `activities --delete`, `import` becomes `activities --import`; `--users` goes.
3. `user`, `model`, `landmark` become `users`, `models`, `landmarks`; `--remove` becomes `--delete`.
4. `cache` and `db` replace `empty`: `cache` alone lists the kinds and sizes (downloads, system, geojson, csv, html ...), `cache --delete KIND`; `db` alone says where and how big, `db --delete`;
   `empty --user NAME` is `activities --all --delete` (that user), `empty --sectors` is `climbs --delete --all` (only with `--all`: a reset); `empty` goes.
Later: `--efforts NAME` on `climbs` (the rides on one climb), `heatmap --climbs`, the elevation profile, the lead/lag comparison, the near-miss report, `exclude`.  "spatial" in the old plan meant the height-correction data (not yet).

**Step 2 of the command shape is done (2026-11-05):** `list` is `activities` (no criteria = the selection; criteria or `--all` search all; `--select`; `--delete [-f]`; `--import PATH... [-q] [--slow] [-j N]`), and `import`, `list`, `delete` are gone from the dispatcher (`importer/run.nim` and `delete/` are libraries now).  **Step 3 is done too:** `users`, `models`, `landmarks` (`--remove` is `--delete`; `landmarks --delete` needs `-f` as well).  **Step 4 is done too:** `cache` (no arguments: kinds, counts, sizes; `--delete KIND...` or `all`; no -f) and `db` (path and size; `--delete -f`) replace `empty`; `climbs --all --delete -f` (new) and `activities --all --delete -f` do the rest.  The command shape is finished.  **Second squash (2026-11-05): all tables strict, incremental auto-vacuum** (see AGENTS.md).  Next: the later list.

**Country outlines are Natural Earth's now (2026-11-06)**: `download/sources.nim` `naturalEarthCountries` (a shapefile zip of 0.8 MB, public domain, all 242 valid for GEOS); `names/countries.nim` loads it through SpatiaLite's VirtualShape; "which countries are here" is asked of a QUARTER-DEGREE CELL (`countriesOfCell`, table `country_cell`, `names/002-country-cells.sql`, which also forgets the old GeoNames outlines in an existing database): worked out once with `Intersects`, then a lookup.  The hand-written point-in-polygon code is gone (`outlines.nim` is `countryinfo.nim`).  Measured: SQL `Contains` costs 1.3 ms a call (GEOS rebuilds the polygon), which is why it is per cell and not per point.

**Maps and layers: a design under discussion (2026-11-06), in `MAP-LAYERS.md`** (nothing built; the author is thinking): `heatmap` becomes `map`; GeoJSON files are layers with logical properties only and the page (Leaflet) decides the look; each layer-making command (`activities`, `climbs`, `landmarks`) writes its own layer; an index of layers in the database (`layers` command, `--layer NAME`) with internal selection snapshots; plots would share the index with a second format.

**Mutable names, FIXED for the numbering (2026-11-06): a shared climb name carries a kept number as a subscript, `Farellones₃` (`sector.name_n`, `climbs/002-name-number.sql`, `climbs/ordinal.nim`); no "/m"; typed `Farellones₃`, `Farellones 3` or `Farellones3` (`ordinalForms`), also in `--name` and `activities --climb`.  Left: a name that is renamed away from, then reused by a new climb, can reuse the highest number; the names themselves (from GeoNames or by hand) can still be changed.  Original note (raised by the review in `MAP-LAYERS.md`):** a climb's displayed name `Farellones (2/3)` is made at display time (the `(n/m)` rank among climbs sharing a name), so it changes when climbs are found, retired or renamed; anything that remembers a name can point at something else.  The author is questioning mutable names and wants a stable handle for climbs (and for what else is named?) decided, whatever happens to the map.  Not yet discussed in detail.  The map/layers design is on hold ("too complex for now").

**The map (2026-11-06): DONE** as in AGENTS.md ("the map and its addresses"): `heatmap` is `map`, with `bits`/`check` in the address, the climbs in the same file, proquint file names.  Not done: labels, a legend, landmarks on the map, the page's palette from `palette.nim`, a plot command.  The layer ideas in `MAP-LAYERS.md` are set aside.

**Climb profile (2026-11-06): every 5 m, NOT smoothed** (`climbs/profile.nim`, algorithm version 3): the device's altitude is barometric and clean, and the old choochoo smoothed only terrain-model heights (a spline, s = 3 per point), never barometric ones.  Measured on the author's rides (scratch builds): at the same 50 m window the step (10 m vs 5 m) changes little (179 vs 183 sectors); the window is the lever (25 m: 192 sectors, 13% more efforts); no filtering at 5 m: 184 sectors, the same 4 HC climbs.  **When a terrain model (SRTM) is added, smooth ITS heights** (`smoothed` is there for that).  Not explained: the old Python found one climb from the start of El Arrayan 11 to the end of Farellones 3 (30 km, +1,430 m on the ride of 2022-01-29); nimchoo's detector, with the same phi 0.7, scores the 15 km part higher (1.20 vs 1.05) and splits it; the whole wins only with phi <= 0.4, or with different elevation data, or a different phi in the old database.  Rebuild after a change: `nch climbs --all --delete -f`.

**The map's look is in the source now (2026-11-06)**: three templates (`map/page.html`, `page.css`, `page-style.json`), see AGENTS.md.  Next ideas: labels, a legend, rules by property in the style file (colour by sport or year), landmarks.

**PENDING, in priority order (triage 2026-11-06; the author's notes in brackets).**
1. **Naming is slow, and the author wants to understand it first.**  After the last download `activities --import` names every activity: 11 s for 1,112 (measured on a copy, 2026-11-06): reading the routes 4.6 s (6.2 million `coords` rows read one at a time and parsed from text), `nameActivity` 6.2 s (not yet broken down).  Nothing is shown meanwhile.  Ideas: a progress line (cheap), reading positions in bigger pieces or from the stored `route`, and finding what is slow in `nameActivity`.  Go through how naming works with the author first.
2. **Shell completion script** (author asked to add it): generated from the `Spec` option tables in `cli/args.nim` (`nch --completions bash`), command names and options first; values (users, sports, climb names) later by calling `nch`.  `std/parseopt` has none; `cligen` unchecked.
3. **The later list**: `heatmap --climbs`, the elevation profile of a climb, the lead/lag cross-section comparison, the near-miss report, `exclude`, retire-all (how to choose which climbs to retire "can come later"), and the "climbs vs sectors" question.
4. **Revisit how the selection is used in `climbs`.**  The author is no longer sure the rule "the selection chooses the climbs, never the attempts" is right (*"maybe i was wrong"*); I had built it that way (`climbs/attempts.nim`: `selectedClimbs`, all of the user's attempts counted).  Settle this before more is added to `climbs`.  Ongoing with it: **blue for the selection in `climbs`** (candidates: `-v` attempts of selected rides; the `latest`/`rank` cells when the latest attempt is of a selected ride).  `latest` = the user's most recent attempt (by ride start) with its date; `rank` = its personal rank.
5. **Low priority** (*"i don't care much about logs"*): the log's `saved` word is green for every use, the selection's included.
Decided: the flag stays `--import` (not `--ingest`).

**DONE 2026-11-06 (after the pause):** `climbs` shows a summary row a climb (attempts, best, latest, personal rank), `-v` lists the attempts, `--everyone` swaps to the leaderboard (never both ranks), `--name TEXT...` picks climbs by name (replaces the idea of `--efforts`), `--all` is purely climbs; the selection chooses climbs, never attempts (`climbs/attempts.nim`).  `activities --import` selects what it added (nothing new: the selection stays).  The paragraph below is from before.

**Colour of the selection (2026-11-06): it is now BLUE** (a light blue, `\e[38;5;111m`, `#4dabf7`; a sixth palette colour, `ui/palette.nim`), as in the Claude Code interface; yellow is only a warning again.  Open: blue for the selection in `nch climbs`.  (Was: yellow means "selected" (the `activities` rows in the selection, `N match selected`, the calendar's selected days, the import's `selected ...` line, `saved N activities as the selection`).  `nch climbs` has none yet: the author agrees it probably needs some but does not yet know what (candidates: with `-v` the attempts of selected rides; in the summary row the `latest`/`rank` cells when the latest attempt is of a selected ride).  Also open: the log's `saved` word is green for every use, the selection's included.

**PAUSED (2026-11-05, the author is thinking).**  Everything is committed and pushed (main).  The database at ~/.local/share/nch/nch.db is a HALF-BUILT import (stopped on request): run `nch db --delete -f`, then re-import (~/fit/bike/*; a copy of the old one is in the scratchpad, not needed).  Next candidate: `climbs --efforts NAME` (NAME = the climb as `climbs --all` shows it, "(n/m)" included; best first, `--by date`).  Open questions for the author: (1) whose rides by default (the user's, with `--all` for everyone's)? (2) ignore the selection or use it?  Then `heatmap --climbs`, elevation profile, lead/lag comparison, near-miss report, `exclude`, retire-all; and the "climbs vs sectors" question.

- tried 2026-11-06 and dropped: auto-retire of duplicates (`--duplicates --retire/--unretire`): the rule retired long climbs into shorter near copies (Farellones into El Medio); would need 'only into one at least as big'. The report keeps the unique counts (against direct near copies).

## From the first review to the segments, by date (2026-11-08 to 2026-12-16)

### Stretches of riding (2026-11-08, REVIEW.md class A)

**Problem.** `climbs/work.nim` read all of an activity's positions as one line, though `overPaths` wants one stretch with
continuous time: 1,666 of 4,569 efforts in the author's database crossed a gap between timer segments (`nimble invariants`).
Timer segments are not the right unit: the author's 1,112 rides had 57,035 of them, because the Garmin pauses the timer by
itself (`timer_trigger` = auto) whenever the rider slows down.  Of 55,171 gaps, 55,017 were auto/auto and 98% moved under
20 m, but 40 auto-pauses ended 100 m or more away (a GPS jump, or a car or train: one was 5 km in 6 hours).

**Decision (the author).**  A gap joins two timer segments into one *stretch* (the `segment` table now holds stretches) when
both ends were the device's own (`trAuto`) and the rider moved under 30 m, however long the pause (a drink stop on a climb
is 2 to 13 minutes), or the gap was under 30 s at under 15 m/s (the timer blinked off while the rider carried on).  A timer
stopped by hand, or not said to be stopped by the device, always separates ("allowing the user to mark things as
separate"); a restart by hand after an auto stop is judged like any other (added the same day, below).  A
time limit on the distance branch was tried and dropped: it would have split 9 of the 14 efforts on the Farellones climbs,
all of whose gaps moved 13 m or less.  An effort's time stays gate to gate, stops included (a rider who does not stop earns
the faster time), as the author settled on 2026-11-04.  Rule: `importer/stretch.nim` (pure, `joinable`); applied in
`extract.nim` after `cover`; read by `importer/track.nim` (`readTrack`: positions by stretch, no flat view), used by
`climbs/work.nim` for matching, detecting and matching new sectors (algorithm version 4).

**Result (rebuilt the same day).** First with every manual trigger separating: 2,266 stretches (57,035 - 54,769
joinable gaps: as predicted from the gaps), all 12 invariants held, 187 climbs and 4,532 efforts (before: 184 and 4,569),
but one Farellones ride, whose timer was restarted by hand 97 s after an auto-pause, was split: it lost its effort on the
whole climb and made a climb of the upper 6 km (Farellones 4, 9.2%, 8 efforts).  97 gaps in the rides are an auto stop
and a manual restart (72 moved under 20 m), and a manual stop is never followed by an automatic restart, so the author
decided that a **restart by hand after an auto stop joins** (judged by distance and speed like any other); a stop by
hand still separates.  Final: 99.4% of the 55,171 gaps join (54,847), 2,188 stretches, 183 climbs, 4,493 efforts, all
invariants hold, Farellones 1 to 3 as before the change (1, 2 and 11 efforts, 14 in all, 11 rides) and no Farellones 4.

### Foreign keys have indexes (2026-11-08, REVIEW.md class C)

`tests/db/test_schema.nim` (every foreign-key column is the first column of some index, from `pragma foreign_key_list` and
`index_list`) found five that were not: `effort.activity_id`, `country_cell.country`, `impulse.model_id`,
`seen_file.file_id`, `selection.activity_id`.  SQLite does not index a foreign key by itself, so deleting an activity (or any
`activity_id in (...)`) scanned those tables.  Each module got a new fragment with its index (fragments are appended, never
edited; a later squash can merge them), and the test is part of `tests/all.nim`.  Still open: the `explain query plan` test
that flags scans of big tables (TODO step 7, once queries go through the typed layer).

### One bad fix cannot download the world (2026-11-08, REVIEW.md class B)

A box of more than 4,000 quarter-degree cells made `names/lookup.nim` take `allCountries()`: every country's GeoNames file
(~250 zips) for one wild position.  The author's point: the positions were used all together, and a trip's stretches are
far apart anyway; look at each stretch of riding in turn.  A stretch is continuous (the join rule lets no jump across a
pause in), so a spread over `maxSpanDeg` = 5 degrees (about 550 km) inside one can only be a bad fix.  The widest of the
1,429 stretches with positions in the author's database is 1.01 degrees, so the limit refuses nothing real.

Now `prepare` says `rdTooWide` when the *box* (positions plus margin) is wider than that, before anything is fetched (the
all-countries fallback and `maxCells` are deleted).  The box, not the positions: a first version tested the spread of the
positions, and a test found the hole: a bad fix at the end of a route makes it "one way" to there, and the destination search
is a single point with a radius of half the way to it (8,500 km), so it hung.  `nameActivity` takes the route by stretch
(`routeParts` replaces `routePoints`) and looks for the place along the route one stretch at a time: only the bad stretch
is left out.  Every search refused is a **GPS error** (the author's word, as that is what they mostly are): counted per
activity (`Named.gpsErrors`, with the file), logged as a warn advisory for each activity, and said in the line that ends
the naming ("named 1,112 activities: 900 with a name, ...; 3 GPS errors") and in the log's `done` line.  A climb is inside
one stretch, so it is refused as a whole (not counted).  Not done: a stretch across the date line is refused; a ride whose
farthest point is over about 500 km from the start gets no destination name (the radius makes the box too wide).  Result:
all 1,112 names and start places are the same after naming again from scratch.  Tests: wide positions and wide radii fetch
nothing; a route with one bad stretch costs the same downloads as without it; the count and the file reach `Named`.
Cleaning at import is in TODO.md.

### Running the web server's worker (2026-11-08, REVIEW.md class D)

The server read all of the worker's stdout, then all of its stderr, then waited with a timeout: a worker that filled the
stderr pipe deadlocked, a hung one was never stopped, and the single-threaded loop stood still for every other request
while one page was made.  Now `child.nim` is the one way to run a child (both outputs read as they come with `poll`, a
time limit, then a kill; what the child had written is kept), `childasync.nim` does the same waiting with `sleepAsync`
between looks at the pipes, and `serve/workers.nim` runs the server's workers: requests for the same page (the same
arguments) share one run, at most four run at once (the rest wait), and a worker is stopped after 120 s with a message.
`handler.nim` is in two steps round the worker (`begin`: decide and say which worker; `finish`: make the reply from its
result), and `server.nim` awaits the worker in between, so other requests (files, other pages) are answered meanwhile.

The author's point: the server should serve several requests at once.  Threads were not needed for that: the slow thing
is a child process, and one event loop can wait for many children (threads would only have waited too, and needed locks
on the log and the config).  The loop looks at the pipes every 15 ms.  Tests: a child that fills one or both pipes, a
hung child, a child that closes its outputs and carries on, three children at once take the time of one, the loop's timer
keeps firing, sharing, the limit, the timeout.

### A cached map knows what it was made from (2026-11-08, REVIEW.md class E)

The map's file was keyed only by the activities (`bits`, `check`), but it also shows routes, climbs and their names, and
is written by one version of the program.  Renaming a climb left the old map in place (shown on a copy of the author's
database: 5.4 s to make, 0.03 s from the cache, so the cache stays).  Options were: a key in the file (chosen), a key in
the file name as `ff` has it (stale files pile up, and the address would have to carry the key), and change counters kept
by triggers (more schema, and no help with the code version).
* The file name is as before (command and a hash of the request, which includes the activities).  The file's header now
  also holds `nch.inputs`: `cache.inputsKey(code, [(owner, key)...])`, where `code` is the build's commit and the
  tolerance, and each owner gives the key of the data it supplied: the activities' content (`selection.contentKey`),
  their routes (`importer/keys.routesKey`: id, size and points, because reading the lines is the slow part), and the
  climbs as read (`lines.climbsKey`: a hash of the features written, so nothing shown can be left out).  A file whose
  inputs differ is made again in place.
* `check` stays: it checks the *address* (an old link after a rebuild), which the inputs key cannot do, and it must not
  hold the climbs or a rename would break links.
* Cost: a cached hit takes 0.17 s (was 0.03 s): the climbs are brought up to date and read each time.  A new commit
  makes every map again once.  `ff` keeps its own scheme (key in the name), which is correct; it can move onto
  `inputsKey` later.  When packages exist (step 8) each package offers its key and the list of a command's inputs is made
  from its declared dependencies.

### One list of commands (2026-11-08, REVIEW.md class F)

`commandNames` (a list of strings in `cli/common.nim`) was one of four copies of "what the commands are": the usage text,
the `dispatch` case, that list, and the string each module logged under.  It had `import`, which is not a command
(CLAUDE.md: imports are `nch activities --import`), and had lacked `landmarks`; the modules logged `user` and `landmark`
where the commands are `users` and `landmarks`, so `nch log users` found nothing.
* `cli/catalog.nim` has the enum `Command` (its string value is the name) and a summary for each.  The usage list is made
  from it, `dispatch` is a `case` over it with no `else` (a command that is not run does not compile), the log's filter
  takes its names from it, and `log()` takes a `Command`, not a string: a log line can only name a real command.
  (The module is not called `commands`: the structure test treats every import of `.../command*` as a command module.)
* `import` is gone as a log word: the importer logs as `activities`.  So `nch log activities failed --last` is the
  hint after an import; it shows the *latest run of `activities`*, which is the import only until another `activities`
  command is run (a listing is a run too).  A way round it is a run id in the log, or filtering on the event alone.
* Not derived yet: the server's `commandRules` (a test checks that its names are commands; its options move into
  the command's definition with step 9), and the `nch map` style prefixes of messages.

### One table of base-type facts (2026-11-08, REVIEW.md class G)

A bool whose byte was the "not recorded" marker (0xFF) read as `true`: `decode.interpret` handled `tkBool` before the
bad-value check that every other type met.  Behind it, the facts about a base type (size, signedness, marker) were in
three `case` statements, "is this the marker" was written three ways (`isBad`, `isBadInt`, `floatKind`), and there were
two functions called `baseTypeOf` (from the definition's byte, from the profile's name).
* `fit/basetype.nim` has one table (`facts`, an array indexed by `BaseType`, so a new type that lacks an entry does not
  compile): size, kind of number, marker.  `size`, `isSigned` and `invalid` read it.  `elementKind` says whether an
  element is a value, the marker, or (floats) a NaN or infinity, and every path (bool, scaled and unscaled integers,
  floats, accumulated fields) asks it before interpreting; `isBad` is built on it.  `baseTypeFromByte` and
  `baseTypeFromName` replace the two `baseTypeOf`.
* Now: a bool that is 255 (or all 255) is left out of the record; an isolated 255 in an array stays 255, as for numbers.
  The 26 sample files give the same CSV as the SDK before and after (`nimble csvreport`), so none of them has such a bool.

### A limit applies to what arrives (2026-11-08, REVIEW.md class H)

Two limits were checked against a claim, or after everything had been read: a zip entry's declared size (then zippy
inflated all of it into memory before the length was compared), and a download's `Content-Length` (checked by a `HEAD`
request and again after `httpclient` had the whole body in memory).
* **Downloads:** `fetch.checkProgress` is called from `httpclient`'s progress callback and stops the download with
  `TooBig` once more than the source's `maxBytes` has come.  `httpclient` reports at most once a second, so what has
  arrived can pass the limit by up to a second of the link's speed: the memory is bounded, not exact.  The test runs a
  paced server on the loopback (a fast one finishes before the first report) and checks that 50 MB offered is stopped
  early, whether or not the length was announced.
* **Zips:** zippy has no way to stop at a size (its buffer grows as the output does; no maximum is taken).  The
  options were an inflate of our own with a cap, a patched copy of zippy's, leaving it, `unzip -p` to a file (a new
  dependency), and a child process.  Chosen: the child.  `zipchild.nim` runs this program as
  `nch --inflate IN OUT LIMIT`; the child limits its own address space (`RLIMIT_AS`: three times the limit, for zippy's
  doubling, and 512 MB for the program) and inflates; an entry that runs away ends the child, and the caller says "zip
  entry too large".  The caller passes an `Inflater` to `extractEntry`/`readEntry`; `realEnv()` has one (so the
  downloaded zips, GeoNames and Natural Earth, go through it), and without one the entry is inflated in the process
  as before (xlsx, tests).  The child writes its result to a file, but zippy still builds it in memory first, so this
  is a ceiling and not a stream.  A 150 MB entry of zeros with a header claiming 1000 bytes is refused in the test.
* Reported to zippy (draft in the session scratchpad: an optional `maxSize` for `uncompress`); if it is taken, the
  child can go and the limit be a parameter.

### A failure is never stored as a result (2026-11-08, REVIEW.md class J)

The stored route of a climb was parsed in three places (`climbs/naming.nim`, `work.nim`, `duplicates.nim`), each
returning an empty route on any problem.  In naming, an empty route meant "no name near", which was stored (`name = ''`
is "looked at, none near") and never looked at again: a parsing bug or a damaged route would have marked a climb
unnameable for good.  In `work.nim` an empty route would have stored "no efforts" for every ride.
* `match.parseLineString` is the one reader: `Option[Path]`, none for anything that is not a route (no brackets, fewer
  than two points, a point without two finite numbers).
* Naming leaves a damaged climb's name null (so it is tried again) and says so: `Named.damaged`, a warning on the
  screen and in the log.  `work` and `duplicates` raise a `StoreError` that names the climb and says how to rebuild.
* The other `except ValueError: discard` sites were read one by one.  Those reading a row of our own database now raise
  `StoreError` (the start position of an activity, the threshold heart rate in two places, a feature row in a lookup).
  Those that read what a person typed (`parseFthr`, a landmark position, `ordinalForms`) answer none, by design, and
  the readers of downloaded text files (`parseCountryInfo`, the GeoNames line) skip a bad line, also by design (the file
  is not ours); a changed format there would drop lines quietly, which is a risk noted and not handled.
* Most of these guards exist because every column is read as a string and parsed in Nim; typed access (plan step 7)
  will remove them.  The route is text from SpatiaLite (`AsText`), so its parser stays unless the points are asked for directly.

### One way to write a file (2026-11-08, REVIEW.md class K)

Files were written to `NAME.part` and renamed in four places (`serve/pages.writeAtomic`, `bundle/unpack` twice,
`download/fetch`), all with the same fixed temporary name: two writers of one file (two web workers, two `nch`
processes) shared it, and one could rename the other's half-written text or find it gone.  `unpack` also caught
`Exception`, which hides bugs.
* `atomic.nim` has the one `writeAtomic`: the temporary name is the target's plus the process id and a nanosecond
  clock, the temporary is removed if anything fails, and the one `except Exception` left is the wrapper for `moveFile`
  (declared to raise anything).  `pages` no longer defines it; `map`, `ff`, `unpack` and `fetch` use it.
* Test: four threads write one file 60 times each while a reader checks that it is always one writer's text, whole.
  Not done: other writers of files (the log, the database) are not these.

### Corrupt input never reaches a Defect (2026-11-08, REVIEW.md class L)

Each case of the review was checked with a test before it was fixed.  Confirmed and fixed:
* **A huge `date_time`**: a field can be declared wider than 32 bits, and then holds any number; `fitToTime` overflowed
  (`OverflowDefect`) on values near `high(int64)`, and smaller ones printed years like `+146138514303`.
  `isFitTime` (0 up to, not including, 0xFFFFFFFF) is asked first: `nch fit` shows a number that cannot be a time as the
  number, and a session start that is not one is a bad time (`ifBadTime`); `fitToTime` and `fitToUnix` assert it.
* **A timestamp of 0xFFFFFFFF**, and a time that a compressed header or a `timestamp_16` takes past 32 bits: ignored with
  `wkTimestampInvalid`, the time stays as it was (one place, `setTimestamp`).
* **A compressed timestamp with no time before it**: was a `FitError` that ended the file; now `wkCompressedNoBase`, and
  the message has no time.
* **Chained files** kept the previous file's time; it is reset at each header, as the definitions are.
* **A scale of 0** (a plain field or a component): was turned into 1 for a plain field and divided by for a component;
  now a `ProfileError`.  **Duplicates in the profile** (a type, a value name, a message, two messages with one number,
  a field, a field number) were overwritten; now a `ProfileError` that says where.  The author's Profile.xlsx has none of
  these (checked).
* Not confirmed as problems: the fuzzer (84,000 mutations) finds nothing more.  The SDK comparison is unchanged
  (26 of 26 files identical).

### The other reported bugs (2026-11-08, REVIEW.md §3.2)

Each was checked first; these were real.

* **A model name with `--`** was allowed, but the name is a part of the `ff` file names, where `--` separates options, so
  the server refused the file.  `validModelName` refuses it.
* **Two spellings of one map request.**  `map --bits` used the text as typed; the request (and so the cache file) is now
  made from the activities drawn (`encodeBits(mine)`), whatever the form of the address or the ids in it that are not
  the user's.
* **The cookie had no `Max-Age`**, so a bookmark worked only until the browser closed.  It is a year (`cookieMaxAge`).
* **`</script>` in `map-style.json`** ended the script of the page.  The page writes `</` as `<\/` in the style (still
  JSON).
* The comment on the hour bucket of the impulses said 0.03%; it is at most 0.6% (0.3% on average).
* **A country in several shapes** (`ensureCountries` took `limit 1`): the shapes with one code are now joined (`GUnion`).
  In Natural Earth 50m this is real: `AU` is three shapes (Australia, the Indian Ocean Territories, Ashmore and Cartier),
  so Australia had one of them.  A database made before this keeps the old outlines; to make them again:
  `update country set geom = null; delete from country_cell; delete from country_cell_done;` (or `nch db --delete -f`
  and import again), and the next question about a country fetches nothing and reads them from the kept download.
* Left as they are (documented): a cell near a border is decided by exact intersection with a generalised (1:50m)
  outline, so a neighbour can be missed by a few kilometres; the antimeridian is only half handled (cells wrap, outlines
  that cross it do not).
* **Text compared in different ways (class I).**  SQLite's `lower()` and `like` know only ASCII letters, so
  `--add ñuñoa` after `--add Ñuñoa` made a second landmark, `--delete` missed it, and the numbering of climbs of the same name
  (SQL) could differ from the key of the display (nim).  Now one function, `foldText` (lower case, no accents), is also
  registered in every connection as `fold()` (`db/functions.nim`); `fold.nim` moved from `selection/` to the top level
  because the database layer uses it (which also ends the cycle `climbs` and `selection`).  Used by: landmarks (same name,
  delete, order), the numbering of climbs (`ordinal.nim`) and its display key and `--edit`, the suggestions
  (`instr(fold(name), ?)`, bound: no `like` escapes), and the criteria (`instr(fold(column), 'text') > 0`, replacing the
  glob made of character classes, `foldGlob`, which is deleted).  A consequence: climbs called `Calan` and `Calán` are now
  one group (numbered `Calan₁`, `Calán₂`).  The fragment `climbs/002-name-number.sql` still says `lower(trim(..))`: a
  fragment is never edited, and it runs once on names that are then empty; the next squash drops it.

### The conventions checked against the code (2026-11-08, TODO step 5)

* `CatchableError` is no longer caught where a call's own errors are known (`child.nim`, `serve/launch.nim`,
  `map/page.nim`: `OSError`, `IOError`, `ValueError`, `JsonParsingError`); the `Exception` catches all say why (the
  library is declared to raise anything, or it is the top of the server).  `ids.nim` has `raises: []`.
* The rules were corrected, not the code, where the code was right: the two async modules cannot be `raises: []`; the
  atomic stop flag of `db/checkpointer.nim` is state like `profiling.nim`'s (and the importer has no thread-pool
  global); a test file may cover its neighbours.
* 75 exported procs had no `##`; they have one now.  Borrowed operators of a distinct type are exempt.
* The code was formatted with `nph` (52 files had drifted); keep running `nph src tests` before a commit.

### Dead code deleted (2026-11-08, TODO step 6)

Found by listing the exported names used nowhere in `src` and by the compiler's unused hints; each was read first.

* Unused: `selection/table.plural`, `selection/command.userIdOf`, `Tokenizer.bytes`.
* Used only by tests: `fit/basetype.decode` with `RawValues` (the decoder of `fit/decode.nim` replaced it; the tests
  for bad values now use `isBad`, `readInt`, `readFloat` and `decodeString`), `xlsx.readWorkbook` and `sheetNames`,
  `selectionKey` (the test says `contentKey(st, selectedIds(st))`), `describeEmpty`, `clearData`.  The three test
  conveniences that did real work (`silent()`, `importReport` with `Report`, `importFile`) moved to
  `tests/support/shims.nim`.
* `climbs/profile.smoothed` and `filtered`, with their widths: nothing used them but one noise test, which passes
  without.  The idea is in this file; the code in git.  `Effort.finishDist`, `startElev`, `finishElev`: written, never read.
* The fragment mechanism lost what no fragment used: `withReseed`, `withLegacy` (and their fields and the
  `VersionProc`), the legacy-checksum rewrite, the "made before checksums" check, and the `seed_version` column of the
  `fragment` table (nothing read it).  `withSeed` stays: the model module puts in the default model.
* Stale text: the `heatmap` examples in `cache.nim`, "used by no module" in CLAUDE.md, `nch import` in test names.

### Typed database access (2026-11-09, TODO step 7)

`tiny_sqlite` was looked at and not taken: it would be one more dependency for what is a small layer over the C
interface that `db/statement.nim` already wraps (and building it for the review was refused by the sandbox, rightly:
it is code from outside).  Our own, in stages, each with the whole suite passing:

* `db/statement.nim`: `query`, `queryOne`, `scalar`, `execute`.  A row is read into a tuple, an object or a single
  value; each field's type is the column's type; a column of another type, a NULL for a field that is not an `Option`,
  or a row of another width is a `StoreError` that names the column.  A whole number is read as a real (SQLite gives
  `0` for `coalesce(x, 0)`); a bool is 0 or 1.  An `Option` is one value, not a two-field row.  Values are bound by
  their types, **by name** (`:id` in the text, `id = 3` in the call: a macro, which makes a `?`, a name with no value
  and a value with no name compile errors when the text is a literal; decided 2026-11-09 after a first version with
  `?` for the short queries, because a swapped pair of `lon, lat` would bind silently).  A list of ids of any length is bound as one JSON array (`jsonList`, `... in (select value from
  json_each(?))`), so the sql text does not change with the list.
* `db/sqltext.nim`, the `Sql` type: text with `:names` and the values by name, pieces joined with `&`.  Binding
  refuses a name with no value, a value no name uses, a name given twice, and a `?`.  Chosen over positional `?`
  because the criteria of a listing are many conditional pieces, and named values cannot fall out of step when the
  pieces are joined in another order; and over named values in a table because the pieces each carry their own.
  `selection/criteria.nim` makes one; ranges and `--near` are now bound exactly (they were rounded to 3 and 7 decimals).
* Everything in `src/` moved (landmark, names, climbs, importer, selection, then db, user, model, delete, ff, map).
  What it found: a route SpatiaLite cannot read has a NULL `AsText`, which only some readers noticed; the listing's
  start position was a text that was a number or `''` (now two nullable reals); `foreign_key_check` gives a NULL
  rowid for a table without one (the invariant now says so).  `guard` and the `DbError` handling above the store are gone.
* The tests use the same calls (dogfooding), so every test also exercises the typed layer.  `tests/db/test_plans.nim`
  asks SQLite how each query of a file, a ride or a cell will run and fails on a table read from start to end; the
  spatial index is asked by one function, `inBox`, and these queries are consts the code and the test share.

### Packages, first round (2026-11-09, TODO step 8 of the first review)

Built as PACKAGES.md describes: `core`, the generated registry, the import checker, table ownership inferred from the
fragments, every module a package, the four directory cycles broken, every command a package (`packages/commands/*cmd`),
the extension mechanism with the import steps, the access model (SQLite's authorizer), and the fragments from the
registry with the schema-by-several-orders test.  Databases had to be made again (the landmark fragment moved into
`names`).  The second review (REVIEW.md, 2026-11-09) found that two command packages (`activities`, `users`) and the
server's list of commands hid cycles, and replaced the command layer with commands in their packages plus extension
points (TODO.md step 3).

### Fuzzing, level 1: the fuzzer shown to find a bug (2026-11-10, TODO step 1.1 to 1.3 in part)

The second review asked whether the FIT fuzzer would have found the class L bugs.  The test planned (remove a guard
in a scratch copy and see whether the default rounds report it) **cannot answer that**, for two reasons found by doing it:

* **Layered guards.**  A time is checked in the tokenizer (`setTimestamp`), in the printer (`fitText`) and in `fitToTime`'s
  assert; removing one changes nothing anyone sees.  And a field declared wider than 32 bits is printed as a plain number,
  so `fitText`'s guard is not reached by it at all.  In the importer, `extract.nim`'s `isFitTime(start)` matters only for a
  start within about 630 million seconds of `int64` max.  No variant of the removal was found in 42,000 mutations.
* **A copy of the tree compiles the real source**: `nimble.paths` holds the absolute `--path` of `src`.  The first
  experiments therefore tested the unmodified code.  (A scratch copy needs that path rewritten.)

What showed that the fuzzer works was a real bug it found in code nobody had touched: at 1,500 rounds (not at the default
60) `readActivities` died with an `OverflowDefect` at `local_timestamp - timestamp` of the `activity` message, when the
field was declared 64 bits wide (`extract.nim`).  Fixed: both must be times, and an offset of more than a day from UTC is
not a time zone; either gives `wkInvalidTime` and no offset.  The input is kept as
`tests/data/fuzz/importer/local-timestamp-overflow.fit` and replayed by `tests/importer/test_fuzz.nim`; it fails
without the fix.

What was added: the mutations `kWiden` (a 4-byte field becomes 8 bytes with a 64-bit base type, in the definition and in
every data message of the type; the high half comes first in a big-endian file; half the time it is a field that usually
holds a time: 253, 2 or 4), `kCopyOver`, `kCopyInsert` (a piece of the file copied within it) and `kRotate`; the
importer's `readActivities` fuzzed with and without `heart_rate`, small files and large ones (12 KB to 160 KB, a tenth of
the rounds).  Cost in `nimble test`: about 5 s at 60 rounds (FIT 1.5 s, importer 3.7 s); 600 rounds would be about 39 s,
so the quick run stays at 60 and `nimble fuzzlong` (NCH_FUZZ_ROUNDS, default 1500) is for the long one.  The author's
decision: extended, slow checks are fine, but not inside `nimble test`.

`decodeBits` (the list of activities in a map address) fuzzed the same day (`tests/selection/test_fuzz.nim`): random
strings and damaged valid ones; it must not raise, and what it accepts must be ids in order within 1..maxId that encode and
decode to themselves.  Nothing found in 600,000 strings.  Checked against broken decoders: with the upper bound removed
it runs out of memory (caught); with the check for bits left over removed nothing is noticed, because such a string is
still a valid list (it is only a second spelling of one: the properties cannot see that).  1.2 s in `nimble test`.

The zip reader, the xlsx reader and the profile loader fuzzed the next day (`tests/util/zip/test_fuzz.nim`,
`tests/util/xlsx/test_fuzz.nim`, `tests/fit/test_profilefuzz.nim`; damage in `tests/support/{textmutate,zipmutate,xlsxmutate}.nim`:
blind byte changes, the numbers a zip reader trusts, and xml changes of numbers, entities, markup and quoted values; the xml of
one part is damaged and put back in a whole container so that it reaches the xml reader).  Also flagged: an input that takes
over 2 s.  Cost in `nimble test`: about 2 s in all.

* **Zip**: nothing in 60,000 files.  Checked against three broken readers (no check that the data is inside the file, none of
  the name length, none of the bounds of the integers): each found within 60 rounds.
* **A bug in Nim's `std/parsexml`** (found by the xlsx fuzz at 60 rounds, 3 failures in 2,400): `parseEntity` makes a
  character of the number in `&#...;` without bounding it, so a number past 32 bits is a `RangeDefect` and one past 19
  digits an `OverflowDefect` (nothing at all with `-d:danger`: a garbage character).  A damaged `Profile.xlsx` could crash
  `nch` with a trace.  The author chose (2026-11-10) to refuse such a reference before the parser sees it
  (`checkCharRefs` in `xlsx.nim`, any `&#` number above U+10FFFF is an `XlsxError`), over writing our own xml parser, a
  patched copy of `parsexml.nim` or another library; reported to Nim as nim-lang/Nim#26681 (still present on `devel`
  on 2026-11-10).  Remove `checkCharRefs` when it is fixed.  The three inputs are in `tests/data/fuzz/xlsx/`.
* **The profile loader**: nothing in 30,000 small profiles and 50 copies of the real one (a tenth of the loads succeed:
  the damage reaches the sheet readers).

The server's request checks fuzzed (`tests/web/test_fuzz.nim`: `parseTarget`, `route`, `withoutParam`, `hostAllowed`,
`cookieValue`, `sameToken`; damaged and random addresses and headers).  Besides "nothing raises", it checks what comes out:
the address of a redirect has no control characters and reads back as the same path and query, and a route holds only
the arguments of its command's rules.  It found one bug of one cause, at the first run: **`withoutParam` wrote the decoded
path back as it was** (the query was encoded again, the path not), so that `/files/a%255Eb` was redirected to
`/files/a^b` (decoded twice), a `%3F` made the rest of the path a query, a space or a control character went into the
`Location` header and the log, and `/%2fhost/x` decoded to `//host/x`, which as a redirect names another host.  Only a
request with the right token redirects, so it was not reachable from a page in the browser; but the log line had the
same text.  Fixed: the path is written encoded segment by segment, and `parseTarget` refuses a decoded path that starts
with `//`.  600,000 addresses are then clean.  The worker's argument parser takes the word after a value option as the
value without looking at it (`--model -h` sets the model to "-h"), so a value that starts with a dash is not an option.

Level 2 built (2026-11-10): a libFuzzer harness per reader in `tests/fuzz/` (fit, importer, bits, zip, xlsx, profile, request),
`nimble fuzz TARGET [SECONDS]` (`tools/fuzz.nim`: builds with clang and `--panics:on`, finds the GCC that has `libstdc++.so`,
starts `fuzz-corpus/TARGET/` from valid examples, writes a crash to `tests/data/fuzz/TARGET/`, where the level-1 test replays
it).  Speeds in a 20 s smoke run: bits 15,000 runs a second, request 40,000, zip 35,000, xlsx 21,000, profile 5,500, fit and
importer 500 (120 with the address sanitizer, which is therefore only on for zip, xlsx and profile: they go through zippy's
unsafe inflate; the others have no pointers).

Long runs (2026-11-10): one hour per target, in 5-minute segments, four targets at a time and then three (about 2 hours
on this 1-core-ish VM).  **No failures** in any: no crash, oom or timeout, nothing slower than a second.  Runs, in millions:
fit 1.8, importer 2.1, profile 30, bits 48, request 54, xlsx 86, zip 190.  Peak memory: 35 to 75 MB (fit, importer, bits, request),
about 500 MB (profile, zip), 1.3 GB (xlsx: Nim's exception-chaining leak on failed opens, see above; not changed).
Coverage had stopped growing in each by the end.  Rerun after a big change to a reader.

The second round of the packages (2026-11-10, REVIEW.md §4 and §5; TODO.md step 3): done, in this order.

* `humanBytes` moved to `ui/units` (a low package had grown upward); the commands with no cycle went into their packages
  (`fit`, `cache`, `db`, `climbs`, `names`, `model`; `log`, `map` and `ff` became packages), and the `commands/` group and the
  `cmd` suffix went with the last two.  The rule "only a `package.nim` imports a command" is about `command.nim` alone: a
  package's other files are libraries for the packages that depend on it (the author pointed out that the old rule came from
  the time when a command package was a layer nothing could depend on).
* `db_connector` is imported by `db` only (and `core/fragment.nim`).  An `Sql` records the packages whose files wrote its
  pieces: a read is allowed if the runner or any of them may make it, a write only to the runner.
* `user` owns the `user` table; `openStore` only opens, `openSession` finds the user (a `Session`).  `nch users` is a command
  of `user` with the point "what a user has"; the FTHR note became generic (what is worked out from the FTHR is worked out
  again) so `model` needs no part in it.  The database had to be rebuilt.
* The point "pages the server may run" replaced `commandRules`.  `nch import` became a command of `importer`, with the point
  "after import" (the author chose to keep the blue of the selection, named by meaning: `selectedColour`; `selection`
  contributes, as the owner of the table).  Options describe themselves (`OptDoc`), and the usage is made from them, wrapped
  to the terminal's width (120 when piped).
* The point "activity criteria" is **defined by `activities`**, not by `selection` as REVIEW.md had it: once commands live in
  their packages `climbs` may depend on `activities`, and the point follows the pattern of the others (the package that runs
  the contributions defines it).  `climbs` offers `--climb`, and `activities` no longer depends on `climbs`.  `calendar` is
  a package of its own (the selection, or `--all`; no criteria).
* `nch packages`: the program describing itself (packages, one package with its documentation, `--points`, `--tables`,
  `--graph` as a tree or by layer, `--dot`, `--config`).  Points are declared (`defines:`), and contributions say which
  package made them.
* Each package documents itself in the `##` comment at the top of its `package.nim`; the registry generator reads it (and
  refuses a package without one, with a message that says what to write), writes the front page of the documentation, and
  `nch packages` shows it.  CLAUDE.md lost the feature detail that moved there (422 lines to 230).

Options carry their help; commands parse into variants (2026-11-10, TODO step 4): every command's options are described
(`flag`, `text`, `number`, `whole`, `custom` and `listOption` take the placeholder and the help, so an undocumented option does
not compile), the usage's option list is made from them for every command, and `--help` wraps the introduction and the notes
to the terminal as well.  Options nest (`level`).  `parseArgs` gives a `Parsed[T]` (valid parameters, help, or a problem); the
parameters are variants on the action for `climbs`, `users`, `landmarks`, `models`, `db`, `cache`, `map` and `packages`, a record
for `ff`, `fit`, `import` and `calendar` (one action), and `Criteria` for `activities`, whose filters and actions are one
record because the query code shares it.  An option's `apply` returns a `Problem` (`fine` or `refuse`), not "".  The web options
are one description (`webOptions`, giving a `WebMode`), and `map` and `ff` mark the options that may be given in an address
(`address`, with a check for the value): the server's pages are made from their own parsers (`web/request.pageOf`), and
`map/web.nim` and `ff/web.nim` are gone.  The global options are described too.


Gates have no direction (2026-11-12, TODO 1b).  A climb's gates are 50 m lines across it at its first and last points and have no
direction, so where the road folds back through a gate (a switchback) a ride crosses it twice and `overPaths`, taking the shortest
pair of crossings within 5% of the climb's length, could take the fold's: the effort started or finished 100 to 140 m late or early
(stored times too short, median 41 s).  Ground truth, computed from geometry (`tools/gatetruth.nim truth`: follow the ride along the
climb's line by directional nearest-segment matching within 30 m; right = starts and ends within 100 m of the climb's ends): of
4,493 efforts 4,350 right, 67 start late, 55 finish early, 21 mostly off the line.  Rules compared on the same efforts: closest to
the climb's length fixes 61 and breaks none; requiring both crossings to go with the climb fixes 84 but wrongly rejects 43 correct
efforts, mostly climb 145, whose finish gate sits on a fold (the line passes the gate at 1951 m and goes on to 2005 m), where a
correct ride crosses it against the gate's direction.  Chosen: closest to the length (test: a switchback at the start).  After
recomputing the climbs 4,411 are right, 28 start late, 33 finish early.  17 of 183 climbs are susceptible (a gate meets the climb's
own line elsewhere; 398 efforts).  Activity 737 on climb 62 shows the case: six start-gate crossings, the rider having done the
climb twice, and the old rule took the hairpin's return crossing 29 s after the true start.

Lists, positions and numbers in the options (2026-11-12, the author's rules after finding `--name` and `--layers` disagreed): a list option has a plural name and is separated by spaces (`activities --sports --sub-sports --names --starts --paths --climbs`, `climbs --names`, `map --layers`; the commas that `--sport`, `--name` and `--path` also accepted are gone: a comma is part of a word); in an address it is separated by commas (`adList`: `layers=routes,heat` is `--layers routes heat`); a position is `LAT,LON` everywhere (`landmarks --near` and `--at` were `LON,LAT`); `map --selection` has the placeholder `BITS`.  In `--names` and `--climbs` a whole number that no name holds is the number of an activity or a climb, with a note saying so for activities (`nch activities --names 737`).

Addresses, state and the cache: the requirements and the rules that stay (agreed 2026-11-12; moved from TODO.md when it was made one list; what is built is above).

The author's requirements: a bookmark brings back **that plot**, not one remade; if the cache has been cleaned it is remade
only if it can be remade exactly, else it is an error; an address is also an invocation of a command, and one without a
`state` shows the current database and is bookmarkable.  One convention for every command that has a page (`map`, `ff`, the
general plot command that will replace `ff`).  What is built is in HISTORY.md (2026-11-12): explicit parameters, `--state`,
names by hash, and the server's flow (live, pinned, remade, error).  What is left of the design:

* **The data file is pinned; the look is not.**  The wrapper page (user cache, same name, `.html`) is rewritten from the
  templates in the system cache (`templates/*.html`, `.css`, style JSON, and `libraries.txt`) each time it is served, so an
  edit of the templates changes the look of every bookmark.  The templates are edited by hand and made again if deleted.  If
  different looks are wanted, a `style=NAME` parameter picks a named style file in the system cache.
* **Climbs become a layer** (the author, 2026-11-12): they are in the map's data file now, which was under development when
  the package work interrupted it.  As a layer of their own they have their own data and fingerprint, so a change to the
  climbs does not make an old map's bookmark an error.  Until then, and for any plot that does include them, the
  fingerprint includes them.
* **The general plot command** replaces `ff`: it declares its series through an extension point, each package giving the key
  of its data (its part of the state).
* **The rules that stay** (for every command with a page): the program's version is not part of the state; activities are
  identified by `selection` (ids in order, compressed), additions do not touch a selection, and the state covers the content of
  the selected activities, so deleting one of them, or a rebuild that gives those ids other rides, makes the pinned address an
  error; the basemap tiles come from the web when the page is viewed (the libraries are pinned by integrity hashes, the tiles
  are not); each command has a **test that changes each table it reads and checks that the state changes** (`map` has one; for
  `ff` the key is `model/impulses.inputKey`, tested there).


The data-representation question, answered (REVIEW.md, third review, 2026-11-11): step 7 kept losing because every SQL prototype used SpatiaLite's geometry functions pair by pair, against Nim code that uses a grid: the grid won, not Nim.  The cells (item "Spatial data as cells" of the old TODO) were built 2026-11-12 (cell functions, `route_cell`, the heat map, climb candidates by cells); the via search and naming in SQL were decided against, and should be revisited only if the routes run through places with many more features than the author's (the cost is the features in a route's box, so local density; a per-cell place table shared by all rides would then scale better).  Where naming lives (REVIEW.md section 5.1) is a separate question, not needed now.  The measured naming time: all 1,112 activities in 2.9 s (start place 1.30 s, the features along a loop's route 0.66 s, the shape 0.35 s, reading the route 0.24 s, the destination 0.20 s, writing 0.07 s); nothing to do for speed.

`--offline` no longer stores "nothing" (2026-11-12, the bug found while benchmarking naming, fixed 2026-11-13): it answered "nothing" before looking at anything, so loaded places were ignored and `start_place = ''`, `name = ''` (and `sector.name = ''`) were stored as if the place had nothing to say, which `pending` (`name is null`) then never retried: a failure stored as a result.  Now `--offline` means "nothing is fetched": the table and the cache are used, and what would need the network raises `OfflineError` (a kind of `DownloadError`, `core/errors.nim`; `Names.fetched` in `names/countries.nim` is the one place that decides).  The activity or climb is left null and counted (`Named.left`), and the import and `nch climbs` say so ("N left unnamed (--offline)") without an error, because the tests and the author use `--offline` on purpose; the next run that may use the network names them.  A name is never half-made: an activity is named whole or left whole (a landmark at the turning point no longer names a ride offline when the start place is not loaded).  The comments in `importer/001-schema.sql` and `climbs/001-schema.sql` that say `""` is also "made with --offline" are wrong now and stay until the next squash (a fragment is not edited once a database has had it).  To repair a database damaged by the old behaviour: `update activity set name = null where name = '' and start_place = ''` and `update sector set name = null where name = ''`, then `nch import` / `nch climbs` online (it also tries the genuinely nameless ones once more, harmlessly).

The import follows symbolic links (2026-11-13; found 2026-11-12, a directory of links to `.fit` files said "no .fit files found"): `importer/walk.nim` replaces `walkDirRec` (which yields only regular files and enters only real directories).  Links to files and to directories are followed; a directory is entered once by its real path, so a link to a parent ends the walk, and a file reached by two routes is one file (the first path in a sorted walk); a broken link named `.fit` is returned and the import reports that it cannot be read.  No option: the author wanted it always.

`decode.nim`'s 12-parameter functions (2026-11-13, the last of the review's low-priority leftovers): `emitPlain` (13 parameters) and `decodeField` (12) took the scale, offset, number, base type, byte order, override and "from bits" separately.  A `Piece` holds how a field's bytes are read (everything but the bytes, which an `openArray` cannot be part of, and the record's `RecCtx`, which has a table and is not copied); `emitPlain` takes 5 parameters and `decodeField` 8.  The `Piece` of a plain or known field is made once with the plan (`Slot.piece`, which replaces four fields of `Slot`, one fact one place), so a record builds none while decoding; only the nested calls of composite and dynamic fields build one.  Measured on 226 files (5.2 MB, `renderInto`, best of 7, four interleaved runs): 546 to 553 ms before, 558 to 570 ms after (about 2% slower: the plan is bigger); `nimble csvreport`: 26 of 26 files identical.

Second squash of the schema (2026-11-13): each package's fragments are one `001-schema.sql` again (8 files, from 20).  Folded in: `climbs/003` (effort index), `climbs/004` (`sector_gate_cell` and its trigger), `importer/002` (seen_file index) and `003` (`route_cell`), `model/002`, `names/002` to `004` (`country_cell`, `country_cell_done`, the index, `landmark`), `selection/002`, and `sector.name_n` (last column, as the `alter table` made it).  Gone: the legacy steps (`climbs/002`'s back-fill, `climbs/005` and `importer/004`, the fills for databases made before the new tables, with the two tests that held them to the Nim and the trigger, and `names/002`'s `update country set geom = null`), and the comments saying `""` was also "made with --offline".  Checked first: a database made from the old fragments and one from the squashed file have the same 66 tables with the same columns, indexes, foreign keys and triggers (`sqlite_master` and the pragmas, compared as text).  An old database is refused (the fragments it had are not the ones in the program): `nch db --delete -f`, then import again.  The author had nothing to keep.  No whole-system review before it (two had just been done and little was added beyond what they recommended).

Formatting at the boundaries (2026-11-13): the Claude Code hook that ran `nph` after every edit is gone (it reflowed files under the assistant, whose next patch from memory then missed); `nimble test` still refuses unformatted files, and `.githooks/pre-commit` (`git config core.hooksPath .githooks`) refuses to commit them, so it holds for anyone's edits.

The arrays (2026-11-13; dev/CLEANING.md has the cleaning): the positions of an activity are one row of `track` (time offsets int32, longitude and latitude in FIT semicircles int32, altitude uint16 in 0.2 m: 14 bytes a position, `importer/series.nim`) and the heart rate one row of `heartrate_series` (offsets int32 and bpm uint8: 5 bytes, `heartrate/series.nim`); `coords` (6.2 M rows) and `heartrate` (6.1 M rows) are gone, and so is every query on them: the readers decode the arrays in Nim (`importer/track.nim` `readPositions` and `readTrack`, `heartrate/stored.nim`), the GPS criteria ask whether a `track` row exists, and the invariants decode what SQL cannot (the visits of an activity are those of its positions).  Measured on the author's 1,113 bike files, offline, on this machine: import 18.7 s (25.8 s with the rows and the cleaning), database 248 MB (`track` 83.7 MB where `coords` was 263 MB, `heartrate_series` 29.6 MB where `heartrate` was 100 MB, `route` 95.6 MB), climbs recomputed in 12.0 s (17.4 s from the rows), 184 climbs and 4,526 efforts (183 and 4,493 before the cleaning).  An effort's elapsed time is rounded to the millisecond so that equal speeds tie.  Tests that ask SQL about the samples call `materialise` (temporary tables made from the arrays); the program never does.

`dev/MAP-LAYERS.md` deleted (2026-11-14, step 0 of `dev/display-arch/plan.md`, decision D3): its ideas (layers with an index in the database, selection snapshots) were set aside in 2026-11-06 and are superseded by the display architecture (live views, subjects, frames); its useful finding, that a climb's displayed name is not an identity, is settled by `sector.name_n`.

The baseline of `nch map` before the display architecture (2026-11-14, step 0 of `dev/display-arch/plan.md`, for step 4): `./nch` rebuilt with `nimble prod` from the commit before the plan's step 1, on a copy of the author's database (1,113 activities, 265 MB, 184 climbs; the climbs already worked out) in tmpfs, with its own cache.  Wall time of `nch map --layers L` (a script in Python, `perf_counter` around the process): 20 runs for one ride and a month, 10 for everything; mean, with the standard deviation in brackets.  **cold** = the geojson cache deleted before each run; **warm** = the file is already there (for `climbs` and `gates` warm equals cold: they are made on every request, so that is the cost of making a frame each time).  A command that opens the database and does nothing takes about 15 ms (`map --help`, which does not, 2 ms).  The page cache of the OS is warm throughout.  Cold, in ms (file size):

| layers | one ride (45 km) | a month (6 rides) | everything (1,113) |
|---|---|---|---|
| routes | 22 (2) (14 kB) | 62 (3) (119 kB) | **4,566** (57) (16.1 MB) |
| climbs | 16 (1) (39 kB) | 26 (1) (433 kB) | 136 (6) (2.7 MB) |
| heat | 16 (1) (90 kB) | 23 (2) (513 kB) | 623 (12) (6.4 MB) |
| gates | 17 (2) (1 kB) | 26 (2) (9 kB) | 143 (4) (73 kB) |
| efforts | 19 (2) (60 kB) | 55 (3) (939 kB) | **2,010** (30) (46.5 MB; warm 1,293) |
| routes + climbs (the default) | 24 (3) (53 kB) | 72 (4) (552 kB) | **4,594** (85) (18.8 MB) |

Warm (the file found): 15 to 18 ms for one ride, 16 to 41 ms for a month, 68 to 142 ms for everything (`efforts` 1,293: it is not found by name, only made again faster).  So only the routes of everything (4.6 s, mostly reading and writing 1,113 routes) and the efforts of everything (2 s, 46 MB) are slow enough to think about caching; the heat map of everything is 0.6 s, and the rest are under 0.15 s, so making them on every request is fine (D6 is to be agreed on these).  An earlier single run of each gave the same figures within 5%.

Step 1 of the display plan (2026-11-14, `dev/display-arch/plan.md`): live addresses.  **The pinning is gone**: `map` and `ff` show the data as they are when the page is asked for, and a bookmark keeps the look (`/map?layers=routes%2Cclimbs`, `/ff?to=2026-11-14&hourly=1`), not the data.  Deleted: `map --selection` and `--state` (and the `Target` variant), `ff --state` (and `model/impulses.inputKey`, replaced by `hasHeartRate` for the "no impulses" message), `selection/bits.nim`, `ownedIds`, `maxActivityId`, `contentKey`, `keyOf`, `importer/keys.nim`, the keys of `map/lines` (`climbsKey` ...), `web`'s `stateParam`, the redirect to the pinned address and the worker's third line, `cache.requestStem` and `stateKey`, the package `text/proquint`, the `bits` fuzz target and `tests/selection/test_fuzz.nim`, `calendar --all` with `activities.allRows` and the blue-among-white drawing.  Files are named by the command and the options spelt out (`map-routes-climbs.geojson`, `ff-default-to-2026-11-14-utc.csv`: `cache.isFileStem` decides what the server may serve) and are made again on every request.  **The page is the default**: `nch map` and `nch ff` serve and open the page (`--port`, `--no-open`, `--new-token`), `--file` makes the files and prints their paths (`--web` is gone), `--worker` is for the server (it prints the page's path and the data's); `ff --stdout` stays.  `nch map` serving only checks that the selection is not empty before it starts (the files are made by the worker, once per page load).  Measured before (the baseline above): the slow case is the routes of everything, 4.6 s a request, which is what step 4 is for.  What is different: the old files with proquint names in the cache stay until `nch cache --delete geojson html csv`; old bookmarks with `selection=` or `state=` are refused (404).  No rebuild of the database.  The calendar's days with an activity are blue (they were white or blue by selection).  A fuzz check of the server's addresses (`tests/support/fuzzcheck.nim`) had a flaw hidden by the old options: it did not accept the several words of a list option such as `--layers routes heat`; fixed.

Step 2 of the display plan (2026-11-14): subjects and keys, nothing visible.  `db` has a fragment `002-versions.sql` (`database_identity`: one random row made when the database is created, by a seed; `table_version`: name and counter) and `db/versions.nim`, which makes three triggers (insert, update, delete) for each table a package owns **that the database has** (decision D1 (b): from the list in `core/ownership`; `coords` and `heartrate`, dropped by later fragments, are in that list and not in the database, which is why it intersects with `sqlite_master`; the tables of `db` itself have none), checks on every open with one query that all are there, and makes the missing ones.  `access.nim` has `startRecording`/`stopRecording`, the tables the authorizer saw read (for the test of what a frame declares, step 3).  The new package `subject` (depends `db`, `hashing`, `user`, `version`): the point `subject/subjects` (a `Subject`: name, summary, default, `selectionKey(Session)`), `keys.nim` (`keyOf`: SHA-256 of named, length-prefixed parts; `tablesKey`; `frameKey`: database identity, build, frame name, selection key if read, tables); `util/version` has `nchBuild` (commit, dirty, and the time `nimble prod` gives with `-d:nchBuilt`, else the compile time, so that a build of uncommitted changes is a new build).  `activities` contributes the activities subject (the default), whose selection key is made from the user and the selected ids.  **Measured** (the same 1,113 files, `import -q --offline` into a new database, three runs each, alternating, the build of the commit before against this one): 17.6 s (sd 0.3) before, 17.8 s (sd 0.2) after, so the triggers cost about 1%, although `route_cell` takes 685,409 inserts and `activity` 2,226 updates; the climbs work out in 0.1 s either way.  No change was needed to the plan's D1.  Rebuild: yes, a new fragment (`nch db --delete -f`, then import).

Step 3 of the display plan (2026-11-14): `map` on frames.  `nch map [SUBJECT] [--frames FRAME...]` (`--layers` is gone): the map knows no subject and no data.  It defines the point `map/frames` (`map/frames.nim`: a `MapFrame` is a subject, a name, a summary, whether it is shown by default, whether it reads the selection, the tables it reads, `make` (the GeoJSON of the whole file and the notes for the user), and its style, a template shipped by the provider and editable in `system/templates/`, with the "group.key" the page reads); `subject/subjects` says which subjects there are (a `Subject` gained `selected` and `emptyHint`, so that a map can say "the selection of activities is empty (see ...)").  The providers: `activities` (`mapframes.nim`: `routes`, shown, and `heat`) and `climbs` (`mapframes.nim`: `climbs`, shown, `gates` and `efforts`, for the activities; the climbs are worked out first, and a note says so); the code moved from `map/command.nim`, which loses its dependencies on `climbs`, `importer`, `selection`, `hashing` (and `activities` and `climbs` depend on `map`, which comes below them).  One file for each frame (`map-activities-routes.geojson`) and the page `map-activities-routes-climbs.html`, all made again on every request; the address is `/map/activities?frames=routes,climbs` (decision D2: `web/request.route` takes the word after the command if the page says how to check it, `pageOf(..., word)`, and passes it as the first argument).  The page (`page.html`) fetches each file on its own and, if one cannot be read, says so and draws the others; `map/page.nim` joins the styles of all the frames (and `map-style.json`, which now has only `smooth_rounds`) into the one the script reads; a style that is not JSON or lacks what the page reads is a `TemplateError` that names the file.  `db/access.nim`'s recording ignores `json_each` (a table-valued function) and SpatiaLite's `idx_` tables.  Tests: `tests/map/test_command.nim` is now the command with a subject and frames of its own (`tests/support/testframes.nim`, which shows that the map needs nothing above it); the real ones are in `tests/activities/test_mapframes.nim` and `tests/climbs/test_mapframes.nim` (`tests/support/mapworld.nim`), each with the check that every table a frame reads, as the authorizer sees it, is in its declaration.  Checked in a page (jsdom, `tools/pagecheck.js`): routes, climbs, efforts and gates of 6 rides drew.  Left: the completion of the subject (a positional word: the completion framework knows only options), and the frames are not made in one read transaction (a selection changed in the milliseconds between two frames could be seen by one of them).  A correction to step 2: an existing database does not need rebuilding for the new base fragment (it is applied when the database is opened, the counters are made then), only the old tables of `coords` and `heartrate` and the other fragments still wait for a squash.


Step 3c of the display plan (2026-11-16): the fixes from the review after step 3 (`dev/display-arch/review-after-step-3-findings.md`).  **Frames only read** (finding 2, option (b)): the climbs frames no longer call `ensureClimbs`; the import and `nch climbs` work climbs out, and a frame says in a note when selected activities have none (`3 activities have no climbs worked out (run `nch climbs` ...)`).  **One read transaction**: `map` makes the selection check and all the frames between a `begin` and a `rollback`, then writes the files.  `climbTables` is what is read (`activity climbs_done effort sector selection track`), which also removed the under-declared `route_cell` (finding 3); the authorizer's recording ignores `spatial_ref_sys` as it ignores `sqlite_` and `idx_`.  **An empty frame is a note** (finding 5): `routes` and `heat` give a note and an empty collection; the selection must be non-empty only when a chosen frame reads it (`readsSelection`), also before serving.  **Registry tests** (finding 6, `tests/map/test_registry.nim`): every frame's subject is registered, a frame's name is unique in its subject, and `joinedStyle` now refuses two styles with a group of the same name (it was a silent overwrite; the test frames had shared one template and were given one each).  **The tidy** (7, 8): the dead `Prepared`, `choose` returns a `Parsed[Chosen]`, `fmt` in the messages, the insert in `db/versions` binds its value, "1 of the 3 selected activities has no route", `NOTICE`, the comment of `page.html` and the documentation of `map/command.nim`.  `db` stays in `map`'s `depends` (the transaction uses `db/store`).  Rebuild: no.

Routes at map time (2026-11-16, before step 4's caching): the routes frame simplifies with `Simplify` (Douglas-Peucker) instead of `SimplifyPreserveTopology`.  Measured on the author's database (1,109 routes, 6.2 M points, all selected, `nch map --frames routes --file`, three runs each): 4.45 s and 16 MB before, **0.51 s and 10 MB** after; with no simplification at all 1.97 s, 135 MB of GeoJSON and 569 MB of memory, so the simplification was 4.2 s of the 4.4 and everything else is about 0.15 s.  Both keep every route within 5 m of the original (Hausdorff distance 5.0 m on the rides looked at); `Simplify` keeps 455,000 points where the other kept 731,000, and a line has no use for topology preservation (it could only matter for rings).  Looked at on rides with many hairpins, the two lines are the same at 700 m across.  Considered and not done: a table of simplified routes (a row for each activity and scale, `on delete cascade`), which would save the remaining 0.34 s and give several scales for zoom levels; wanted only if 0.5 s matters or scales by zoom are wanted.  Also found and fixed: `fmt"...\n"` is a raw string and printed the backslash and the n (the map's notes and `nch.nim`'s log warning); `tests/core/test_fmt.nim` checks that no `fmt` string in the source holds a backslash.

Step 4, first part (2026-11-16): **every frame's file is named by its key**, cached or not (review finding 4).  `map` makes the selection check and the frames in one read transaction and, in it, the key of each frame (`subject/keys.frameKey`: database identity, build, `map/SUBJECT/FRAME`, the selection's key if the frame reads it, the counters of its declared tables; the first 16 hex digits): `map-activities-routes-3f9a0c1d5e7b2a46.geojson`.  The page's name has a key over its frames' keys.  Two requests with different data now write different files, with the same data the same one (written atomically), so a file is never changed under a page that is loading it.  A frame that reads no selection and no tables keeps its name whatever the selection does.  **What is different:** files pile up, one for each state of the data (the routes of everything are 10 MB); `nch cache --delete geojson html` clears them; nothing prunes them yet (a later step may: delete the files of the same frame that are older than an hour).  The tests find files by `tests/support/keyednames.nim` (`unkeyed`, `keyedFile`, which takes the newest).  Rebuild: no.


Step 4 of the display plan, decided (2026-11-16): **no caching, and no keys.**  With `Simplify` the routes of everything take 0.51 s, and no frame in use is slow enough to cache; the author chose fixed file names, overwritten on every request, so that there is nothing to clean out.  Reverted: step 4's first part (`3d764ec`, files named by a key).  Deleted, since nothing used them: the counters of tables and their triggers, `database_identity` (a new fragment, `db/003-drop-versions.sql`, drops both tables, and its seed drops the `tv_` triggers of a database that had them; `002` keeps its seed, whose version is in its checksum; both go at the next squash), `ensureCounters`, `subject/keys.nim` (`frameKey`, `tablesKey`, `keyOf`), `Subject.selectionKey`, `util/version.nchBuild` and the `-d:nchBuilt` of `nimble prod`.  Kept: each frame's declared `tables` and the test that records what a frame reads (moved to `tests/db/test_access.nim`), as documentation, until they feel like dead wood.  Accepted: a page fetches its files after the worker made them, so a request in between can give it one newer frame (review finding 4); rare for one user, fixed by a reload.  Also: the tests of `db/store` counted and listed the database's own fragments by hand; they now use `baseFragments`.  The design of the keys stays in `dev/display-arch/plan.md`'s history and `display-arch-crit-6.md`, if caching is ever wanted.  Rebuild: no (the new fragment applies when the database is opened).

Step 5 of the display plan (2026-11-16): **`calendar` on frames.**  `calendar` defines the point `calendar/frames` (`calendar/frames.nim`: a `CalendarFrame` is a subject, a summary, whether it reads the selection, the tables it reads, and `make`, which gives the instants whose days are marked and the last line), and `nch calendar [SUBJECT] [-v]` takes the subject from the registry (activities when it is left out).  A subject has at most one calendar frame (a day is marked or not, so two would have nothing to tell them apart; a test of the registry checks it).  `activities` provides the frame (`activities/calendarframe.nim`: `selectionRows` and `footerLine`, as before), so `calendar` depends on `subject` and no longer on `activities`, and `activities` depends on `calendar`; `calendar.nim` takes instants instead of activity rows.  Checked on a copy of the author's database: the output is byte for byte the same (the selection of one and of all 1,113, with and without `-v`).  What differs: the usage (the subject, and the subjects that have a calendar) and the message of an empty selection, now the subject's ("the selection of activities is empty (see `nch activities --select`)"); an unknown subject is a usage error.  Also: two tests pinned the number of extension points by hand; the inventory's now counts the registry's (the registry's own test keeps its list, on purpose).  Rebuild: no.

Step 6a of the display plan (2026-11-17, decision D7): **providers draw their frames.**  `map`'s page (`page.html`) knows no frame: it fetches each frame's file, calls the frame's drawing with its features and a `ctx` (the map, the frame's own style, the common style, `shared`, generic helpers: `offsetPath`, `smoothPath`, `simplifyPath`, `metresPerPixel`, `text`, `rgb`, `mix`), adds the layers in order of `z`, fits the view to the frames of the lowest rank, and calls each `update` on every zoom.  A drawing is a script template beside the frame's style (`activities-map-routes.js`, ... in `system/templates/`, editable like the others); a frame without one is drawn generically from its style (lines, polygons, points; every property in a popup), the first piece of option (b).  The page gets only the drawn frames' styles, each under the frame's name, so the shared namespace of style groups is gone (the styles lost their wrapping group; `styleKeys` are plain keys).  `map/lines.nim` is split: the features of routes and heat go to `activities/mapfeatures.nim`, of climbs, gates and efforts to `climbs/mapfeatures.nim`, and `map/geojson.nim` keeps the file of features; `map` no longer depends on `fit` and `geo`.  The climbs read the routes' spread from `ctx.shared` (0 without routes).  Checked with `tools/pagecheck.js` (jsdom and the real Leaflet; it now takes the worker's output, serves each file by name and prints the view) on a copy of the author's database, old build against new: the same captions and views for one ride and for all 1,113, for the default frames, all five and the heat alone; differences: the caption follows the order of `--frames`, the climbs alone now fit the view (before: the whole world), a frame whose drawing throws is reported and the rest drawn.  The generic drawing was checked the same way with the test frames.  Tests: the page with the test frames (one generic, one with a drawing), the author's drawing used as it is, a closing script tag in a drawing refused naming the file, one drawing for two frames put in once, every real frame's style and drawing valid.  Rebuild: no.

Climb numbers are never given twice (2026-11-17, from TODO): a climb's number was one more than the highest held *now* by another climb of its name, so when the highest holder was renamed away, the next climb of that name got its number again.  A new table of `climbs` (`002-name-numbers.sql`, `sector_name_number`: the folded name and the highest number given) remembers them; `assignNumber` gives one more than the larger of that and the climbs of the name now (so an existing database needs no seeding), and records it.  A climb renamed away and back gets a new number.  `clearClimbs` (`nch climbs --all --delete`, the only delete of climbs) forgets the numbers too, so that working the climbs out again names them as a new database would.  On a copy of the author's database `nch climbs --all` is the same.  Rebuild: no (the fragment applies when the database is opened).

Effort lines start and end on the gates (2026-11-17, from TODO, the author's of 2026-11-13): the efforts frame drew the positions between the floor of the stored start time and the ceiling of the finish time, so the first and last dots were up to a sample outside the gates.  `climbs/mapframes.effortPath` puts a point at exactly the start and finish times, each between the positions either side of it (never beyond the ride), with the positions in between; each ride's positions are now read once for all its efforts (they were read once per effort).  On the author's database, all 4,526 efforts: 1,893,552 points against 1,889,440 (46.6 MB), 0.98 s against 1.19 s.

Why "Cerro San Cristóbal" and "Parque Metropolitano" do not name rides (investigated 2026-11-17): of the 98 activities that pass within about 150 m of the summit, the names were "around Recoleta" (39), "Barrio Bellavista and back" (18), "loop via Recoleta" (12), "Lo Contador and back" (10) ...; GeoNames has the hill as `HLL` (204 m from the summit), which `names/activity.destKind` does not rank, and the park (`PRK`, rank 3) is 603 m from the summit, as far as three sections of the town (`PPLX`, rank 2).  Tried and dropped the same day: a summit within 250 m names the ride (it named three English rides after "How Hill" instead of Fountains Abbey), then only if the ride rose 100 m to it by its own altitudes (measured: San Cristóbal 205-262 m, Morro La Cabra 247-338 m, rides round the hill 35-96 m, Los Pirques 62-91 m; rides with no altitudes could not count).  The author stopped it: that is climb detection again, done worse; naming should use the climbs, through namers (TODO).  Kept: the GeoNames codes of passes, peaks and hills in `names/codes.nim`, read by the climb rules.

Naming rides after their climbs: tried and reverted (2026-11-17; dev/NAMING.md has the whole story, to read before trying again).  Step 1 of the plan (a package `naming` with namers; the names out of the importer; the same names) was built (`d69a9fe`) and reverted (`ba513a4`).  The examples for step 2 decided it: of the 124 rides with an effort on a big climb, the author preferred today's names (from the places) on all but one ("Cuesta de Chacabuco and back"), because climbs are named after whatever GeoNames has near them, mostly sections of town, sometimes kilometres away, and only one of the 20 big climbs after a pass.  The case that started it, Cerro San Cristóbal, is an exception: a landmark names it.  Kept from the attempts: the codes of passes, peaks and hills in `names/codes.nim`.

Camino a Farellones is not found as one climb (investigated 2026-11-17; left as it is, by the author's choice).  The road from its start (-33.3671,-70.4981, about 850 m) to the top above Farellones (-33.3550,-70.3173, 2,372 m) is 30 km and +1,520 m (5%, HC); the rides over it get the steep top 15 km (+1,009 to +1,064 m, HC) and a few small climbs below it.  Not the descent rule (the biggest dip is about 1% of the gain): the detector takes the best-scoring climb in a stretch and searches only before and after it, and with `phi = 0.7` (gain / distance^phi) the steep top scores higher than the whole road (1.30 against 1.11 on ride 696; level near 0.5; the whole road wins at 0.4, which finds it from exactly the author's start on four rides, 2.7 km lower on four others).  A second pass at 0.4, keeping long climbs that hold a big steep one and average 5% or more, would add 23 climbs over all rides (3.5 s); not done, to avoid adding logic.  choochoo's detector is the same (same `phi`, no special case); it used smoothed SRTM heights rather than the barometer, which may be why the author remembers it finding the climb (its database is lost, so this cannot be checked).  The author expects the long climb to be found as a segment when segments are detected (TODO: the `sectors` package).

The squash of 2026-11-17 (asked for by the author): each package's fragments are folded into its `001-schema.sql`: `importer` (the `coords` table never exists; `track` is in `001`), `heartrate` (`heartrate_series` replaces the rows table), `climbs` (`sector_name_number`), `db` (`002-versions.sql` made two tables that `003` dropped: both go, with `db/versions.nim` and its seeds).  Checked as the `db` package says: a fresh database made by the squashed fragments has the same schema as one made by the old (every table, column, foreign key, index, trigger and geometry column, compared from `sqlite_master` and the `pragma`s).  An existing database is refused (it has fragments this build does not), so the author's is rebuilt (`nch db --delete -f`, then import).

One server for every page (2026-11-17, option "c++" of a discussion with the author, against a server that detaches itself, which can come later on top of it): the first `nch map` or `nch ff` serves and stays running, as before; a later one asks the port for `/status` and, if our server answers with the same database and user, opens its page there and returns at once (a different build is warned of; a different database or user is refused).  `--start` (which replaces `--no-open`: the same thing) starts the server without opening the browser; `--stop` stops it from any terminal.  `/status` and `/stop` answer only to the token in an `X-Nch-Token` header, which a browser never sends, so a web page with the cookie can neither stop the server nor read what it is (tested).  The commands ask over a plain socket (`launch.ask`), so that what can go wrong is a short list of errors.  A port held by another program is refused as before.

`--near` takes a place's name (2026-11-17, option (a) of the author's): `nch activities --near providencia` looks the name up when the command runs (`names/places.nim`): the author's landmarks first, then the GeoNames features already loaded (no download), populated places first and the biggest first (abandoned ones never), compared without regard to case or accents; the note says which it used and how many others share the name ("near -33.4311,-70.6045 (Providencia, a populated place (PPLA3); 3 others have the name)").  A value that starts like a number and is not a position is still an error (a position written wrongly), so a typo in coordinates is not taken for a name.  `activities` now depends on `names`.  Also that day: the map's climbs are bands of a fixed width and offset in metres (`width_m`, `gap_m`, `lane_m`), not pixels, so they all but vanish when zoomed out; and a route says its ride's name on hover.

`nch activities --rename` (2026-11-17, option (b) of the author's): names the chosen activities again (the selection by default, criteria, or `--all`), as an import does, after forgetting their names (`importer/naming.forgetNames`: the importer owns the table): for a landmark added later, or a change of the rules.  All 1,113 rides take 4.7 s; on a copy of the author's database, with the Cerro San Cristóbal landmark, 129 rides came to be named after it.  It shows nothing, so it does not go with `--select`, `--delete` or `-v`.  D4 of the display plan decided the same day: `nch climbs` lists the climbs selection, and an import makes the climbs of the activities it imported the climbs selection.

The map's frames are chosen on its page (2026-11-17, with the author): the page (`/map/SUBJECT`, `map-SUBJECT.html`) lists every frame of the subject, a box each; a ticked frame is fetched from the page's own address with `?frame=NAME` (the worker with `--frame` makes that one frame's file; the server sends whichever cache file the worker names, a page or GeoJSON), drawn once, and shown or hidden by its box, the layers of the shown frames put on the map in order of `z`.  Which are ticked is kept in the browser (`localStorage`, by the page's address), at first those marked as shown.  So the frames are no longer in the address or in serving: `--frames` only says which files `--file` makes, and the list options in addresses (`adList`) went, as nothing used them.  One mechanism loads every frame, the first ones and those ticked later (the page no longer gets a list of files, and the worker no longer makes every frame for the page), at the cost that the frames of a page are made by separate requests and not in one read transaction.  A drawing now puts every layer through `ctx.add` (the heat: one group, whose level changes with the zoom), so that any frame can be hidden.  Checked with `tools/pagecheck.js` on the author's database: the page opens with routes and climbs, and ticking the other three draws them.

The heat is a smooth glow (2026-11-17, the author: "smoothing first"): drawn by Leaflet.heat 0.2.0 (BSD-2-Clause, Vladimir Agafonkin; from unpkg with its integrity hash, in `web/libraries.txt`) from the same cells (each a point at its middle, weighted on a log scale of its visits), its radius a number of cells (`radius_cells`) so that it looks the same at every zoom.  A frame now says which libraries its drawing uses (`MapFrame.libraries`), and the page loads those of its frames, so the map still knows nothing of the heat.  Worked round, and said to the author: the plugin always puts its canvas in the overlay pane, over the routes; the heat's drawing subclasses it to move the canvas to a pane of its own, underneath (four lines).  Lost: the popup of a cell (rides and visits).  Smaller cells (binning the positions at, say, 25 m) are left until the smoothing has been seen.

The heat is the overview, and is not drawn zoomed far in (2026-11-17, with the author): Leaflet.heat draws a blob as the shadow of a circle painted off its canvas, so a radius past about 66 pixels shows hard quarter and whole circles (the author's screenshots); the radius, 1.5 cells, would pass it from about zoom 15, so there the heat is not drawn.  Finer cells (binning the positions at 25 m) were dropped: the author was "trying to be too much like Strava's heatmap, which exists for privacy"; here the routes themselves show the detail.  Considered and not done: a heat drawing of our own (radial gradients, no size limit), about 80 lines, if the heat is ever wanted zoomed in.

The squash of 2026-12-02 (asked for by the author): `climbs` (`002-no-version.sql`, `003-units.sql`) and `ff` (`002-units.sql`) folded into their `001-schema.sql`; the default model's seed is `insertModel` again.  With it, the last columns without their unit: `landmark.lon_deg`/`lat_deg` (degrees, as positions are typed: the per-second positions are `lon_semi`/`lat_semi`, so a bare lon/lat was ambiguous), `seen_file.size_bytes`, `user_profile.fthr_bpm`; the guard (`tests/db/test_store.nim`) now checks integer columns too (a unit, an id, or one of the listed flags, cells and counts) and lon/lat lost their exception.  Checked as the `db` package says: a fresh database from each set of fragments, compared by every table, column, index, foreign key, trigger and table definition: only the renames differ.  Rebuild: `nch db --delete`, then import (users, FTHR, models, landmarks and names given by hand are lost).

C4 and C5 of the fifth review (2026-12-02): the climbs read the blend on its own 5 m steps.  `climbs/profile.nim` moved to
`altitude/profile.nim` (the `Profile` type and the one `stepM`), and `buildProfile`, which measured the distances again and
put the blended altitude (read back at each position) on steps a second time, is gone: `blend.profileOf` makes the profile
from the steps the blend smooths on, and `rideProfiles` gives one per stretch.  `rideAltitude` is gone too, and
`Layers.ride` is a series of heights, not a `Track` with the device's altitude replaced: no caller gets the ride's altitude
in the device's type (C4).  Measured on the author's 1,114 rides with heights (the detector on both profiles): 1,245
climbs before, 1,248 after, total gain 204,193 m before and 204,475 m after; 26 rides differ, mostly a climb's ends by 5 to
30 m and its gain by 1 to 2 m (less smoothing: one interpolation fewer), three climbs of about 81 m appear, one (ride 540)
grows from 4,005 m to 4,290 m, none vanishes.  Rebuild: `nch climbs --all --delete`, then `nch climbs`.

C3 of the fifth review (2026-12-02): the blend's Gaussian shrinks at a stretch's ends to stay even about each step (the
last step is not averaged), so a slope keeps its height there instead of losing about 0.8 σ × the gradient.  Measured on
the author's rides (the detector, four ways): the 139 rides without the device's altitude, for which the problem was
expected, did not change at all (none of their 65 climbs is within reach of a stretch's end); of the 975 with it, 17 changed,
mostly by 1 to 8 m of gain where the cap stopped the device's detail cancelling the bias.  Odd reflection and a local
linear fit found nearly the same climbs; the author chose the shrinking window, as the simplest, and wary of a fit's
surprises later.  Rebuild: `nch climbs --all --delete`, then `nch climbs`.

B4 of the fifth review (2026-12-02): an increase of the device's `distance` faster than a ride goes (30 m/s) is checked
against the positions.  Measured first: of the author's 1,118 rides, 88 have such an increase and 87 of them were
recorded without a wheel sensor (the Bowman's was not seen from December 2024 to August 2026, the Cotic's not in 2026);
those are the device adding the ground it missed when the GPS comes back after minutes without a fix (ride 410: 2,609 m
in a second after 330 s, the positions either side 2,752 m apart), real distance that the review's speed cap would have
taken out (3.7 km of ride 410).  The distance never falls in any ride, the author's or choochoo's test files, so "a spike
that comes back down" catches nothing.  The rule: kept if the positions either side bear it out (1.5 times their straight
line, and each position's error), else replaced by that line (ride 326: 284 m in a second, the positions 24 m apart;
choochoo's `multi-actIds.fit`: 462 m on the last record of a run); with no position on one side, capped (six rides: each
in the second before the first fix).  A warning (`wkDistanceJump`) says how many.  Integrated speed was looked at as a
check and is not one: it agrees with the device's distance (median 0.995 over the seconds with both) and is missing where
the jumps are.  Rebuild: `nch db --delete`, then import (7 rides change, by 10 m to 310 m).

The sweep, the last step of the fifth review's plan (2026-12-02), with the author's decisions of the day: `climbs --names`
refuses a text no climb has, as `activities --climbs` does (one message, `noClimbNamed`); what is typed is never broken
across lines (a code span moves whole unless wider than the room; a synopsis breaks only before an option, a bracket or a
`|`); stale comments in fragments fixed now, since the database is rebuilt anyway; the fourth review's D11 done
(`landmarkAt` is a query, with `haversine_m`, Nim's `haversine` registered in SQL).  Also: a shade's stops blamed on their
own line (A2); a landmark found before its delete asks (C8) and the place's note kept bare (C2); with no cache directory
the terrain and the names wait with a warning, as offline (C11); a refused rename says "nothing renamed" (`ask.refused`,
D10); the text of A8, A9, B10, C13, E10; dead code (`Words.command`, a test-only `addTags`, `secondsPerHour`), the count
by sport written once (`bySport`), `user/wipe.nim` dissolved into `session` and `users` (D11, D13); the fourth review's
C4 (the "left unnamed" warning logged) and C15 (plurals by `counted`).  The author's rule on comments (only where the code
cannot say it and it matters) is in CLAUDE.md.

The point that brings stored work up to date (2026-12-07 to 2026-12-08, the sixth review's plan, 3a; dev/values.md section
3).  What is worked out from the activities and stored was brought up to date in four ways, each written for its case:
after an import (`importer/after`), by a command itself (`ensureTerrain`, `ensureClimbs`), by a view's hook
(`prepare`: the impulses), and by hand (`--rename`).  Now one point, `upkeep/tasks` (a registry package, so that the
views may use it): named tasks, each with those it needs (`terrain`, `ascent`; `climbs`, `climb-names`; `ride-names`;
`impulses`), run by a change (the import, all of them; a landmark made or deleted, the names, through the point
`names/landmarks`) and by what reads their work (`nch climbs`; a value's `needs` in `nch activities`; a frame's, shade's
or section's in a view).  A change deletes or nulls what it invalidates and the task finds what is missing with a count,
so what a change could not do (a tile not had, offline) is done when wanted.  `--rename` went (ride names are always
the program's, the author, 2026-12-06); a user with no FTHR is a warning that the impulses wait, not a failure (so an
import by such a user goes on); a climb whose name is found again the same keeps its number (`segment.name_was`; a
climb renamed away and back still gets a new one).  `importer/after` keeps what needs the new ids and would be wrong
done later: the two selections, which an import that adds nothing now leaves alone.  Running a step (its live lines,
what it says, its failure) is one function, `upkeep/step.runStep`, which returns what was said so that a page can show
it.  Rebuild: no (`nch import` runs every task; `002-name-was.sql` applies when the database is opened).

The start time, what `--names` searches, and no ids (2026-12-08, decided with the author 2026-12-07).  `--starts TIME...`
is when a ride started, replacing `--after`, `--before` and `--dates` (and the old `--starts`, a text in the start place:
`--names` now searches what is shown, "Place / Name").  A time written to a precision is the whole of it, a time of day
alone is on any day, `a..b` runs from the start of `a` to the end of `b`; the dates are "or", the times of day "or", the
two "and".  The times are compared as SQLite's text of the clock (`datetime(..., 'localtime')`), so a month or a time of
day needs no arithmetic of zones; read on the computer's clock, with a warning when the clocks of the zones the rides were
in (`activity.utc_offset_s`, the FIT `activity` message's local time less its time: in every ride sampled) would choose
others.  `..` is the range in every option, since `-` is in a date.  Ids are internal (the author): a number in `--names`
or `--climbs` is text, and a test refuses an id in a `fmt` or `~` text.  `nch plot`'s `--after`/`--before` (a span of
days, not a filter of rides) stay for now.  Rebuild: `~/reboot.sh` (the offsets are read at import).

A ride's time zone from where it started (2026-12-08, the author's choice of (e)).  The file's zone (the FIT `activity`
message's local time less its time) is the device's, and on the author's rides it was 30 s out for a year of a
Forerunner 230's and 81 s for an Edge 130's, and a whole hour wrong for three rides in May 2020 (the watch's zone set
wrong).  Seconds can be seen (every zone is a whole number of quarter hours); a wrong zone cannot, from the file.  So the
zone is the one GeoNames gives most of the 15 places nearest the start (a column of the country files we already read),
and its offset then comes from the IANA rules the system keeps (`/usr/share/zoneinfo`, TZif files, RFC 8536: a reader
of our own, `library/zoneinfo`, rather than a dependency; a boundary map, timezone-boundary-builder at 46 MB, was the
other way, and still needs the rules).  The file's zone is checked against it to the quarter hour (an advisory) and is
used, as it is, where the zone cannot be had (no places, no rules, a "slim" file's rule with summer time): a warning.
Rebuild: names and features are read again (`~/reboot.sh`).

`nch plot --days DAYS` (2026-12-08) replaces `--after` and `--before`: one range of days, read as `--starts` reads its
dates (a day, a month or a year, each the whole of it; `a..b`, open at either end), so `activities/starts.nim` moved to
the `ui` library as `clockspans.nim` (a view may use only libraries); `--days` refuses a time within a day.  The page's
address carries `days=2025-11-01..2026-02-28`.  Rebuild: no.

Step 3c (2026-12-08): `ff`'s two sections of the summary.  `impulse`: a headline from the first selected model (the
ride's impulse, then fitness, fatigue and form after it, each with the change the ride made, as an aside), and a table
with a row a model, the selected first (a cell such as `52 (+3)` is not a number, so the table has the values after the
ride and the headline the changes).  `zones`: time with a heart rate, its average and highest, then a bar a zone in the
theme's new styles `zone1` ... `zone6`, worked out when shown (`calc.inZones`: the impulse's rules, readings above the
ceiling ignored, a gap over the default model's 60 s counting for nothing).  The bars are plain lines with the figures
after them, not a table: a table where nothing can be selected would rank after the asides (dev/summary.md F 22, still
open), and columns lined up by hand are refused (`ruled`).  The order of the sections, a list in the profile in the
design (F 4, 14), was put aside by the author for the sections as a subject (TODO.md); until then the default order, and
no scrolling.  Rebuild: no.

Step 3d (2026-12-09): the statistics as values of the activities.  `activities`: `speed` (the distance over the active
time, SQL) and `max-speed` (the best average over 10 s of the speed readings, so that one reading, a spike or GPS jitter,
does not decide it; `max_speed_kmh`, an SQL function, worked out when asked: 1.8 s to sort all 1,122 rides by it).
`ff`: `heart-rate` and `max-heart-rate` (over the pieces the zones count: readings above the ceiling ignored when there
is an FTHR, a gap over 60 s counting for nothing) and `impulse` (the first selected model's, from the stored impulses).
Two new quantities, km/h and bpm, plain numbers with the unit in the heading, as the gradient.  The ride's section of the
summary gives the greatest speed.  The ride's shape (kind, furthest from the start) was left out: the author, "it is
already implicit in the name".  Seen on the author's rides: `max-heart-rate` is 192 on many, exactly under the ceiling
(125% of an FTHR of 154): readings from a faulty sensor that the ceiling does not catch.  Rebuild: no.
Then, the author: a speed is written `kmh` everywhere (the heading `max-speed/kmh`, a total `74.2kmh`, the summary, the
plot's axis), and the last column of the activities' table is headed `from` (the place, and the name), not `place / name`.
And the plot's axis of time from the start, and its pointer, write a time as the program does (`12h34m56s`, as
`exactInterval`), where they wrote `h:mm`.

The faults of a heart-rate sensor, found by their shape (2026-12-09, the author's suggestion), in place of the ceiling
(125% of the FTHR, 192 bpm for the author, whose maximum is about 210: it dropped real efforts on five rides, 196 to 201
bpm).  `calc.cleaned`: readings that stay within 5 bpm for 30 minutes are not a heart (2022-05-17: 242 to 245 bpm for
three hours, a range of 2; the steadiest real ride of 1,006 ranges 9 over 30 minutes, and four real ones 4 over 10
minutes, so 10 minutes was too short to tell), and a reading more than 30 bpm from the median of the 31 s around it is a
spike (112 readings in 6.16 million; 24 rides have one or more, at most 29).  2021-08-13 (54 to 212, with 195 for ten
minutes at the start, which a dry strap can give) is kept: the author judged it real.  The FTHR no longer decides which
readings count, so no maximum heart rate in the profile was needed.  Working out every impulse: 3.2 s with the filter,
0.65 s with none.  A FIT heart rate is a byte (255: none), so no reading is above 254.  Rebuild: the impulses are worked
out again by themselves (`delete from impulse`, or a rebuild).

The greatest speed, again (2026-12-09).  A ride of 2016 with no GPS had 5.2 kmh: its device wrote a reading every 8 to
12 s, and a window with a gap over 5 s was not counted.  The gap allowed is now 30 s (a pause with the timer stopped
leaves longer), which changed 161 rides, nearly all of 2016 to 2018, by 10 to 15 kmh (2016-10-04: 38.3).  Readings that
hold for 8 s let a single spike through (2017-01-31: one reading of 100.3 kmh made 74.0), so a reading more than 40 kmh
above the median of the 31 s around it is dropped (71 readings of 6.3 million are that far either way; below is a stop,
which is real).  The median of the readings near each is `readings/medians`, which the heart rate's spikes use too.
Sorting every ride by `max-speed`: 4.5 s (1.8 s before); storing it is in TODO.  Rebuild: no.

Step 4a (2026-12-09): the map's frames `gates` and `efforts` of the activities moved from `climbs` to `segments`
(`segments/mapframes.nim`, `mapfeatures.nim`, with their scripts and styles; the saved templates keep their names).  Each
segment is named as its kind says: `SegmentKind` has `one` ("climb") and `tables` (what `describe` reads, which a frame
that asks it reads: a test checks a frame's reads against its tables and its kinds'), and the features carry `segment`
and `segments`, which the popups ("Cerro (climb)") and the gates' caption ("3 climbs with their gates") show.  The note
that activities have no climbs worked out is the `climbs` frame's alone (the author chose it over a check each kind
contributes).  The climbs subject draws its gates with `segments.gatesOf`.  `isoUtc` moved to `library/time`, as
`segments` cannot import `activities`.  `climbs/attempts.nim` was looked at for what is generic: its attempts and riders
are `segments/ranks` already; the rest is `nch climbs`' output (4c).

Step 4b (2026-12-09), reduced by the author to editable landmarks: no long climbs found whole (the second pass at a lower
`phi` had been an experiment), no segments made by hand (perhaps later), so no `nch segments` while climbs are the only
kind; `nch landmarks` and `nch users` stay where they are (their reach-ups `names/rides` and `user/has` with them); the
cache manifest went to TODO "Independent".  Detected segments will be designed and built together, after the seventh
review (the author: not a design before it and the building after).  Landmarks are the second editable type
(dev/editable-objects.md): `--edit NAME [--rename NEW] [--at ...] [--size ...]`, `--names PATTERN...` to list, and
`--names PATTERN... --delete` in place of `--delete NAME`.

The first of the order at the top (2026-12-11).  Listings (`nch activities`, `nch climbs`) printed the first of their
order last, next to the prompt, as the bottom of the terminal was where the eye was.  Once a list that does not fit is
shown in the window, the top is where one starts, so the first of the order is at the top, everywhere (printed, piped
and in the window, which opens at its top: the choice of where it opened went).  The last line ("done: ...") stays at
the bottom, under the rows.  Rebuild: no.

A failed download no longer stops the naming (2026-12-16).  The principle of 2026-11-05 (download failures stop the
command with the reason, no "later" for a bad connection) was written to remove the half-states names had then
(`nsLater`, `name_checked`, a pending count); upkeep has since made null "not named yet", filled by the tasks at the
next import or command, so the principle saved no code, and one tile that could not be had (a dropped connection, a
marked empty tile) stopped the naming of every segment.  The author's rule now (CLAUDE.md, errors): a download that
fails is warned of and not retried in the same run (`Downloads` remembers the addresses that failed for as long as it
lives, one piece of work); the work that does not need it goes on, what needs it is left "not yet named", no other
source is tried in its place, and the next run that would fetch it tries again.  For the climbs and the activities,
whose places come a country file at a time, it changes little; for the segments, a tile at a time, it is the
difference.  `nch climbs --edit NAME --auto` lost its own handling of the error.  Rebuild: no.

Where the names of roads come from (2026-12-15).  Segments are named by their roads.  OpenStreetMap's Overpass server turned
away automated use (two tries: 504, then 502 at capacity), and an extract is 354 MB for Chile alone, and another for every
new country; the vector tiles of OpenFreeMap were 13.6 MB for the 223 tiles of the trial, in 21 s, and what is kept of them
6.3 MB.

Detected segments (2026-12-15 and 16): the stretches many rides share, as Strava's, beside the climbs.  What climbs and
segments share became the internal `sectors` package (route, gates, efforts, ranks, naming's last resort, selection,
map drawing), each kind a table of its own package keyed by `sector_id`; "segment" is what a person sees.  **The first
version** joined the steps between cells ridden by many rides into chains, in passes of falling limits (20, 10, 5, 3
rides) so that a busy road was found whole before a lower limit cut it into branches, and replaced pieces by a road
ridden more.  It depended on the order the rides came in (the chains made stayed made), so importing the same rides in
two batches gave other segments, and it was dropped.  **The design now** (the author's model: rides as paths through
a graph of cells, segments as the paths ridden whole by many) is the same whatever the order: (1) each ride is its path
of 400 m cells; (2) a suffix automaton of all the paths (`automaton.nim`, about 50 ms) gives the paths ridden end to
end by at least k rides that no longer path through them is, for k = 20, 10, 5 and 3 pooled (k = 3 alone found the
busy roads only inside long rare routes: the Farellones climb only in a 20.7 km route of 4 rides), 500 m or more; (3)
they are chosen whole, best first by rides × length, each unless more than a fifth of its steps are taken already;
(4) at each import the stored segments are reconciled with the choice: a segment whose path is no longer chosen is
deleted with its efforts (a retired one is kept, and its path not made again), a new path is cut from the ride of
median length (up to five tried) and dropped if under 500 m, half along a climb, or ridden through both gates by fewer
than 3 rides; a path that could not be made is remembered (`segment_unmade`) until its count of rides changes, and the
import says how many and why.  **The cells are 400 m**: at 200 m and 300 m the G-345 and the Farellones climb came in
pieces (at 400 m: 26 km and 16.5 km whole, the hairpins inside a few cells); the cost is in town, where streets a block
apart share cells.  **The ends** are not the cells' edges (up to a cell from the junction, a gap between two segments
meeting there, and 31 paths too short once the end cells were cut off): the ride is followed out through each end cell
while nine rides in ten passed within 25 m of it, and the gate is put 50 m back inside, so that a ride turning in
there crosses it; the naming then looks for the road the ride meets (crosses, or turns off or onto) within 100 m of
each gate, as the junctions the rides turn at are seldom crossings.  **Tried and dropped**, measured on the real rides
with a replay month by month: trimming a candidate into the parts not yet taken (530 segments and 16,349 efforts, but
111 dropped in a month when no ride went there, against 32, and busy roads cut where their count changed); cleaning
the flicks between neighbouring cells (no clear difference); closed paths in place of maximal ones (far too many); 300
m cells; hysteresis at the cells' edges (fewer overcounted segments, the climbs no better, twice the churn).  The real
rides give 147 segments, 2,388 efforts (the first version: 468 segments, about 14,000 efforts), half of them
on routes over 4 km; segments come and go as rides are added (about 11 a month, most living on in a longer one).  Still
to come: `nch segments`.  Rebuild: `~/reboot.sh`.
