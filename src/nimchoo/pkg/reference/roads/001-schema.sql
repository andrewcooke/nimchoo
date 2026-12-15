-- Roads: the named roads of the map tiles read (`roads.nim`), to name the sectors.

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
