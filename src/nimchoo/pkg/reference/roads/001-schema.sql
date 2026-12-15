-- Roads: the named roads of the map tiles read (`roads.nim`), the named cycle routes and the parks, to name segments.

-- The tiles whose roads are in `road` (`z/x/y`), so that each is read once.
create table road_tile (
  tile text primary key) strict, without rowid;

-- A named road's line in a tile (a road is cut at the edges of the tiles, and may be in several lines): its name, and
-- its class as the map gives it (`primary`, `minor`, `cycleway` ...).
create table road (
  id integer primary key,
  tile text not null references road_tile(tile) on delete cascade,
  name text not null,
  class text not null,
  line blob not null) strict;
select RecoverGeometryColumn('road', 'line', 4326, 'LINESTRING', 'XY');
select CreateSpatialIndex('road', 'line');
create index road_tile_roads on road(tile);

-- The tiles of cycle routes (`12/x/y`, `routesource.nim`) whose routes are in `cycle_route`, so that each is read once.
create table route_tile (
  tile text primary key) strict, without rowid;

-- A piece of a named cycle route in a tile (a piece in several routes is here once for each): its name, and its network
-- (`LOC`, `REG`, `NAT`, `INT`: local to international).
create table cycle_route (
  id integer primary key,
  tile text not null references route_tile(tile) on delete cascade,
  name text not null,
  network text not null,
  line blob not null) strict;
select RecoverGeometryColumn('cycle_route', 'line', 4326, 'LINESTRING', 'XY');
select CreateSpatialIndex('cycle_route', 'line');
create index cycle_route_tiles on cycle_route(tile);

-- The tiles of parks (`10/x/y`, from the map) whose parks are in `park`, so that each is read once.
create table park_tile (
  tile text primary key) strict, without rowid;

-- The outline of a named park or reserve in a tile (a closed ring; a park in several tiles, or of several parts, has
-- several), and its class as the map gives it (`nature_reserve`, `protected_area` ...).
create table park (
  id integer primary key,
  tile text not null references park_tile(tile) on delete cascade,
  name text not null,
  class text not null,
  line blob not null) strict;
select RecoverGeometryColumn('park', 'line', 4326, 'LINESTRING', 'XY');
select CreateSpatialIndex('park', 'line');
create index park_tiles on park(tile);
