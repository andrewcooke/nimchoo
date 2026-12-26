## How a list of tags is written: its headings and the cells of a tag, for `nch tags` and for the page of the subjects.

import ../../../core/[line, markup]
import ../../library/ui/units

{.push raises: [].}

const tagListHeadings* = @["tag", "activities"]

func tagCells*(tag: string, activities: int): seq[Line] =
  ## A tag and how many activities have it.
  @[~"<tag {tag}>", plain(count(activities))]
