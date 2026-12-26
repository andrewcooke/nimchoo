## The keys that show a thing in another view (`subject/keys`), as the real registry has them.

import std/[sequtils, unittest]
import nimchoo/core/[extension, keys]
import nimchoo/pkg/library/ui/bindings
import nimchoo/pkg/registry/subject/subjects
from nimchoo/registry import extensions

suite "subject: the keys that show a thing in another view":
  test "each is free in the window, with a search or without, and its own":
    let all = extensions.get(thingKeyPoint)
    check all.len > 0
    for k in all:
      for (paging, searching) in [(true, false), (true, true)]:
        check moveOf(Key(kind: kkChar, c: k.key), paging, searching) == mvStay
      check all.countIt(it.key == k.key) == 1

  test "M: a map, of a ride, a climb or a segment, not of a tag":
    let m = extensions.get(thingKeyPoint).filterIt(it.key == 'M')
    check m.len == 1
    let subjects = m[0].subjects(extensions)
    check "activities" in subjects and "climbs" in subjects and "segments" in subjects
    check "tags" notin subjects and "ff" notin subjects
