## FIT time: seconds since 1989-12-31T00:00:00Z, and how it becomes a `UnixTime` (the `time` package).

import std/times
import ../../library/time/time

{.push raises: [].}

const fitEpoch = 631_065_600'i64 ## 1989-12-31T00:00:00Z as unix time

type FitTime* = distinct int64
  ## seconds since 1989-12-31T00:00:00Z, as a FIT file counts them (distinct from `UnixTime`, 631,065,600 apart: the
  ## compiler must not let one be used as the other)

func `==`*(a, b: FitTime): bool {.borrow.}
func `<`*(a, b: FitTime): bool {.borrow.}
func `<=`*(a, b: FitTime): bool {.borrow.}
func `$`*(t: FitTime): string {.borrow.}
func `-`*(a, b: FitTime): int64 {.borrow.} ## seconds between
func `+`*(a: FitTime, secs: int64): FitTime {.borrow.}

func max*(a, b: FitTime): FitTime =
  (if a < b: b else: a)

func isFitTime*(t: FitTime): bool =
  ## Whether `t` can be a time in a FIT file: a 32-bit count of seconds, less the all-ones value that means "no time".
  ## (A field can be declared wider than that, and then holds any number; ask before converting.)
  int64(t) >= 0 and int64(t) < 0xFFFF_FFFF'i64

func fitToUnix*(t: FitTime): UnixTime {.raises: [].} =
  ## (Only for a time that `isFitTime` says is one: anything else would overflow, and is a bug in the caller.)
  doAssert isFitTime(t), "not a FIT time: " & $int64(t)
  UnixTime(int64(t) + fitEpoch)

func fitToTime*(t: FitTime): Time {.raises: [].} =
  ## As a `Time`; the FIT time must be a time (`isFitTime`).
  doAssert isFitTime(t), "not a FIT time: " & $int64(t)
  fromUnix(int64(t) + fitEpoch)

func expandTimestamp16*(
    t16: uint16, current: FitTime
): tuple[time: FitTime, backwards: bool] {.raises: [].} =
  ## Full timestamp from the low 16 bits, given the latest full timestamp
  ## (FIT seconds).  A small backwards jump is treated as time moving back
  ## (`backwards` is set); otherwise we wrap forwards.
  let delta = int64(t16) - (int64(current) and 0xffff)
  if delta < 0 and abs(delta) < 0x8000:
    (current + delta, true)
  else:
    (current + (delta and 0xffff), false)
