-- The tables of the importer module: imported FIT files, the activities in
-- them (one per FIT session), their breaks, routes and cells, and the
-- paths already looked at.  A time ending `_epoch` is Unix seconds UTC; one ending `_s`, seconds of duration or offset;
-- lon/lat are degrees (SRID 4326) unless the name says otherwise.  Everything belongs to a user and goes with them
-- (on delete cascade), which is how `nch --user NAME destroy` works.

create table file (
  id integer primary key,
  user_id integer not null references user(id) on delete cascade,
  name text not null,
  sha256 text not null,
  imported_epoch integer not null,
  unique (user_id, sha256)) strict;

-- One per FIT session, or per part of one.  (A FIT file has one "activity" message and under it one or
-- more "session" messages, each a stretch of one sport: a triathlon has three.)
-- `session` is its index in the file; `part` which part of it, from 0 (a session is cut at a break of more than
-- 12 hours, importer/extract.nim: almost always 0, the whole).  The user is the file's.  Nothing here is copied from
-- the file's summary (the sport is a tag, tags/sport.nim; the active time is worked out, importer/active.nim).
-- Every activity, the retired too: what reads activities reads the view `activity` (below), which leaves those out.
create table activity_all (
  id integer primary key,
  file_id integer not null references file(id) on delete cascade,
  session integer not null,
  part integer not null default 0,
  start_epoch integer not null,
  end_epoch integer not null,
  distance_m real,           -- the ground covered, from the records (importer/extract.distanceOf)
  -- Where it started and what it is called, text made from its route (see names/activity.nim).
  -- null: not named yet (the next `nch import` does it); "": looked at, nothing to say.
  start_place text,
  name text,
  start_point blob,          -- see below
  end_point blob,
  -- The riding: from the first start of the timer to its last stop, without the empty bits at either end (importer/
  -- extract.nim).  The stretches of riding are the riding cut at its breaks (`ride_break`).
  riding_start_epoch integer not null,
  riding_end_epoch integer not null,
  -- The zone the file gives (its device's clock less UTC, in seconds: format/fit/activity.nim), used where `zone` is not
  -- known, and checked against it; null if the file does not say.  `nch activities --starts` reads times in the
  -- computer's zone and warns when this would change the answer.
  file_offset_s integer,
  -- The activity's zone, from where it started (names/activity.nim: the zone of the places near its start, and its offset
  -- then from the IANA rules).  Null: not known (the zone is worked out when the activity is named).
  zone text,
  zone_offset_s integer,
  -- Retired (`nch activities --retire`): kept, so that its file is not imported again, but out of sight.
  retired integer not null default 0 check (retired in (0, 1)),
  unique (file_id, session, part)) strict;
-- Where the activity started (its first position), for "starts near here".  NULL if the file
-- has no positions.  Written when the activity is imported.
select RecoverGeometryColumn('activity_all', 'start_point', 4326, 'POINT', 'XY');
select CreateSpatialIndex('activity_all', 'start_point');
-- Where it ended (its last position), written with the start: with it, what says where the rider lives (no index: nothing
-- looks for the activities that ended near a place).
select RecoverGeometryColumn('activity_all', 'end_point', 4326, 'POINT', 'XY');

-- The activities not retired: what every package reads.  (Only what must see the retired reads `activity_all`.)
create view activity as select * from activity_all where retired = 0;

-- The activities that overlap in time (`overlapSql`: the same ride imported twice) are found by their starts.
create index activity_all_start on activity_all(start_epoch);

-- Pairs of activities that overlap but are not duplicates (`nch activities --distinct`: a ride and a run at once, two
-- people's rides), the lower id first.
create table activity_distinct (
  lo_id integer not null references activity_all(id) on delete cascade,
  hi_id integer not null references activity_all(id) on delete cascade,
  primary key (lo_id, hi_id),
  check (lo_id < hi_id)) strict, without rowid;

-- A foreign key needs an index of its own.
create index activity_distinct_hi on activity_distinct(hi_id);

-- The breaks of an activity's riding, each with its kind (importer/stretch.nim, `BreakKind`): 'manual' (the rider
-- stopped the timer), 'carried' (a car, a train), 'pause' (the device paused and the rider stayed put) and 'error' (the
-- GPS jumped and never came back: no time is missing).  A blink of the timer is no break and is not here.  Each user
-- takes the kinds it needs: the stretches of riding (in which climbs are looked for, so an effort lies within one; the
-- impulses; the route's parts) are the riding cut at 'manual', 'carried' and 'error'; a plot over time breaks at
-- 'manual', 'carried' and 'pause'.  Intervals on the activity's time axis: samples do not refer to them.  Written at
-- import, in time order, inside the riding.
create table ride_break (
  activity_id integer not null references activity_all(id) on delete cascade,
  start_epoch integer not null,   -- the end of the stretch before
  end_epoch integer not null,     -- the start of the one after
  kind text not null,             -- its name in BreakKind: 'manual', 'carried', 'pause', 'error'
  primary key (activity_id, start_epoch, kind)) strict, without rowid;

-- The route of an activity as one geometry, a part for each stretch of riding, so that
-- "passes near here", GeoJSON and GPX are queries and not scans of the positions.  Derived from
-- the positions and the stretches when the activity is imported, in the same transaction.  Parts of
-- fewer than two points are left out, and an activity with no part has no row.  (SpatiaLite
-- cannot put geometry on WITHOUT ROWID tables, so this is an ordinary table.)
create table route (
  activity_id integer primary key references activity_all(id) on delete cascade,
  geom blob) strict;
select RecoverGeometryColumn('route', 'geom', 4326, 'MULTILINESTRING', 'XY');
select CreateSpatialIndex('route', 'geom');

-- Every path `nch import` has looked at, with the size and modification time it
-- had then.  A path whose size and time have not changed is skipped without
-- reading it.  file_id is set if the file was imported (or is a copy of one that
-- was); failure and message are set instead if it could not be imported.
create table seen_file (
  user_id integer not null references user(id) on delete cascade,
  path text not null,
  size_bytes integer not null,
  modified_epoch integer not null,
  file_id integer references file(id) on delete cascade,
  failure text,
  message text,
  primary key (user_id, path)) strict, without rowid;

-- A foreign key needs an index of its own (the primary key starts with the user): deleting a file scanned the table.
create index seen_file_file on seen_file(file_id);

-- Where an activity went, as the cells of a grid (geo/cells.nim; in SQL the function cell(lon, lat)): one row for each
-- visit, a run of consecutive samples in one cell, with the times of its first and last sample (`in_epoch`, `out_epoch`).  Questions about places (what is
-- near a route, which rides pass a climb, a heat map) are joins on the integer cell.  Written by the importer from the
-- samples, in the same transaction as them (importer/visits.nim).  Visits of an activity do not overlap in time.
create table route_cell (
  activity_id integer not null references activity_all(id) on delete cascade,
  cell integer not null,
  in_epoch integer not null,
  out_epoch integer not null,
  primary key (activity_id, in_epoch)) strict, without rowid;
create index route_cell_cell on route_cell(cell, activity_id);
