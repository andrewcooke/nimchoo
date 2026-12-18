
i would like to present some values in the summary, which are based on
statistics from either the selection, or all activities that share the
same sport as the currently displayed activity.

example values might include:
 * total elapsed time spent cycling last week
 * yearly distance

these have actual values that can be calculated by looking back over
historical data and summing the values in some time range.  but they
also have "trend" values in some sense (in a wide variety of senses)
and it might be interesting to compare the actual and the trend.

to calculate these values i think i need a kalman filter, which can
handle irregular sampling in time (as we have), includes the gradient
in predictions, and can smooth over different time scales.  is that
correct?  can you explain this to me?  should i do some more
investigation first?

these smoothed trends might also be displayed in plots or in the
calendar, not just in the summary.


## response (claude)

### events versus measurements

there are two kinds of value here, and they need different maths.

**1. totals (distance, time, climbing).**  an activity is not a noisy
reading of some hidden "weekly distance" taken at irregular times.  it
is an event, and a day without a ride is a true zero, not a missing
reading.  so the irregular sampling isn't really there.  what we want
is the rate at which events add up, smoothed over some timescale.

the natural tool is exponential decay of an impulse train.  at time t,
with activities i at times tᵢ carrying xᵢ:

    trend(t) = Σ xᵢ · exp(−(t − tᵢ)/τ) / τ

* it works exactly at irregular times, with no binning and no
  recursion.
* the unit is clear: km/day, multiplied by 7 to get "trend per week"
  and compare with "actual last 7 days".
* τ is the timescale.  with τ = 7, 42 or 365 days we get short, medium
  and long trends.  an exponential with τ has the same mean age as a
  plain window of width 2τ, which helps when choosing τ to match a
  "last N days" value.
* at one instant (the summary) it is a single sql aggregate, a
  weighted sum with `where tᵢ <= t`.  for a plot series, evaluate it
  per day, or run the decay forward in nim (O(n)).
* this is the banister fitness/fatigue model (CTL/ATL) that choochoo
  had: worth checking how choochoo did it.

**gradient**, without a kalman filter:

* (a) the difference of two time constants, e.g. trend₄₂ − trend₁₈₀:
  above or below the longer-term rate.
* (b) holt's double exponential smoothing, tracking a level and a
  slope.

**2. per-activity measurements (average speed, heart rate at a given
power, estimated FTP, weight).**  these are noisy, irregular readings
of a hidden quantity that changes continuously: exactly the kalman
case.  use a "local linear trend" state (level, slope), with process
noise that grows with the gap since the last activity.  that handles
irregular sampling and gives the gradient and an uncertainty band.

* a causal filter (only the past) is right for "as of this activity"
  in the summary.
* an RTS smoother (past and future) is better for a curve in a plot.
* for the totals in (1), a kalman filter run to steady state comes out
  as holt's smoothing, so it adds only the uncertainty band.

### things to decide first

* **the question behind each value.**  "am I riding more than usual?"
  is the short trend against the long trend.  "am I getting faster?"
  needs a kalman filter on a measurement.  "am I on track for the
  year?" is year-to-date against last year at the same date.
* **seasons.**  cycling volume has a strong yearly cycle.  a τ = 42
  days trend will compare winter with autumn, and year-on-year may be
  the more meaningful "trend" for yearly distance.
* **selection versus sport.**  a trend needs activities continuous in
  time.  sport works.  a selection like "rides with >500m climbing"
  leaves gaps, which the trend would read as lower volume.  use sport,
  or treat the selection as a filter that changes what the trend
  means.
* **"as of when".**  for a displayed activity, the reference time t
  should be that activity's time, not now, so the summary is the same
  whenever it is viewed.

### recommendation

1. start with exponential-decay totals in sql: a few τ values,
   compared against the matching windowed actual.  small and exact,
   and it serves the summary, the plots and the calendar.
2. add a gradient as short-minus-long; reach for holt only if that
   isn't enough.
3. keep the kalman filter (local linear trend, process noise scaled by
   the gap) for a later idea about performance measurements, where it
   is the right tool.

before any of that: a short look at choochoo's fitness/fatigue code,
and a list of the three or four questions the summary should answer.
