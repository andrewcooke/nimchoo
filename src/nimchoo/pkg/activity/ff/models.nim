## The impulses and the models of a user in the database: what a new user is given, reading them, adding, changing and
## deleting them, and which are selected.  The two are alike (a name, that is the user's own; selected or not), so each
## proc here is for either.

import std/[json, options, sequtils]
import ../../../core/[errors, ids]
import ../../library/fold/fold
import ../../resource/db/[sqltext, statement, store]
import ../../registry/subject/steps
import ../tags/tag
import ./[calc, curve]

{.push raises: [].}

type Named* = Impulse | Model ## what has a name, and belongs to a user

func tableOf(T: typedesc[Named]): string =
  when T is Impulse: "impulse" else: "ff_model"

# Which ones: a condition on the table, as `t`.

func everyOne*(): Sql =
  ## All the user's.
  sqlOf("1")

func selectedOnes*(): Sql =
  ## Those selected.
  sqlOf("t.selected")

func called(name: string): Sql =
  sqlOf("t.folded = :folded").with("folded", foldText(name))

func foundBy*(patterns: seq[TagPattern], among: Among, also: bool): Sql =
  ## Those whose names match any of the patterns (all of them, if there are none), among every one or only those
  ## selected, with the selected added if `also`.  The steps of a search (`subject/steps`).
  result = everyOne()
  if patterns.len > 0:
    result = sqlOf(
        "exists (select 1 from json_each(:patterns) p where t.folded glob p.value)"
      )
      .with("patterns", $(%patterns.mapIt($it)))
  if among == amSelection:
    result = sqlOf("(") & result & sqlOf(" and t.selected)")
  if also:
    result = sqlOf("(") & result & sqlOf(" or t.selected)")

const byName* = " order by t.folded"
  ## the order they are shown in (and the first is the first of)

proc load*(
    db: DbConn, user: UserId, T: typedesc[Impulse], which = everyOne()
): seq[Impulse] {.raises: [StoreError].} =
  ## The user's impulses, by name.
  let q =
    sqlOf(
      "select t.id, t.name, t.selected, t.gamma, t.zero, t.one from impulse t where t.user_id = :user and "
    )
    .with("user", user) & which & sqlOf(byName)
  for (id, name, selected, gamma, zero, one) in db.query(
    (ImpulseId, string, int, float, float, float), q
  ):
    result.add Impulse(
      id: id, name: name, selected: selected != 0, gamma: gamma, zero: zero, one: one
    )

proc load*(
    db: DbConn, user: UserId, T: typedesc[Model], which = everyOne()
): seq[Model] {.raises: [StoreError].} =
  ## The user's models, by name.
  let q =
    sqlOf(
      "select t.id, t.name, t.selected, i.name, t.decay_d from ff_model t join impulse i on i.id = t.impulse_id where t.user_id = :user and "
    )
    .with("user", user) & which & sqlOf(byName)
  for (id, name, selected, impulse, decayD) in db.query(
    (ModelId, string, int, string, float), q
  ):
    var m = Model(
      id: id, name: name, selected: selected != 0, impulse: impulse, decayD: decayD
    )
    for p in db.query(
      string,
      "select pattern from ff_model_pattern where model_id = :id order by pattern",
      id = id,
    ):
      m.patterns.add TagPattern(p) # (checked when it was written)
    result.add m

proc find*[T: Named](
    db: DbConn, user: UserId, _: typedesc[T], name: string
): Option[T] {.raises: [StoreError].} =
  ## The user's one called `name` (case and accents aside), if there is one.
  let found = load(db, user, T, called(name))
  if found.len > 0:
    some(found[0])
  else:
    none(T)

proc modelsOf*(
    db: DbConn, user: UserId, impulses: seq[Impulse]
): seq[Model] {.raises: [StoreError].} =
  ## The models made from any of the impulses, by name.
  load(db, user, Model).filterIt(it.impulse in impulses.mapIt(it.name))

proc writePatterns(
    db: DbConn, id: ModelId, patterns: seq[TagPattern]
) {.raises: [StoreError].} =
  db.execute("delete from ff_model_pattern where model_id = :id", id = id)
  for p in patterns:
    db.execute(
      "insert or ignore into ff_model_pattern(model_id, pattern) values (:id, :pattern)",
      id = id,
      pattern = $p,
    )

proc insert*(db: DbConn, user: UserId, i: Impulse) {.raises: [StoreError].} =
  ## Add an impulse (its id is ignored).  Raises StoreError if the name is taken or a value is bad.
  db.execute(
    """insert into impulse(user_id, name, folded, selected, gamma, zero, one)
      values (:user, :name, :folded, :selected, :gamma, :zero, :one)""",
    user = user,
    name = i.name,
    folded = foldText(i.name),
    selected = ord(i.selected),
    gamma = i.gamma,
    zero = i.zero,
    one = i.one,
  )

const itsImpulse =
  "(select id from impulse where user_id = :user and folded = :impulse)"

proc insert*(db: DbConn, user: UserId, m: Model) {.raises: [StoreError].} =
  ## Add a model (its id is ignored).  Raises StoreError if the name is taken, a value is bad, or the user has no
  ## impulse of that name.
  db.execute(
    "insert into ff_model(user_id, name, folded, selected, impulse_id, decay_d) values (:user, :name, :folded, :selected, " &
      itsImpulse & ", :decay)",
    user = user,
    name = m.name,
    folded = foldText(m.name),
    selected = ord(m.selected),
    impulse = foldText(m.impulse),
    decay = m.decayD,
  )
  writePatterns(db, ModelId(db.scalar(int64, "select last_insert_rowid()")), m.patterns)

proc update*(db: DbConn, user: UserId, old, i: Impulse) {.raises: [StoreError].} =
  ## Change the impulse `old` (by its id) to `i`.  If what it gives changes, its lumps are deleted, to be worked out
  ## again when they are wanted.
  db.execute(
    "update impulse set name = :name, folded = :folded, gamma = :gamma, zero = :zero, one = :one where id = :id",
    id = old.id,
    name = i.name,
    folded = foldText(i.name),
    gamma = i.gamma,
    zero = i.zero,
    one = i.one,
  )
  if not sameValues(old, i):
    db.execute("delete from impulse_lump where impulse_id = :id", id = old.id)

proc update*(db: DbConn, user: UserId, old, m: Model) {.raises: [StoreError].} =
  ## Change the model `old` (by its id) to `m`.
  db.execute(
    "update ff_model set name = :name, folded = :folded, impulse_id = " & itsImpulse &
      ", decay_d = :decay where id = :id",
    id = old.id,
    user = user,
    name = m.name,
    folded = foldText(m.name),
    impulse = foldText(m.impulse),
    decay = m.decayD,
  )
  writePatterns(db, old.id, m.patterns)

proc delete*[T: Named](db: DbConn, things: seq[T]) {.raises: [StoreError].} =
  ## Delete them (an impulse with its lumps and its models).
  for t in things:
    db.execute("delete from " & tableOf(T) & " where id = :id", id = t.id)

proc selectOnly*[T: Named](
    db: DbConn, user: UserId, things: seq[T]
) {.raises: [StoreError].} =
  ## Make them the user's selection, in place of the one there was.
  db.execute(
    "update " & tableOf(T) & " set selected = 0 where user_id = :user", user = user
  )
  for t in things:
    db.execute("update " & tableOf(T) & " set selected = 1 where id = :id", id = t.id)

proc startUser*(db: DbConn, user: UserId) {.nimcall, raises: [StoreError].} =
  ## Give a new user the impulse and the models that everyone starts with.
  db.insert(user, startingImpulse())
  for m in startingModels():
    db.insert(user, m)
