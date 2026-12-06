## The sports the program has rules about.  A sport is text in the program's words (a reader translates the names it
## knows and passes through the others, and the word is kept in a tag, `tags/sport.nim`); this names the few that a rule
## looks for, so that a rule is a set the compiler checks rather than a list of strings.

{.push raises: [].}

type SportKind* = enum
  ## A sport a rule asks about; any other word is `skOther`.
  skCycling = "cycling"
  skRunning = "running"
  skWalking = "walking"
  skHiking = "hiking"
  skSwimming = "swimming"
  skOther = "other"

type KnownSport* = range[skCycling .. skSwimming]
  ## the sports that are a word of the program's

const onFoot* = {skRunning, skWalking, skHiking}
  ## the sports on foot, whose cadence is a step counter's (the FIT standard counts one foot's strides a minute)

func parseSport*(word: string): SportKind =
  ## The sport a word names, or `skOther`.
  for k in KnownSport:
    if $k == word:
      return k
  skOther
