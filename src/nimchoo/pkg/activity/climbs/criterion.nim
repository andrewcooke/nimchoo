## What `climbs` offers `nch activities`: the criterion `--climbs TEXT...`, the activities that have an effort on a
## climb whose name holds the text.  It is contributed to the point `activities/criteria` (see package.nim); the
## condition reads `effort`, a table of this package, which `activities` could not read by itself.

import std/[options, strutils]
import ../../../core/errors
import ../../library/args/args
import ../../resource/db/sqltext
import ../../spine/user/session
import ../activities/criterion
import ../sectors/byname
import ./[completion, sectorkind]

{.push raises: [].}

func onClimbs*(ids: seq[int64]): Sql =
  ## True for the activities that have an effort on one of these climbs.
  sqlOf(
    "exists (select 1 from effort e where e.activity_id = a.id and e.sector_id in (select value from json_each(:climbs)))"
  )
    .with("climbs", jsonList(ids))

proc resolveClimbs(
    st: Session, values: seq[string]
): Resolution {.raises: [StoreError].} =
  ## The climbs whose name as shown ("Farellones₂", retired ones too) holds each text, whatever its case and accents
  ## ("farellones 2" and "farellones2" mean "farellones₂" as well).  A text
  ## that no climb has is an error.
  var texts: seq[string]
  for v in values:
    if v.strip.len > 0:
      texts.add v.strip
  if texts.len == 0:
    raiseStore("`--climbs` needs some text")
  var ids: seq[int64]
  for (t, hits) in sectorsNamed(st, climbKind, texts, retiredToo = true):
    if hits.len == 0:
      raiseStore(noneNamed(climbKind, t, retiredToo = true))
    for id in hits:
      if id notin ids:
        ids.add id
  result.condition = onClimbs(ids)

let climbCriterion* = Criterion(
  doc: OptDoc(
    names: @["--climbs"],
    metavar: some("TEXT..."),
    help: ~"activities that have an effort on a climb whose name (as `nch climbs --all` shows it) contains any of the TEXTs: `--climbs farellones` (all of them), `--climbs farellones₂` (or \"farellones 2\") (one); retired climbs too.  It is an error if no climb has the text",
    arity: aList,
    completion: completesFrom(completeClimbWords),
  ),
  tables: @["climb", "sector", "sector_name_number", "effort"],
  resolve: resolveClimbs,
) ## the criterion `--climbs`
