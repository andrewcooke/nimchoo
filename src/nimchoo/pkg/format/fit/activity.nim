## A FIT file as a ride's recording (`ride.Recording`): its sessions, positions, readings and timer events, in FIT's terms
## read and in the program's given.  Only what is FIT's is here (the messages and their fields, times that are not
## calendar times, positions in semicircles, the names of the timer's events and of the sports); what is done with a
## recording is the same for every format (`ride/finish.nim`).
##
## * a file with no `session` message has no activity; one whose `file_id` says it is not an activity is a monitor file;
## * timestamps below `minCalendarFit` are not calendar times (they count from the device's power-on, FIT spec): such
##   records are dropped with a warning, and a session starting at such a time refuses the file;
## * a `power_up` or `power_down` event is a stop of the timer by the device (a crash logs no stop of its own);
## * the head unit is the product of `file_id` (`garmin_product` and the like, by its maker), or its maker and number
##   when the profile does not name it; a sensor is a `device_info` of an ANT+ device type (those of the unit itself
##   are `local`, and have none), each kind once though the file lists it at the start and the end;
## * the `activity` message's `local_timestamp`, less its `timestamp`, is the zone the ride was in (at its end), if it is
##   within `maxUtcOffsetS` (the zones of the Earth): else the file does not say.

import std/[algorithm, options, strformat, strutils]
import ../../../core/errors
import ../../library/profiling/profiling
import ../../library/readings/readings
import ../../library/ride/[coord, recording, sport, stretch]
import ../../library/time/time
import ../../library/warnings/warnings
import ./[model, reader, readings, records, time]

{.push raises: [].}

const
  minCalendarFit* = FitTime(0x10000000) ## 1998-07-03; earlier times are not UTC
  maxUtcOffsetS = 14 * 3600 ## the zones of the Earth are within 14 hours of UTC
  semicircleDegrees = 180.0 / 2147483648.0
    ## degrees per FIT semicircle (the unit the file stores a position in)
  sportNames*: array[KnownSport, string] = [
    skCycling: "cycling",
    skRunning: "running",
    skWalking: "walking",
    skHiking: "hiking",
    skSwimming: "swimming",
  ] ## FIT's names of the sports that are a word of the program's
  unsaid = "generic"
    ## FIT's name for a sport or a sub-sport that the device does not say

func firstInt(r: Record, name: string): Option[int64] =
  let f = r.field(name)
  if f.isSome and f.get.kind == vkInt and f.get.ints.len > 0:
    return some(f.get.ints[0])

func nameOf(p: Profile, r: Record, field: string): string =
  ## The profile name of an enumerated field ("" if the record lacks it).
  let f = r.field(field)
  if f.isSome:
    valueName(p, f.get)
  else:
    ""

func said(name: string): Option[string] =
  ## A name the file gives, unless it says nothing.
  if name.len == 0 or name == unsaid:
    none(string)
  else:
    some(name)

func sportWord*(name: string): Option[string] =
  ## A FIT sport in the program's words: one it knows translated, another as FIT names it, none if not said.
  for k, n in sportNames:
    if n == name:
      return some($k)
  said(name)

func unitOf(p: Profile, r: Record): Option[string] =
  ## The head unit of a `file_id`: its product as the profile names it (a field of the maker's: `garmin_product`), else
  ## its maker and number ("garmin-3558"), else its maker; none if the file says nothing of it.
  let maker = nameOf(p, r, "manufacturer")
  var product = ""
  for f in r.fields:
    if f.name == "product" or f.name.endsWith("_product"):
      product = valueName(p, f)
      break
  if product.len > 0 and not product.allCharsInSet(Digits):
    some(product)
  elif product.len > 0 and maker.len > 0:
    some(maker & "-" & product)
  elif maker.len > 0:
    some(maker)
  else:
    none(string)

func sensorOf(p: Profile, r: Record): Option[string] =
  ## The kind of sensor a `device_info` is ("bike_speed"), if it is an ANT+ one: outside the head unit.  (The profile
  ## embedded names no Bluetooth kinds: its `device_type` has no `ble_device_type`.)
  let kind = nameOf(p, r, "antplus_device_type")
  if kind.len > 0:
    some(kind)
  else:
    none(string)

func sessionOf(
    p: Profile, r: Record, index: int
): SessionHead {.raises: [ImportError].} =
  ## A session as the file describes it.
  let start = r.firstInt("start_time")
  if start.isNone or not isFitTime(FitTime(start.get)) or
      FitTime(start.get) < minCalendarFit:
    raiseImport(ifBadTime, fmt"session {index} has no valid start time")
  let startFit = FitTime(start.get)
  let finish = if r.timestamp.isSome: r.timestamp.get else: startFit
  SessionHead(
    startT: fitToUnix(startFit),
    endT: fitToUnix(max(finish, startFit)),
    sport: sportWord(nameOf(p, r, "sport")),
    subSport: said(nameOf(p, r, "sub_sport")),
  )

func fixOf(r: Record, t: UnixTime, index, offset: int): Option[Fix] =
  ## The position of a record, if it has one.
  let lat = r.firstInt(positionFields.lat)
  let lon = r.firstInt(positionFields.lon)
  if lat.isNone or lon.isNone:
    return
  some(
    Fix(
      coord: Coord(
        t: t,
        lon: float(lon.get) * semicircleDegrees,
        lat: float(lat.get) * semicircleDegrees,
        speed: r.reading(rdSpeed),
      ),
      index: index,
      offset: offset,
    )
  )

func triggerOf(name: string): Trigger =
  ## The `timer_trigger` of a timer event, by its name ("" if the event has none).
  case name
  of "auto": trAuto
  of "manual": trManual
  else: trOther

proc readRecording*(
    p: Profile, data: sink seq[byte], ws: var seq[Warning]
): Recording {.raises: [FitError, ImportError].} =
  ## The recording in a FIT file.  Warnings (the reader's and ours) are added to `ws`.  Raises FitError if the file
  ## cannot be read, ImportError if it is a monitor file or a session has no calendar time.  Every reading of a record
  ## goes to `samples` (a record that lacks one, or has an invalid value, gives none).
  var
    r = initReader(p, data)
    count = 0
    notActivity = false ## the file says it is not an activity (its `file_id` type)
  try:
    timed "decode: file":
      for ev in r.events(p):
        if ev.kind != evRecord:
          continue
        template rec(): untyped =
          ev.record # (not `let`: that would copy the whole record)

        case rec.name
        of "record":
          if rec.timestamp.isNone or rec.timestamp.get < minCalendarFit:
            ws.add wkInvalidTime, ev.offset, "record without a calendar time"
            continue
          let t = fitToUnix(rec.timestamp.get)
          let fix = fixOf(rec, t, count, ev.offset)
          if fix.isSome:
            result.fixes.add fix.get
          for rd in ScalarReading:
            let v = rec.reading(rd)
            if v.isSome:
              result.samples.add RawSample(
                reading: rd, sample: Sample(t: t, v: v.get), index: count
              )
          inc count
        of "event":
          let event = nameOf(p, rec, "event")
          if rec.timestamp.isSome and rec.timestamp.get >= minCalendarFit:
            let kind = nameOf(p, rec, "event_type")
            if event == "timer" and (kind == "start" or kind.startsWith("stop")):
              result.timer.add TimerEvent(
                t: fitToUnix(rec.timestamp.get),
                running: kind == "start",
                trigger: triggerOf(nameOf(p, rec, "timer_trigger")),
              )
            elif event in ["power_up", "power_down"] and kind.startsWith("stop"):
              # (a crash logs no stop: the device says, when it comes back, that the timer is stopped)
              result.timer.add TimerEvent(
                t: fitToUnix(rec.timestamp.get), running: false, trigger: trPower
              )
        of "file_id":
          let kind = nameOf(p, rec, "type") # (a type the profile lacks is its number)
          if kind.len > 0 and kind != "activity":
            notActivity = true
          result.devices.unit = unitOf(p, rec)
        of "device_info":
          let sensor = sensorOf(p, rec)
          if sensor.isSome and sensor.get notin result.devices.sensors:
            result.devices.sensors.add sensor.get
        of "session":
          result.sessions.add sessionOf(p, rec, result.sessions.len)
        of "activity":
          let local = rec.firstInt("local_timestamp")
          if local.isSome and local.get in 0'i64 .. int64(high(uint32)) and
              rec.timestamp.isSome and isFitTime(rec.timestamp.get):
            let offset = local.get - int64(rec.timestamp.get)
            if abs(offset) <= maxUtcOffsetS:
              result.utcOffsetS = some(int(offset))
        else:
          discard
  finally:
    ws.add r.warnings
  result.devices.sensors.sort
  if result.sessions.len == 0 and notActivity:
    raiseImport(
      ifMonitor,
      "a monitor file (all-day wear data or the like): no activity is expected",
    )
