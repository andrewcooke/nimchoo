-- The current selection of a user: the activities that commands which work on "the
-- selection" (maps, exports, ...) use, each with its place in the selection's order (`n`, from 0: the order the
-- activities were listed in when they were chosen).  Rows belong to the user whose selection it is, and may point at
-- activities of other users.  Replaced as a whole, by `nch activities --select` and by an import.
create table activity_selection (
  user_id integer not null references user(id) on delete cascade,
  activity_id integer not null references activity_all(id) on delete cascade,
  n integer not null,
  primary key (user_id, activity_id),
  unique (user_id, n)) strict, without rowid;

-- A foreign key needs an index of its own (the primary key starts with the user): deleting an activity scanned the selections.
create index activity_selection_activity on activity_selection(activity_id);

-- A selection never holds a retired activity (so nothing that reads it need ask): retiring one takes it out.
create trigger activity_selection_retired after update of retired on activity_all
when new.retired and not old.retired
begin
  delete from activity_selection where activity_id = new.id;
end;
