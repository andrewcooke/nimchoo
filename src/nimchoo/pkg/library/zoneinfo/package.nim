## The offset from UTC of a time zone's clock at an instant, from the IANA rules the system keeps.
##
## The rules are TZif files (RFC 8536).
##
## A zone is named as the IANA database names it (`America/Santiago`); its rules are read from `$TZDIR`, else
## `/usr/share/zoneinfo`, the first time they are wanted, and kept in a `Zones` that the caller holds.  What cannot be
## known is none, never a guess: a system without the files (Windows), a zone it lacks, a file that cannot be read, and
## an instant after the last change the file lists, when its rule from then on has summer time (a "slim" file: the rule
## is not followed here; the files of this system list the changes to 2037).  The caller says so and uses what it has
## instead.

import ../../../core/manifest

const package* = Package(depends: @["bytes", "time"], fragments: @[])
