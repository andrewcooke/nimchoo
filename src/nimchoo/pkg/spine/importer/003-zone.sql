-- An activity's zone, from where it started (names/zone.nim: the zone of the places near its start, and its offset then
-- from the IANA rules); `file_offset_s` is the zone the file gives (its device's clock less UTC), used where the other is
-- not known, and checked against it.  Null: not known (the zone is worked out when the activity is named).
alter table activity rename column utc_offset_s to file_offset_s;
alter table activity add column zone text;
alter table activity add column zone_offset_s integer;
