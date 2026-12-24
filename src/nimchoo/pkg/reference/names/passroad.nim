## Roads named after the pass they go over ("Cuesta Barriga", "Col du Galibier", "Kirkstone Pass"): such a road names a
## ride that turned round on it, and a climb along it, as a rider would, and better than what GeoNames has near, whose
## passes are few and can be kilometres from the road.  Other words for a pass (paso, puerto, portezuelo, alto) are left
## out: in a town they are the names of streets ("Puerto Montt", "Paso Hondo").  Pure.

import std/unicode

{.push raises: [].}

const
  firstWords = ["cuesta", "col", "colle", "passo"]
  lastWords = ["pass"]

func isPassRoad*(name: string): bool =
  ## Whether the road is named after a pass: by its first word or its last, and another.
  let words = name.toLower.splitWhitespace
  words.len > 1 and (words[0] in firstWords or words[^1] in lastWords)
