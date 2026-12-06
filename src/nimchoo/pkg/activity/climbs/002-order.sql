-- The order of a user's climbs selection (`nch climbs --sort KEY... --select`), as `activity_selection_order` is the
-- activities'.
create table climb_selection_order (
  user_id integer not null references user(id) on delete cascade,
  n integer not null,
  key text not null,
  primary key (user_id, n)) strict, without rowid;
