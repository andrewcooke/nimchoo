import std/[options, sequtils, unittest]
import nimchoo/core/line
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
    var seen: seq[Category]
    for t in Target:
      case t.measure
      of msDistance:
        check t.shown.plainText == t.label
      of msGain:
        let category = categoryFor(t.amountM).get
        check t.shown.plainText == t.label & "·" & $category
        seen.add category
    check seen == Category.toSeq
    check tgCatHC.shown.markupOf == "+800<unit m><hide ·>H<unit cat>"

  test "every name a target may be typed as names one, and each target has one":
    check targetNames().mapIt(targetNamed(it).get).deduplicate.len == Target.toSeq.len
