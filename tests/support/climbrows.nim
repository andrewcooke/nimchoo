## A climb put in the database by hand, for tests: after its sector is inserted (`insert into sector ...`), its row in
## `climb` (a climb is a sector with a row there).

import nimchoo/pkg/resource/db/statement

proc climbOfLast*(db: DbConn, gainM, gradientPct: float) =
  ## The sector inserted last is a climb, with this gain and gradient.
  db.execute(
    """insert into climb(sector_id, gain_m, gradient_pct)
       values (last_insert_rowid(), :gainM, :gradientPct)""",
    gainM = gainM,
    gradientPct = gradientPct,
  )
