## Made-up rides for tests of the best times: a database, and a ride whose distance grows steadily, with a position and
## the height of the ground under it (`userdata.fill`), as an import would leave it.

import std/os
import nimchoo/core/ids
import nimchoo/pkg/library/readings/readings
import nimchoo/pkg/library/time/time
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/user/session
from nimchoo/registry import allAccess, allFragments, extensions
import ./[arrays, userdata]

let dir = getTempDir() / "nch-test-bests"

proc fresh*(name: string): Session =
  ## A new database of its own, named for the test.
  removeDir(dir / name)
  openSession(
    dir / name / "x.db", allFragments, access = allAccess, extensions = extensions
  )

proc ride*(
    s: Session, tag: string, start: int64, mps: float, seconds = 2000
): ActivityId =
  ## A ride (`fill`: a position and the height of the ground under it) whose distance grows `mps` a second.
  fill(s, tag)
  let id = s.db.scalar(ActivityId, "select max(id) from activity")
  s.db.execute(
    "update activity_all set start_epoch = :start where id = :id",
    start = start,
    id = id,
  )
  var rows: seq[(UnixTime, float)]
  for t in 0 .. seconds:
    rows.add (UnixTime(start + t), mps * float(t))
  s.db.putSeries(int64(id), rdDistance, rows)
  id
