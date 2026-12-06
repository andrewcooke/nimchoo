
i'd like to reconsider the package-based structure that we have now.

i don't particularly want this to be a critical review.  instead, i'd
like to understand the problem more.

what i like most, and don't want to lose, is the strict separation of
types.  at least as i understand it, a display package, for example,
has no knowledge of the types in a data package (where by display
package i mean something like map or ploy, and a data package is
something like activities or ff).

i think a useful place to start might be to classify the packages into
different types.  maybe it would be useful to have a table that lists
packages and has columns for all the different properties of a package
we can think of.  like which it defines a selection, whether it adds
to the database, whether it presents commands to the user, etc etc.
from this we might be able to define different kinds of packages
(something more clearly defined than "data" or "display").

then i would like to look at the relationships between these kinds of
packages and the callbacks they use.  maybe we also have different
ways of categorizing callbacks - claude already mentioned some are
just "pushing data up", for example.  maybe we can use the table
approach with different properties, as above.

building on this, i'd like to see what the correlation is between
kinds of packages and kinds of callbacks.

in a different direction, i'd also like to look at the package
mechanism as it exists now.  this might be a focused critical review.
is there any way to improve it technically?  would some kind of
mini-language help in any way?

another direction is to survey what solutions are already out there.
i think this is based on OSI currently?  and/or something java has.  i
don't know a lot about this - maybe claude can summarise the differnet
approaches?  but i think this should come after the work above, when
we have a clearer understanding of what we have now.

as we do all this i'd like to keep a few use cases in mind:
- one would be adding support for power meters
- another would be reproducing an existing display package with a new
  output type (ascii plots, for example)
- another might be adding a different file type instead of fits - i
  suspect that would cause chaos right now?

i asked some questions to gemini and go this repsonse:

    This makes the domain crystal clear: you are building a fitness / activity telemetry analytics system (parsing .fit files—and later .gpx, .tcx, Strava API, etc.—storing tracks, laps, climbs, and power data in a database, and rendering maps, plots, and calendars).
    In this domain, you actually have three distinct axes of extensibility:
    1. Ingestors (File/Source Parsers): .fit, .gpx, .tcx
    2. Domain / Analytics Modules (Data & Tables): Base activities, GPS tracks, detected climbs, power meter metrics, heart rate zones
    3. Visualizers (Displays): Maps, time-series plots, training calendars, summary cards
    If I were architecting this, I would use a Three-Layer Pipeline Architecture connected by Domain-Agnostic Visual Primitives (IR) and Database Foreign Keys to a Core activities Spine.

    1. The Core Spine + Extension Tables (Database Layer)

    Keep a tiny core schema that every module agrees on, and let feature modules attach their own tables via foreign keys:
    • Core Spine: activities (id, start_time, duration, sport_type, source_hash)
    • Extension Tables (Owned by Modules):
	    • gps_points (activity_id, timestamp, lat, lon, elevation)
	    • power_samples (activity_id, timestamp, watts, cadence, balance)
	    • climbs (id, activity_id, start_idx, end_idx, elevation_gain, avg_grade)
    Why this works: A climbs module or power module can be added later with its own migration, linking back to activities.id without altering the core table.

    2. Visual Primitives as the Contract (Decoupling Data from Displays)

    Display modules should never know what a "climb" or a "power meter" is. Instead, your core module defines generic Visual Primitives (your Intermediate Representation):
    • Geo Primitives: GeoPath (polyline), GeoSegment (highlighted sub-path with color/label), GeoMarker (pin)
    • Chart Primitives: TimeSeries (x/y arrays + unit + label), IntervalHighlight (shaded vertical band on a chart), Distribution (histogram/zones)
    • Calendar Primitives: CalendarEvent (date, duration, intensity/color, summary badge)

    How a New Data Module Plugs In:

    When someone writes a climbs module:
    • It creates the climbs table and runs climb-detection logic on new activities.
    • It registers a Visual Provider for activity_id that queries climbs and outputs:
	    • A GeoSegment (so the Map module automatically highlights steep climbs on the route in red).
	    • An IntervalHighlight (so the Plot module automatically shades climb regions on the elevation/power chart).
	    • A SummaryMetric (so any summary table shows "3 Climbs, 850m gain").
    Neither the Map module nor the Plot module was edited—they just know how to render GeoSegment and IntervalHighlight.

    3. Decoupling File Formats via an Ingestion Event / Record Stream

    To support .fit now and .gpx/.tcx/APIs later without changing your data modules:
    • Ingestors (e.g., fit_parser, gpx_parser) parse raw files into a generic Raw Telemetry Stream (e.g., an iterator of Record(timestamp, fields: Map[string, Value]) + SessionSummary).
    • When an activity is imported, the core emits an ActivityIngested(activity_id, telemetry_stream) hook.
    • Data Modules subscribe to ingestion:
	    • The power module checks if watts exists in the stream; if so, it populates power_samples.
	    • The gps module checks for lat/lon; if so, it populates gps_points.
	    • The climbs module listens for ActivityIngested (or GpsPointsSaved), analyzes the grade, and populates climbs.
    Adding a new file format (like .gpx) only requires writing a parser that emits the standard TelemetryStream. All existing data modules (power, climbs, etc.) work on .gpx files immediately.

    End-to-End Flow


    Summary of Module Boundaries


    Layer	Knows About	Does NOT Know About
    Ingestors (.fit, .gpx)	File binary/XML format, generic TelemetryStream	Database tables, climbs, maps, plots
    Data Modules (power, climbs)	Own SQL tables, TelemetryStream, VisualPrimitives	File formats, how maps/plots are drawn
    Display Modules (map, plot, calendar)	VisualPrimitives (GeoPath, TimeSeries, etc.)	SQL tables, .fit files, what a "climb" or "watt" is

    If you'd like to dive deeper into any piece of this, let me know:
    • Which language & UI/plotting libraries you're using (e.g., Nim + gnuplot/plotly/web)
    • Whether re-processing old activities (e.g., running a newly added climbs module across 500 existing .fit files in your DB) is a requirement
    I can help design the exact interfaces and database migration/backfill hooks for it.

i don't particularly favour this (it sounds a bit complicated), but it might be relevant.

when i asked it further it seemed to think this was similar or
complementary to our current approach (which i think is roughly
osgi?).

when i pushed it further:

    That "explosion of dependencies and registrations" is the classic OSGi trap. It almost always happens for two reasons: fine-grained domain services (creating a new service interface for every new data type) and boilerplate registration wiring (every bundle manually registering 5 different providers).
    To collapse that explosion back down to something small and predictable, I would make two structural changes: replace dozens of specific service interfaces with one unified bundle descriptor (or declarative registration), and shift data access to declarative queries/views where possible.
    Here is how to diagnose and fix the explosion.
    1. Why the Explosion Happens

	Interface Proliferation: If climbs exports IClimbService, power exports IPowerService, and laps exports ILapService, then every display bundle ends up importing every data bundle's API—recreating the exact coupling OSGi was supposed to prevent.
	Service Fragmentation: A single data module (like climbs) might need to register a MigrationProvider, IngestListener, MapOverlayProvider, ChartSeriesProvider, and SummaryProvider—5 separate service registrations per module.
	Cross-Bundle Data Dependencies: climbs needs GPS elevation, so climbs imports gps_bundle, which imports fit_bundle, creating a deep dependency tree.

    2. Four Ways to Collapse Dependencies & Registrations
    A. Replace Multiple Service Interfaces with One "Feature Manifest"
    Instead of every module registering 5 different services into OSGi, define one top-level interface in core_api (e.g., IAnalyticsModule or IFeaturePlugin) that bundles everything a module can offer as optional hooks:
    text

    interface IFeaturePlugin:
      id(): string
      migrations(): List<SQL>
      onIngest(activityId, stream): void          // optional no-op
      getMapLayers(activityId): List<GeoPrimitive> // optional empty list
      getPlotSeries(activityId): List<TimeSeries>  // optional empty list
      getCalendarMetrics(dateRange): List<Metric>  // optional empty list

    Use code with caution.

	Result: Every data module makes exactly one registration (register(ClimbsPlugin)), and every display module imports only core_api. Adding a new capability (like getSummaryCards) only adds one default method to IFeaturePlugin without touching existing plugins.

    B. Use Declarative / Annotation-Based Registration (DS)
    If you are writing manual context.registerService(...) boilerplate in activators, switch to Declarative Services (DS) (using annotations/macros like @Component or compile-time registration macros).

	Result: Registration code drops to a single annotation on your class/module, and the runtime wires dependencies automatically without manual activator classes.

    C. Decouple Data Modules via the Database (Not Service Calls)
    If climbs needs elevation data from gps, do not make climbs import gps_bundle's code API.

	Option 1 (Shared Core Tables): Put fundamental telemetry (activity_points: timestamp, lat, lon, elevation, distance) in the core schema so climbs only depends on core.
	Option 2 (Event/Stage Ordering): Give onIngest a simple priority/stage number (Stage 1: Raw Streams -> Stage 2: Derived Features). gps writes to gps_points in Stage 1; climbs reads gps_points via SQL (or a generic ITelemetryStore.getSeries("elevation") lookup in core) in Stage 2. Zero bundle-to-bundle imports.

    D. Let Displays Query Generic Metadata / SQL Views Instead of Calling Services
    Not every display needs a programmatic OSGi service call.

	If your calendar or summary tables just need numbers (total_climb_meters, normalized_power), have data modules write key-value rows into a single core table: activity_metrics(activity_id, metric_key, value, unit, display_label).
	Result: The Calendar and Summary displays simply SELECT * FROM activity_metrics—eliminating dozens of IMetricProvider service registrations altogether.

    Before vs. After
    Pain Point	Current ("Explosion")	Streamlined ("Hub & Spoke")
    Imports per Display	Imports core + gps + power + climbs APIs	Imports only core_api
    Registrations per Module	4–6 separate OSGi service registrations	1 registration (IFeaturePlugin) or 1 annotation
    Cross-Data Dependencies	climbs imports gps service interface	climbs reads core telemetry or activity_metrics
    Simple Numbers/Stats	Custom provider interface per stat	Single activity_metrics SQL table in core

which is an awfully long way of saying that it is suggesting combining
packages, afaict.

