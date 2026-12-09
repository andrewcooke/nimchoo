## The median of the readings near each reading: what a spike of a sensor is told apart by (a reading far from the
## readings around it).  Pure.

import std/algorithm

{.push raises: [].}

func medians*(
    times: openArray[int64], values: openArray[float], halfS: int64
): seq[float] =
  ## For each reading (`times` in order), the median of the values of the readings within `halfS` seconds of it, itself
  ## included.
  doAssert times.len == values.len
  var lo, hi = 0
  for t in times:
    while times[lo] < t - halfS:
      inc lo
    while hi < times.len and times[hi] <= t + halfS:
      inc hi
    var near = values[lo ..< hi]
    near.sort()
    let m = near.len div 2
    result.add(
      if near.len mod 2 == 1:
        near[m]
      else:
        0.5 * (near[m - 1] + near[m])
    )
