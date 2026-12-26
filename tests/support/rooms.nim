## In tests, a number of columns stands for a room that wide where literal text is not marked (as in colour):
## `ruled(lines, 80)`; and two, a window.  A test of what is drawn without colour says so: `room(80, dwPlain)`.

import nimchoo/core/line

converter windowOf*(size: tuple[columns, rows: int]): Room =
  ## A window so wide and so high (`v.stepped(m, (60, 20))`).
  room(size.columns, rows = size.rows)

converter roomOf*(columns: int): Room =
  room(columns)

func high*(r: Room, rows: int): Room =
  ## The room as a window `rows` high.
  room(r.columns, r.drawing, rows)
