## The GeoNames feature codes that the naming rules treat specially, in one place so that the rules for activities
## (`activity.nim`) and for climbs (`climbpick.nim`) cannot drift apart.  Pure.

{.push raises: [].}

const
  mountains = "MTS" ## mountains: a peak to a climb, an area to an activity
  hills = "HLLS"
  valley = "VAL"
  canyon = "CNYN"

const
  inactivePlaceCodes = ["PPLQ", "PPLW", "PPLH"]
    ## populated places that are abandoned, destroyed or historical: labels, not places, so never used
  neighbourhoodCode* = "PPLX" ## a section of a populated place
  passCodes* = ["PASS", "SDL", "CUET"]
    ## a pass or saddle, or the climb over one (a "cuesta": Cuesta Barriga)
  peakCodes* = ["PK", "PKS", "MT", mountains] ## a peak or mountain (one or several)
  hillCodes* = ["HLL", hills] ## a hill (one or several)
  ridgeCodes* = ["RDGE", "SPUR", valley, canyon]
    ## a ridge, a spur, a valley or a canyon: named as a hill for a climb
  parkCodes* = ["PRK", "RES", "RESA", "RESF", "RESH", "RESN", "RESV", "RESW"]
    ## a park or a reserve
  lakeCodes* = ["LK", "LKS", "RSV"] ## a lake or a reservoir
  areaCodes* =
    [mountains, valley, "VALS", canyon, hills, "PLAT", "PLN", "VLC", "DSRT", "GRGE"]
    ## a range, a valley or another area
  farmCodes* = ["FRM", "FRMS", "BDG"] ## a farm, or a bridge

func isInactivePlace*(code: string): bool =
  ## An abandoned, destroyed or historical populated place.
  code in inactivePlaceCodes
