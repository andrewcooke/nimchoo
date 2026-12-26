-- Sectors, and the times of rides over them (dev/segments.md).
--
-- A sector is a stretch of road that can be ridden again (its kind is the table of another package that holds it: now, a climb, `climb` of `climbs`).  It is shared by all users
-- of the database, so that they can compare.  It is a copy: it has its own route and refers to no
-- ride, so it stays when rides are deleted or imported again.
--
-- The name is text made from what is near the sector (`climbs/naming`, `segments/naming`), a copy and not a link: null
-- until it is made (it always can be, at the last its position: `sectors/lastresort`; but not with `--no-network`, or
-- no network, or a damaged route), never blank.
-- manual is 1 for a name the author gave (`nch climbs --names NAME --rename NEW`): the system never changes it.
create table sector (
  id integer primary key,
  length_m real not null,
  found_epoch integer,                -- when the ride it was first found on began (a note, not a link)
  name text check (name is null or trim(name) <> ''),
  manual integer not null default 0 check (manual in (0, 1)),
  -- hidden from the lists, as a segment can be hidden on Strava.  Nothing is deleted: it keeps its efforts and its number
  -- among the climbs of its name (`name_n`, so that the gap shows), it still takes the efforts of new rides, and it still
  -- counts as a stored climb when a new one is looked for (or the next ride would make it again).
  retired integer not null default 0 check (retired in (0, 1)),
  route blob,
  -- the number among the sectors that share the name ("Farellones₃"): given when the sector gets its name, and kept
  -- (null until it has had one)
  name_n integer,
  -- the name the program had found when a change forgot it (null again: a landmark made or deleted near its top), so
  -- that a name found again the same keeps its number among the sectors of that name (`edit.setFoundName`); null when
  -- nothing was forgotten
  name_was text) strict;
select RecoverGeometryColumn('sector', 'route', 4326, 'LINESTRING', 'XYZ');       -- longitude, latitude, altitude
select CreateSpatialIndex('sector', 'route');

-- One pass of a ride over a sector (a lap is another row).  It belongs to the user of the ride, and
-- goes with the ride or with the sector.  The time is from gate to gate, stops included.
create table effort (
  sector_id integer not null references sector(id) on delete cascade,
  activity_id integer not null references activity_all(id) on delete cascade,
  start_epoch real not null,          -- Unix seconds, UTC, interpolated at the start gate
  finish_epoch real not null,
  elapsed_s real not null,            -- finish_epoch - start_epoch
  start_m real not null,              -- metres along the ride at the start gate
  primary key (sector_id, activity_id, start_epoch)) strict, without rowid;

-- SQLite does not index a foreign key by itself: without this, deleting an activity (and any 'activity_id in (...)') scanned every effort.
create index effort_activity on effort(activity_id);

-- The cells of the grid (geo/cells.nim) round the two gates of a sector: its first point (which 0) and its last (which 1), so
-- that the rides that may have gone over it are found by a join on the integer cell (`route_cell` has the cells of each ride).
-- A gate is a line across the route 25 m each side of the point; a ride that crosses it has a sample within half a gap of
-- the crossing, so the cells within 100 m of the point (a block as many cells either way as 100 m is at the latitude of the
-- point: cell_dx, cell_dy) hold a sample of it unless the gap is over 150 m (a GPS dropout).  The trigger fills it whenever a
-- sector is made, whoever makes it; a route is never changed once made, so nothing else needs to.  Delete 100.0 here and nowhere
-- else to change the margin (and fill it again: `nch climbs --all --delete`, then `nch climbs`).
create table sector_gate_cell (
  sector_id integer not null references sector(id) on delete cascade,
  which integer not null check (which in (0, 1)),
  cell integer not null,
  primary key (sector_id, which, cell)) strict, without rowid;
create index sector_gate_cell_cell on sector_gate_cell(cell, which, sector_id);

create trigger sector_gate_cell_made after insert on sector
begin
  insert or ignore into sector_gate_cell(sector_id, which, cell)
  select new.id, g.which, cell_shift(g.c, a.v, b.v)
  from (select 0 as which, cell(ST_X(StartPoint(new.route)), ST_Y(StartPoint(new.route))) as c
        union all select 1, cell(ST_X(EndPoint(new.route)), ST_Y(EndPoint(new.route)))) g
  join (select -4 as v union all select -3 union all select -2 union all select -1 union all select 0 union all select 1 union all select 2 union all select 3 union all select 4) a on abs(a.v) <= cell_dx(g.c, 0, 100.0)
  join (select -4 as v union all select -3 union all select -2 union all select -1 union all select 0 union all select 1 union all select 2 union all select 3 union all select 4) b on abs(b.v) <= cell_dy(g.c, 0, 100.0)
  where g.c is not null and cell_shift(g.c, a.v, b.v) is not null;
end;

-- The highest number ever given to a climb of each name (the name folded as the numbering folds it: `ordinal.nim`), so that a
-- number is not given again when the climb that had it is renamed or deleted.
create table sector_name_number (
  name text not null primary key,
  highest integer not null) strict, without rowid;

-- The activities matched against the sectors (one with no positions too), so that each is matched once (the task
-- `efforts`): a sector made later is matched against them as it is made (`efforts.addMatched`).
create table efforts_done (
  activity_id integer primary key references activity_all(id) on delete cascade) strict, without rowid;

-- A retired activity has no efforts (they would count in the ranks) and is not matched (or new sectors would give it
-- efforts); shown again, the task `efforts` matches it again.
create trigger effort_retired after update of retired on activity_all
when new.retired and not old.retired
begin
  delete from effort where activity_id = new.id;
  delete from efforts_done where activity_id = new.id;
end;

-- The sectors a user has chosen, of every kind: each kind's selection (the climbs subject, `nch climbs CRITERIA
-- --select`, and an import, which chooses the climbs of the activities it imported) is the rows whose sector is of that
-- kind (`chosen.nim`), as `activity_selection` is the activities', each with its place in its kind's order (`n`, from
-- 0: not unique, as each kind counts its own).  Rows belong to the user whose selection it is; the sectors are shared.
-- A kind's selection is replaced as a whole, the others' kept.
create table sector_selection (
  user_id integer not null references user(id) on delete cascade,
  sector_id integer not null references sector(id) on delete cascade,
  n integer not null,
  primary key (user_id, sector_id)) strict, without rowid;

-- A foreign key needs an index of its own (the primary key starts with the user): deleting sectors scanned the
-- selections.
create index sector_selection_sector on sector_selection(sector_id);

-- A selection never holds a retired sector (so nothing that reads it need ask): retiring one takes it out of every
-- user's.
create trigger sector_selection_retired after update of retired on sector
when new.retired and not old.retired
begin
  delete from sector_selection where sector_id = new.id;
end;
