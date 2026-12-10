-- The readings of an activity (the `readings` package: heart rate, speed, altitude, position ...) as arrays
-- (series/arrays.nim), a row for each activity and reading it has: the times as gaps in seconds, each from the reading
-- before (the first from start_epoch, so 0), in unsigned LEB128 (a byte a gap under two minutes), and the values as
-- little-endian float64s in the reading's unit, one a time (two for a position: latitude then longitude, in degrees).
-- The positions are those left by the cleaning (importer/clean.nim).  Written once at import, and never changed.
create table series (
  activity_id integer not null references activity_all(id) on delete cascade,
  reading text not null,          -- its name: 'heart_rate', 'altitude', 'position' ...
  start_epoch integer not null,   -- the time of the first reading
  n_readings integer not null,
  gaps_s blob not null,
  values_f64 blob not null,
  primary key (activity_id, reading)) strict, without rowid;
