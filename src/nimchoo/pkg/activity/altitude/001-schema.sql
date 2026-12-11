-- The height of the ground under each position of an activity's track, from a terrain model (altitude/terraintiles.nim),
-- as arrays (altitude/stored.nim): the times of the positions that have a height, as gaps in seconds in LEB128, and the
-- heights in decimetres, each the change from the one before, zigzagged into LEB128.  Raw: the ride's altitude, the
-- device's and these blended, is worked out when it is read (altitude/blend.nim).  A row for each activity with a track
-- whose heights have been looked up (none yet: no row; a failure is never stored), written once and never changed.
create table terrain (
  activity_id integer primary key references activity_all(id) on delete cascade,
  start_epoch integer not null,   -- the time of the first height (of the first position, if none has one)
  n_heights integer not null,
  gaps_s blob not null,
  heights_dm blob not null) strict;

-- The height each activity climbed (altitude/ascent.nim), worked out from its altitude once its terrain heights are
-- stored, after an import.
create table ride_ascent (
  activity_id integer primary key references terrain(activity_id) on delete cascade,
  ascent_m real not null) strict;
