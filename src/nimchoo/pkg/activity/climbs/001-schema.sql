-- Climbs: what makes a segment (`segments`) a climb, the activities looked at for them, and the climbs selection.

-- What makes a segment a climb (a segment's kind is the table that holds it, and a climb is a segment with a row here).
-- It goes with its segment.
create table climb (
  segment_id integer primary key references segment(id) on delete cascade,
  gain_m real not null,
  gradient_pct real not null,
  category text) strict;              -- 4, 3, 2, 1 or HC; null if too small to have one

-- The activities looked at for climbs (one with no positions too), so that each is looked at once.
create table climbs_done (
  activity_id integer primary key references activity_all(id) on delete cascade) strict, without rowid;

-- The climbs a user has chosen: the climbs subject (`nch climbs CRITERIA --select`, and an import, which chooses the climbs of
-- the activities it imported), as `activity_selection` is the activities', each with its place in the selection's
-- order (`n`, from 0).  Rows belong to the user whose selection it is; the climbs are shared.  Replaced as a whole.
create table climb_selection (
  user_id integer not null references user(id) on delete cascade,
  segment_id integer not null references segment(id) on delete cascade,
  n integer not null,
  primary key (user_id, segment_id),
  unique (user_id, n)) strict, without rowid;

-- A foreign key needs an index of its own (the primary key starts with the user): deleting the climbs scanned the selections.
create index climb_selection_segment on climb_selection(segment_id);

-- A selection never holds a retired climb (so nothing that reads it need ask): retiring one takes it out of every user's.
create trigger climb_selection_retired after update of retired on segment
when new.retired and not old.retired
begin
  delete from climb_selection where segment_id = new.id;
end;

-- A retired activity was not looked at; shown again, it is (its climbs may have been found in no other ride).
create trigger climbs_done_retired after update of retired on activity_all
when new.retired and not old.retired
begin
  delete from climbs_done where activity_id = new.id;
end;

-- Pairs of near copies that are not duplicates (`nch climbs --distinct`: two roads close together), the lower id first.
create table climb_distinct (
  lo_id integer not null references segment(id) on delete cascade,
  hi_id integer not null references segment(id) on delete cascade,
  primary key (lo_id, hi_id),
  check (lo_id < hi_id)) strict, without rowid;

-- A foreign key needs an index of its own.
create index climb_distinct_hi on climb_distinct(hi_id);
