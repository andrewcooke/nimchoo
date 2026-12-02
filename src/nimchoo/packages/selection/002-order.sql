-- The order of a user's selection (`nch activities --sort KEY... --select`): its keys as typed ("distance", "tag:bike"), the
-- first (n = 0) counting most.  No rows: the default order.  Replaced with the selection.
create table activity_selection_order (
  user_id integer not null references user(id) on delete cascade,
  n integer not null,
  key text not null,
  primary key (user_id, n)) strict, without rowid;
