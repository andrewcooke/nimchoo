## The checksum of a fragment (the type and `fragment` are in core/fragment.nim).

import ../../../core/fragment
import ../../library/hashing/hashing

{.push raises: [].}

proc checksum*(f: Fragment): string =
  ## The SHA-256 of the fragment's SQL, in hex: recorded with the fragment when it is applied, so that a database made
  ## from different SQL is noticed when it is opened.
  sha256Hex(f.sql)
