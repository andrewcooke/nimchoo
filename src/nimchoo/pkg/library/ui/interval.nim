## Intervals of time as text: ONE rule for the whole program, so a duration looks the
## same in every listing.
##
##     45s    22m05s    4h41m    2d03h07m
##
## * units are d, h, m, s, the largest first, no leading unit that is zero;
## * the first unit has no padding and the ones after it have two digits (`4h05m`);
## * under an hour the seconds are shown (`22m05s`); from an hour they are not, and the
##   interval is rounded to the minute (`4h41m`); from a day it is `2d03h07m`;
## * a zero after the first unit is kept (`1h00m`), so columns line up;
## * under a minute it is just seconds (`45s`), and nothing is `0s`;
## * a time compared with others (an effort on a sector) keeps its seconds at every size (`1h45m10s`: `exactInterval`).

import std/[math, strutils]
import ../../../core/line

{.push raises: [].}

func clean(seconds: float): float =
  ## Negative or not a number counts as zero.
  if seconds != seconds or seconds < 0: 0.0 else: seconds

func written(total: int64, seconds: bool): string =
  ## `total` seconds in the units of the rule, with the seconds from an hour if `seconds`.
  let days = total div 86400
  let hours = (total mod 86400) div 3600
  let minutes = (total mod 3600) div 60
  let secs = total mod 60
  let tail = (if seconds: intToStr(int(secs), 2) & "s" else: "")
  if total >= 86400:
    $days & "d" & intToStr(int(hours), 2) & "h" & intToStr(int(minutes), 2) & "m" & tail
  elif total >= 3600:
    $hours & "h" & intToStr(int(minutes), 2) & "m" & tail
  elif total >= 60:
    $minutes & "m" & intToStr(int(secs), 2) & "s"
  else:
    $secs & "s"

func interval*(seconds: float): Amount =
  ## `seconds` as text by the rule above.  Negative or not a number counts as zero.
  let s = clean(seconds)
  if s >= 3600:
    # rounded to the minute from an hour (so 3,599.7 s rounds to the second first)
    Amount(written(int64(round(s / 60.0)) * 60, seconds = false))
  else:
    Amount(written(int64(round(s)), seconds = false))

func exactInterval*(seconds: float): Amount =
  ## `seconds` by the rule above, but to the second at every size (`1h45m10s`): a time compared with others (an effort),
  ## where two that differ by seconds must not look the same.
  Amount(written(int64(round(clean(seconds))), seconds = true))
