-- Segments: what makes a sector (`sectors`) a segment, a path of cells ridden often, and the paths that could not be made
-- segments.

-- What makes a sector a segment.  It goes with its sector.  The path is its cells (`detect.keyOf`), by which it is known
-- again when the paths are chosen anew.  The leads are the ride it was cut from through the cells at its two ends (null
-- if the ride had no line there), where the roads that cross at its ends are looked for when it is named.
create table segment (
  sector_id integer primary key references sector(id) on delete cascade,
  path text not null unique,
  lead_in blob,
  lead_out blob) strict;
select RecoverGeometryColumn('segment', 'lead_in', 4326, 'LINESTRING', 'XY');
select RecoverGeometryColumn('segment', 'lead_out', 4326, 'LINESTRING', 'XY');

-- The chosen paths that could not be made segments (no ride could be cut there, too short once cut, along a climb, or
-- too few efforts), with the rides that went along them then: one is tried again only when that number changes.
create table segment_unmade (
  path text primary key,
  n_rides integer not null) strict, without rowid;
