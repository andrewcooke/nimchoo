-- The tags (tags/tag.nim): each once, by its name, folded (lower case, no accents: as it is matched and shown).  A tag
-- that no activity has goes.
create table tag (
  id integer primary key,
  name text not null unique) strict;

-- The tags of the activities: one row for each tag of an activity.  They go when the activity does.
create table activity_tag (
  activity_id integer not null references activity_all(id) on delete cascade,
  tag_id integer not null references tag(id),
  primary key (activity_id, tag_id)) strict, without rowid;
-- (the activities that have a tag)
create index activity_tag_tag on activity_tag(tag_id, activity_id);

-- The tags of the activities by name, for reading: what every query of them but a write reads.
create view tagged as
  select t.activity_id, t.tag_id, g.name as tag from activity_tag t join tag g on g.id = t.tag_id;

-- A tag no activity has is no tag: it goes with its last activity, however that goes.
create trigger tag_unused after delete on activity_tag
when not exists (select 1 from activity_tag where tag_id = old.tag_id)
begin
  delete from tag where id = old.tag_id;
end;
create trigger tag_unused_moved after update of tag_id on activity_tag
when not exists (select 1 from activity_tag where tag_id = old.tag_id)
begin
  delete from tag where id = old.tag_id;
end;
