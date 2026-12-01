## The data of choochoo, beside this repository (`../choochoo`): the FIT SDK's profile and the test files that our
## decoding must match.  Found from this file, not from the directory the tests run in; without it the tests stop at once,
## saying so, rather than pass having read nothing (F4 of the fifth review).

import std/os
import ./sources

export `/` # (the paths are made with it)

const
  choochooData* = repository.parentDir / "choochoo" / "data"
  sdkProfile* = choochooData / "sdk" / "Profile.xlsx"
    ## the SDK's profile, as choochoo has it
  testSource* = choochooData / "test" / "source"
    ## the FIT files, a directory for each source
  testTarget* = choochooData / "test" / "target" ## the SDK's CSVs of some of them

doAssert dirExists(choochooData), "the tests need choochoo's data at " & choochooData
