-- The time zone GeoNames gives a place (`America/Santiago`; '' if none), for the zone of an activity (zone.nim).
alter table feature add column zone text not null default '';
