## Ranks: the places of a ride's figures among its rider's own, by period, and their medals.
##
## Code the activity packages share, so that a ranking is written once: a package hands over its figures as a query
## (`ranks.Ranked`: a group, an activity, when and the figure, every user's, and which way is the better), and gets back
## the places of a ride's figures (`standings`) among those of its rider in the same group, or of every figure of a
## rider in one group, the best first (`standingsIn`: the efforts on one sector); or hands over a figure of the whole
## ride (`RideFigure`: one a ride, no group) and gets back its places and the rider's totals up to it (a total only of
## these: figures of different groups do not add up).  Always among rides of the same sport (the first part of the
## `sport:` tag: road and mountain are both cycling): all time and the last twelve months, looking back from today
## (`all`, `12m`) and from the figure, as it stood then (`..all`, `..12m`).  A place is one more than the number of
## better figures, so equal figures share it.  Nothing is stored: a ride imported later changes the places to what the
## data say.
##
## How a place is written (`places.nim`): "3/40", the first three places among at least three with their medals, gold,
## silver and bronze, in the theme's styles of those names, and a headline that counts the medals.  **Each package shows
## its own places**, in its own section of the summary (`sectors`: the efforts; `bests`: the best times; `activities`:
## the ride's distance, time and ascent), as the owner of a table presents it; this package has no section, no point and
## no tables.

import ../../../core/manifest

const package* = Package(depends: @["db", "importer", "tags", "ui"])
