import std/[options, unittest]
import nimchoo/pkg/activity/altitude/rules
import nimchoo/pkg/activity/bests/targets

suite "bests: the targets":
  test "a label for each, made from its amount; every label different":
    check tg10km.label == "10km" and tg150km.label == "150km" and tgCat3.label == "+160m"
    var seen: seq[string]
    for t in Target:
      check t.label notin seen
      seen.add t.label

  test "the gains are those of the categories of climb, every one, and shown with them":
    var k = 0
    for t in Target:
      case t.measure
      of msDistance:
        check t.shown == t.label
      of msGain:
        check categoryFor(t.amountM) == some(categories[k][1])
        check t.shown == t.label & " (" & categories[k][1] & ")"
        inc k
    check k == categories.len
    check tgCatHC.shown == "+800m (HC)"
