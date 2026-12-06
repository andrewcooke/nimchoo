## The readings: what a device measures, each with its name, its title and its unit.  Pure.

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
]

func name*(rd: Reading): string =
  ## In tables and in messages: "heart_rate".
  readingSpecs[rd].name

func title*(rd: Reading): string =
  ## What a person reads: "heart rate".
  readingSpecs[rd].title

func unit*(rd: Reading): string =
  ## Of a value, as a reader gives it: "bpm".
  readingSpecs[rd].unit
