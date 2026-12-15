-- Segments: what makes a sector (`sectors`) a segment, a stretch of road ridden often, and the chains looked at.

-- What makes a sector a segment.  It goes with its sector.  The leads are the ride it was cut from through the cells at
-- its two ends (null if the ride had no line there), where the roads that cross at its ends are looked for when it is
-- named.
create table segment (
  sector_id integer primary key references sector(id) on delete cascade,
  n_passes integer not null,          -- the rides' runs through its cells when it was found
  min_rides integer not null,         -- the limit of rides of the pass that found it (a stronger pass may replace it)
  lead_in blob,
  lead_out blob) strict;
select RecoverGeometryColumn('segment', 'lead_in', 4326, 'LINESTRING', 'XY');
select RecoverGeometryColumn('segment', 'lead_out', 4326, 'LINESTRING', 'XY');

-- The chains of cells looked at (`detect.nim`, by their cells), made into a segment or not, so that each is looked at
-- once: a road ridden more often makes new chains, which are looked at in their turn.
create table segment_chain (
  chain text primary key) strict, without rowid;
