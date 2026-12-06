## Instants as Unix seconds (`UnixTime`), as the database holds them.
##
## A distinct type, so that the compiler keeps it apart from a plain count of seconds and from a format's own count
## (FIT's seconds since 1989, `fit/time`, which converts to this).  The packages that store or show a time use this, not a
## format's.

import ../../../core/manifest

const package* = Package(depends: @[], fragments: @[])
