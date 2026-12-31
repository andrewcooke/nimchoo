## What is done with the climbs after an import (sectors/imported.nim): the climbs of the new activities are the
## climbs selection.

import std/[sequtils, unittest]
import nimchoo/core/[extension, globals, ids, markup]
import nimchoo/pkg/library/ui/style
import nimchoo/pkg/resource/db/statement
import nimchoo/pkg/spine/importer/after
import nimchoo/pkg/spine/user/session
import nimchoo/pkg/registry/upkeep/step
import nimchoo/pkg/activity/climbs/sectorkind
import nimchoo/pkg/activity/sectors/[chosen, imported]
from nimchoo/registry import extensions
import ../../support/[climbdata, env, shims]

let
  ctx = quietContext(Globals(offline: true))
  selectNewClimbs = selectNew(climbKind, "went up none")

useTestCache() # (the places are looked for in the test cache, never the real one)

suite "climbs: after an import":
  test "the point has the contribution":
    check extensions.get(afterImportPoint).anyIt(it.failed == selectNewClimbs.failed)

  test "the climbs of the new activities are the climbs selection, in the selection's style":
    let s = climbdata.fresh("climbs-imported-select")
    defer:
      s.close()
    addRide(s, "default", "old", 1_000_000, 5.0, eastbound(5.0))
    let old = s.db.scalar(int64, "select max(id) from activity")
    discard workOut(s)
    discard selectNewClimbs.run(s, @[ActivityId(old)], ctx)
    check chosenOf(s, climbKind).len == 1
    addRide(s, "default", "flat", 2_000_000, 5.0, @[0.0, 5.0, 10.0])
    let flat = s.db.scalar(int64, "select max(id) from activity")
    discard workOut(s)
    let said = selectNewClimbs.run(s, @[ActivityId(flat)], ctx)
    check chosenOf(s, climbKind).len == 0 # (they went up none: it is empty)
    discard selectNewClimbs.run(s, @[ActivityId(old)], ctx)
    check selectNewClimbs.run(s, @[], ctx).len == 0
    check chosenOf(s, climbKind).len == 1
      # (an import that added nothing leaves it alone)
    check said[^1].line == ~"selected no climbs (the new activities went up none)"
