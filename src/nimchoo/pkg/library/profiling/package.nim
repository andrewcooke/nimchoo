## Timers for finding out where a long job spends its time.
##
## Off unless the environment has `NCH_PROFILE`; then each `timed("phase")` adds its time to a table printed at the end.
## Its table is module-level mutable state, one of the few places that have any (`tests/core/test_rules.nim` lists
## them).

import ../../../core/manifest

const package* = Package(depends: @[], fragments: @[])
