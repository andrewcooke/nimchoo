## Instants: seconds since 1970-01-01T00:00:00Z, as the database holds them.

import std/times

{.push raises: [].}

type UnixTime* = distinct int64
  ## seconds since 1970-01-01T00:00:00Z, as the database holds them

func `==`*(a, b: UnixTime): bool {.borrow.}
func `<`*(a, b: UnixTime): bool {.borrow.}
func `<=`*(a, b: UnixTime): bool {.borrow.}
func `$`*(t: UnixTime): string {.borrow.}
func `-`*(a, b: UnixTime): int64 {.borrow.} ## seconds between
func `+`*(a: UnixTime, secs: int64): UnixTime {.borrow.}
func `-`*(a: UnixTime, secs: int64): UnixTime {.borrow.}
func cmp*(a, b: UnixTime): int =
  cmp(int64(a), int64(b))
func max*(a, b: UnixTime): UnixTime =
  (if a < b: b else: a)
func min*(a, b: UnixTime): UnixTime =
  (if a < b: a else: b)

func toTime*(t: UnixTime): Time {.raises: [].} =
  ## As a `Time`.
  fromUnix(int64(t))

func seconds*(t: UnixTime): float =
  ## As a number, to work out times between instants.
  float(int64(t))

proc dateText*(t: UnixTime, zone: Timezone): string =
  ## "2020-08-14": the day, in the time zone.
  t.toTime.inZone(zone).format("yyyy-MM-dd")

proc dateTimeText*(t: UnixTime, zone: Timezone): string =
  ## "2020-08-14 06:01", in the time zone.
  t.toTime.inZone(zone).format("yyyy-MM-dd HH:mm")
