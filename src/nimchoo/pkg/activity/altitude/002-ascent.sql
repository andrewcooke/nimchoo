-- The height each activity climbed (altitude/ascent.nim), worked out from its altitude once its terrain heights are
-- stored, after an import.  Derived: a change to how the ascent is worked out adds a fragment that empties this table,
-- and the next import fills it again.
create table ride_ascent (
  activity_id integer primary key references terrain(activity_id) on delete cascade,
  ascent_m real not null) strict;
