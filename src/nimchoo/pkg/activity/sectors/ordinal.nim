## The number of a sector among those that share its name (`sector.name_n`, shown as a subscript: "Farellones₃").  Given
## when the sector gets its name and then kept: the next number after the highest one ever given to a sector with that
## name (`sector_name_number` remembers it; retired sectors count), so **a number is never given twice**, even after the
## sector that had it is renamed or deleted, and a sector renamed away and back gets a new one.  The numbers of a name
## that no sector has any more are forgotten when sectors are deleted (`forgetUnheld`): deleting every sector starts
## them again, as in a new database.  Names are compared folded (case, accents and the spaces at the ends do not
## matter); a sector not yet named has no number.  Pure SQL on the tables.

import ../../../core/errors
import ../../resource/db/[statement, store]

{.push raises: [].}

proc assignNumber*(st: Store, id: int64) {.raises: [StoreError].} =
  ## Give the sector its number among the sectors with its name (as it is now: call this after the name is set; one
  ## with no name gets none), and remember it as the highest given for that name.
  st.db.execute(
    """update sector set name_n = max(
        coalesce((select highest from sector_name_number where name = fold(trim(sector.name))), 0),
        coalesce((select max(s2.name_n) from sector s2
                   where s2.id <> sector.id and fold(trim(s2.name)) = fold(trim(sector.name))), 0)) + 1
      where id = :id and name is not null""",
    id = id,
  )
  st.db.execute(
    """insert into sector_name_number(name, highest)
        select fold(trim(name)), name_n from sector where id = :id and name is not null
        on conflict(name) do update set highest = max(highest, excluded.highest)""",
    id = id,
  )

proc forgetUnheld*(st: Store) {.raises: [StoreError].} =
  ## Forget the numbers of the names that no sector has (after sectors are deleted: deleting every sector starts the
  ## numbers again, as in a new database).
  st.db.execute(
    """delete from sector_name_number where name not in
        (select fold(trim(name)) from sector where name is not null)"""
  )
