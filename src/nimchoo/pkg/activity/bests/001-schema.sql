-- The best times of the rides: for each ride and target (bests/targets.nim: a distance, or the gain of a climb), the
-- fastest stretch of the ride that covers it (bests/windows.nim, bests/gains.nim).  A ride that does not reach a target has no row for it.
create table best (
  activity_id integer not null references activity_all(id) on delete cascade,
  target integer not null,        -- bests/targets.nim's Target by its number, in the order shown
  start_epoch real not null,      -- Unix seconds, where the stretch began
  elapsed_s real not null,        -- stops included
  start_m real,                   -- the ride's distance from its start where it began; null without one
  primary key (activity_id, target)) strict, without rowid;

-- A best time is ranked among those over its target (`ranks`): without this, every row was read for each.
create index best_target on best(target);

-- The activities looked at for best times (one that reaches no target too), so that each is looked at once.
create table bests_done (
  activity_id integer primary key references activity_all(id) on delete cascade) strict, without rowid;
