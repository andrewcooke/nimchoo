## The frame of the activities on a calendar (`calendar/frames`): the days of the selected activities, and the line that sums
## them up, as `nch activities` ends its listing; the days drawn under every calendar (`calendar/days`): the days any of
## the user's activities started on.

import std/[options, sequtils, strformat]
import ../../../core/[errors, extension]
import ../../library/time/time
import ../../resource/db/statement
import ../../spine/user/session
import ../../registry/subject/[sort, values]
import ../../view/calendar/frames
import ./[rows, sorting, table]

{.push raises: [].}

proc makeCalendar(st: Session): CalendarData {.raises: [StoreError].} =
  let columns = columnsOf(activityValues(st), newSeq[Asked]())
  let rows = selectionRows(st, false, none(Sorting), columns)
  CalendarData(
    marks: rows.mapIt(it.startT),
    summary: footerLine(
      rows, columns.mapIt(it.value), some(activityCount(st)), isSelection = true
    ),
  )

proc activityStarts(st: Session): seq[UnixTime] {.raises: [StoreError].} =
  ## When each of the user's activities started.
  for t in st.db.query(
    int64,
    """select cast(a.start_epoch as integer) from activity a join file f on f.id = a.file_id
      where f.user_id = :userId order by a.start_epoch""",
    userId = st.userId,
  ):
    result.add UnixTime(t)

proc days*(): Contribution =
  ## The days of all the user's activities, offered to the calendar to draw under every frame.
  contribute(
    calendarDaysPoint,
    CalendarDays(
      summary: "the days any of your activities started on",
      tables: @["activity", "file"],
      make: activityStarts,
    ),
  )

proc contribution*(): Contribution =
  ## The frame of the activities, offered to the calendar.
  contribute(
    calendarFramePoint,
    CalendarFrame(
      subject: "activities",
      summary: "a day is marked when a selected activity started on it",
      readsSelection: true,
      tables: @["activity", "file", "activity_selection", "activity_tag", "ride_break"],
      make: makeCalendar,
    ),
  )
