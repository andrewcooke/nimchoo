## A database with one ride with heart rate (`2018-08-27-rec.fit`), named, selected, and an FTHR (unless told
## otherwise), for the tests of what is worked out from the impulses (the views of `models`).  Each world has its own
## cache (`NCH_CACHE`): a test that uses one ends with `useTestCache()`.

import std/os
import nimchoo/pkg/library/bytes/bytes
import nimchoo/pkg/library/warnings/warnings
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/format/fit/load
import nimchoo/pkg/spine/series/step
import nimchoo/pkg/spine/user/session
from nimchoo/registry import allAccess, allFragments, extensions
import ./[choochoo, shims]

let dir = getTempDir() / "nch-test-rides"

proc world*(
    name: string, fthr = true, ride = "2018-08-27-rec.fit"
): tuple[db, cache: string] =
  ## One ride with heart rate (`ride`, of choochoo's personal test files), selected, and (if `fthr`) an FTHR.
  removeDir(dir / name)
  createDir(dir / name)
  result = (dir / name / "x.db", dir / name / "cache" / "user")
  putEnv("NCH_CACHE", dir / name / "cache")
  let s =
    openSession(result.db, allFragments, access = allAccess, extensions = extensions)
  defer:
    s.close()
  var ws: seq[Warning]
  discard s.importFile(
    loadProfile(sdkProfile),
    "r.fit",
    readBytes(testSource / "personal/" & ride),
    ws,
    @[seriesStep],
  )
  s.db.execute(
    "insert into activity_selection(user_id, activity_id, n) select :userId, id, (select count(*) from activity_selection where user_id = :userId) + row_number() over (order by start_epoch desc, id desc) - 1 from activity",
    userId = s.userId,
  )
  s.db.execute("update activity_all set start_place = 'Here', name = 'There'")
    # (named, as an import with the network would: a view would otherwise try to)
  if fthr:
    s.db.execute(
      "insert into user_profile(user_id, fthr_bpm) values (:userId, 154)",
      userId = s.userId,
    )
