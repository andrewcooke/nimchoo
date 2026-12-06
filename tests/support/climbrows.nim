## A climb put in the database by hand, for tests: after its segment is inserted (`insert into segment ...`), its row in
## `climb` (dev/segments.md: a climb is a segment with a row there).

import std/options
import nimchoo/pkg/resource/db/statement

proc climbOfLast*(db: DbConn, gainM, gradientPct: float, category = none(string)) =
  ## The segment inserted last is a climb, with this gain, gradient and category.
  db.execute(
    """insert into climb(segment_id, gain_m, gradient_pct, category)
       values (last_insert_rowid(), :gainM, :gradientPct, :category)""",
    gainM = gainM,
    gradientPct = gradientPct,
    category = category,
  )
