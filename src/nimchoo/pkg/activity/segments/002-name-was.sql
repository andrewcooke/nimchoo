-- The name the program had found for a segment when a change forgot it (null again: a landmark made or deleted near its
-- top), so that a name found again the same keeps its number among the segments of that name (`edit.setFoundName`).
-- Null when nothing was forgotten.
alter table segment add column name_was text;
