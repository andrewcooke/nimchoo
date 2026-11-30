## In tests, a number of columns stands for a room that wide where literal text is not marked (as in colour): `ruled(h,
## rows, 80)`.  A test of what is drawn without colour says so: `room(80, marked = true)`.

import nimchoo/core/line

converter roomOf*(columns: int): Room =
  room(columns)
