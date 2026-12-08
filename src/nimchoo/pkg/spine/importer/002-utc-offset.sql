-- The zone an activity was ridden in: the device's clock less UTC, in seconds, from the file (format/fit/activity.nim);
-- null if the file does not say.  `nch activities --starts` reads times in the computer's zone and warns when this
-- would change the answer.
alter table activity add column utc_offset_s integer;
