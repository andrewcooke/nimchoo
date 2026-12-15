## A climb put in the database by hand, for tests: after its sector is inserted (`insert into sector ...`), its row in
## `climb` (a climb is a sector with a row there).

import std/options
import nimchoo/pkg/resource/db/statement

proc climbOfLast*(db: DbConn, gainM, gradientPct: float, category = none(string)) =
  ## The sector inserted last is a climb, with this gain, gradient and category.
  db.execute(
    """insert into climb(sector_id, gain_m, gradient_pct, category)
       values (last_insert_rowid(), :gainM, :gradientPct, :category)""",
    gainM = gainM,
    gradientPct = gradientPct,
    category = category,
  )
