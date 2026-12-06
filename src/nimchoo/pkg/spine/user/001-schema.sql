-- The user: very lightweight (people sharing a computer).  Every activity belongs to one, through its file; every
-- package's per-user table refers to this one.
-- Exactly one user is the default: the one commands work on without --user.  The first user (made when the
-- database is first opened by a session) is; `nch users --default` moves it.
create table user (
  id integer primary key,
  name text not null unique,
  is_default integer not null default 0 check (is_default in (0, 1))) strict;
create unique index user_default on user(is_default) where is_default = 1;

-- What is known about a user for training calculations (the `ff` package): one row per user,
-- made when a value is first set.  `fthr_bpm` is the functional threshold heart rate in bpm (the
-- highest rate the user can sustain for about an hour); the zones are the upper limits of
-- heart-rate zones 1 to 5, as percentages of it (null: the default, zones.nim).  No history:
-- changing them is a rare event that means starting the calculations again.  The user itself
-- (and its name) is the table above.
create table user_profile (
  user_id integer primary key references user(id) on delete cascade,
  fthr_bpm integer,
  zone1_pct real,
  zone2_pct real,
  zone3_pct real,
  zone4_pct real,
  zone5_pct real,
  check ((zone1_pct is null and zone2_pct is null and zone3_pct is null and zone4_pct is null and zone5_pct is null)
    or (0 < zone1_pct and zone1_pct < zone2_pct and zone2_pct < zone3_pct and zone3_pct < zone4_pct
      and zone4_pct < zone5_pct))) strict;
