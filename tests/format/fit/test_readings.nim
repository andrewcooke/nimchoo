## The readings in FIT's words (fit/readings.nim).

import std/[options, sets, unittest]
import nimchoo/pkg/library/readings/readings as named
import nimchoo/pkg/format/fit/[readings, records]

func value(name: string, v: float): FieldValue =
  FieldValue(meta: Meta(name: name), kind: vkFloat, floats: @[some(v)])

suite "fit: the readings":
  test "every reading has its fields, and no field holds two readings (position has two of its own)":
    var seen = [positionFields.lat, positionFields.lon].toHashSet
    for rd in ScalarReading:
      checkpoint rd.name
      check readingFields[rd].len > 0
      for f in readingFields[rd]:
        check f notin seen
        seen.incl f

  test "the first field a record has wins; a record with none gives none":
    let both = Record(fields: @[value("speed", 99.0), value("enhanced_speed", 5.0)])
    check both.reading(rdSpeed) == some(5.0)
    let one = Record(fields: @[value("speed", 6.5)])
    check one.reading(rdSpeed) == some(6.5)
    check one.reading(rdHeartRate).isNone
    check Record(fields: @[value("altitude", 12.0)]).reading(rdAltitude) == some(12.0)

  test "a first element with no value is no reading":
    let unused = FieldValue(
      meta: Meta(name: "heart_rate"), kind: vkInt, ints: @[none(int64), some(150'i64)]
    )
    check Record(fields: @[unused]).reading(rdHeartRate).isNone
