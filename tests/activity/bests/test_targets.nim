import std/unittest
import nimchoo/pkg/activity/bests/targets

suite "bests: the targets":
  test "a label for each, made from its amount; every label different":
    check tg10km.label == "10km" and tg150km.label == "150km" and
      tgUp500m.label == "+500m"
    var seen: seq[string]
    for t in Target:
      check t.label notin seen
      seen.add t.label
