## The readings: what a device measures, each with its name, its title and its unit, and the values that are readings at
## all.  Pure.

{.push raises: [].}

type
  Reading* = enum ## Something a device measures through a ride.
    rdHeartRate
    rdCadence
    rdTemperature
    rdPower
    rdSpeed
    rdDistance
    rdAltitude
    rdPosition ## a pair: latitude and longitude, from one fix

  ScalarReading* = range[rdHeartRate .. rdAltitude] ## the readings that are one number

  ReadingSpec* = object
    name*: string ## in tables and in messages: "heart_rate"
    title*: string ## what a person reads: "heart rate"
    unit*: string ## of a value, as a reader gives it: "bpm"

const readingSpecs*: array[Reading, ReadingSpec] = [
  rdHeartRate: ReadingSpec(name: "heart_rate", title: "heart rate", unit: "bpm"),
  rdCadence: ReadingSpec(name: "cadence", title: "cadence", unit: "rpm"),
  rdTemperature: ReadingSpec(name: "temperature", title: "temperature", unit: "°C"),
  rdPower: ReadingSpec(name: "power", title: "power", unit: "W"),
  rdSpeed: ReadingSpec(name: "speed", title: "speed", unit: "m/s"),
  rdDistance: ReadingSpec(name: "distance", title: "distance", unit: "m"),
    # (the device's: a wheel's, or its own from GPS)
  rdAltitude: ReadingSpec(name: "altitude", title: "altitude", unit: "m"),
    # (the device's: a barometer's, usually; `altitude` blends it with the terrain's)
  rdPosition: ReadingSpec(name: "position", title: "position", unit: "°"),
]

const validValues*: array[ScalarReading, Slice[float]] = [
  # (what a reader gives outside these is no reading, and is dropped with a warning)
  rdHeartRate: 1.0 .. 254.0,
    # zero is not a heart rate: nothing known gives it a meaning, and none of the author's readings is zero (255 is FIT's
    # "invalid", which the decoder drops: a strap that has lost contact writes it)
  rdCadence: 0.0 .. 254.0, # (zero is a reading: not pedalling)
  rdTemperature: -100.0 .. 100.0,
  rdPower: 0.0 .. 65534.0,
  rdSpeed: 0.0 .. 65.534,
  rdDistance: 0.0 .. 42_949_672.94,
  rdAltitude: -500.0 .. 12_606.8,
]

func name*(rd: Reading): string =
  ## In tables and in messages: "heart_rate".
  readingSpecs[rd].name

func title*(rd: Reading): string =
  ## What a person reads: "heart rate".
  readingSpecs[rd].title

func width*(rd: Reading): int =
  ## How many numbers a reading is: two for a position, one for the others.
  if rd == rdPosition: 2 else: 1

func unit*(rd: Reading): string =
  ## Of a value, as a reader gives it: "bpm".
  readingSpecs[rd].unit
