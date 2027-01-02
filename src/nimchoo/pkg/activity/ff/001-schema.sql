-- The impulses: named ways to work out the training impulse of a ride from its heart rate (see calc.nim), each
-- a user's own.  The impulse of an instant is ((zone - zero) / (one - zero)) ^ gamma, clipped at 0.  Those selected
-- (`nch impulses NAMES --select`) are what a ride's impulse is shown by: the first, by name.  A new user is given one
-- (`models.startUser`), which is then like any other.
create table impulse (
  id integer primary key,
  user_id integer not null references user(id) on delete cascade,
  name text not null,
  folded text not null,                             -- the name as it is matched: lower case, no accents
  selected integer not null check (selected in (0, 1)),
  gamma real not null check (gamma > 0),
  zero real not null,
  one real not null,
  check (zero < one),
  unique (user_id, folded),
  unique (user_id, id)) strict;                     -- (what a model refers to: an impulse of its own user)

-- The models: each a curve, what one of the user's impulses adds up to over the rides, each fading away with the
-- decay time (see curve.nim).  Any number may be made from an impulse, and they go with it.
create table ff_model (
  id integer primary key,
  user_id integer not null references user(id) on delete cascade,
  name text not null,
  folded text not null,
  selected integer not null check (selected in (0, 1)),
  impulse_id integer not null,
  decay_d real not null check (decay_d > 0),
  unique (user_id, folded),
  foreign key (user_id, impulse_id) references impulse(user_id, id) on delete cascade) strict;

-- A foreign key needs an index of its own.
create index ff_model_impulse on ff_model(user_id, impulse_id);

-- Which activities count in a model: those with a tag matching every pattern (as `--tags` of
-- `nch activities` matches; folded, as a tag is).  A model with none
-- counts every activity.
create table ff_model_pattern (
  model_id integer not null references ff_model(id) on delete cascade,
  pattern text not null,
  primary key (model_id, pattern)) strict, without rowid;

-- What an impulse gives for each stretch of riding of an activity (its `n`, from 0: ride/stretch.nim), as one lump at
-- its centre (`centre_epoch`: Unix seconds, the time weighted by the impulse), in units of "per 10
-- seconds" (see calc.nim).  An activity with heart rate has a row for each of its stretches (zero,
-- at the stretch's middle, if the heart rate never rose above the zero level there), so that a
-- row says it was worked out; one without heart rate, or of a user with no threshold heart rate,
-- has none.
create table impulse_lump (
  activity_id integer not null references activity_all(id) on delete cascade,
  impulse_id integer not null references impulse(id) on delete cascade,
  n integer not null,
  centre_epoch integer not null,
  value_per_10s real not null check (value_per_10s >= 0),
  primary key (activity_id, impulse_id, n)) strict, without rowid;

-- A foreign key needs an index of its own (the primary key starts with the activity).
create index impulse_lump_impulse on impulse_lump(impulse_id);

-- Every lump depends on the user's threshold heart rate and zones, so if they change (a very
-- rare event) the user's lumps go (those of retired
-- activities too: they may come back) and are calculated again from scratch.  (A profile inserted
-- has no lumps to delete: without a threshold heart rate there are none.  Zones are only
-- written when they change: `profile.setZones`.)
create trigger impulse_heart_changed after update of fthr_bpm on user_profile
when old.fthr_bpm is not new.fthr_bpm
begin
  delete from impulse_lump where impulse_id in (select id from impulse where user_id = new.user_id);
end;
create trigger impulse_zone_added after insert on user_zone
begin
  delete from impulse_lump where impulse_id in (select id from impulse where user_id = new.user_id);
end;
create trigger impulse_zone_changed after update on user_zone
begin
  delete from impulse_lump where impulse_id in (select id from impulse where user_id = new.user_id);
end;
create trigger impulse_zone_removed after delete on user_zone
begin
  delete from impulse_lump where impulse_id in (select id from impulse where user_id = old.user_id);
end;
