-- The version of the method that looked at an activity goes (2026-11-29): when the method changes, the database is
-- rebuilt, as for every other result that is worked out and kept (dev/HISTORY.md).
alter table climbs_done drop column version;
