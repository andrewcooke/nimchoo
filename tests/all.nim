## Every test.  The files mirror src/nimchoo/: tests/<dir>/test_<file>.nim tests
## <dir>/<file>.nim (some cover a few neighbouring files); tests/support/ holds
## what they share.
{.push warning[UnusedImport]: off.}
import ./support/env # (first: the tests use a cache and a log of their own)
import
  ./[
    test_completion, test_giving, test_head, test_introspect, test_settings,
    test_structure,
  ]
import
  ./activity/activities/[
    test_activityframes, test_activityvalues, test_calendarframe, test_command,
    test_criteria, test_delete, test_landmarkrides, test_mapfeatures, test_mapframes,
    test_maplines, test_retire, test_table, test_temperature,
  ]
import ./activity/activities/test_completion as sportCompletion
import ./activity/activities/test_imported as activitiesImported
import ./activity/activities/test_summarysection as activitiesSection
import
  ./activity/altitude/[
    test_ascent, test_blend, test_drawing, test_ensure, test_fill, test_plotframe,
    test_profile, test_rules, test_stored, test_terraintiles,
  ]
import ./activity/bests/test_besttime as bestsBestTime
import ./activity/bests/test_gains as bestsGains
import ./activity/bests/test_subject as bestsSubject
import ./activity/bests/test_summarysection as bestsSummarySection
import ./activity/bests/test_targets as bestsTargets
import ./activity/bests/test_windows as bestsWindows
import ./activity/bests/test_work as bestsWork
import
  ./activity/climbs/[
    test_calendarframe, test_chosen, test_command, test_criterion, test_detect,
    test_duplicates, test_found, test_naming, test_pipeline, test_report,
    test_retiredride, test_work,
  ]
import ./activity/climbs/test_completion as climbCompletion
import ./activity/climbs/test_describe as climbsDescribe
import ./activity/climbs/test_edit as climbsEdit
import ./activity/climbs/test_imported as climbsImported
import ./activity/climbs/test_kept as climbsKept
import ./activity/climbs/test_mapfeatures as climbsMapFeatures
import ./activity/climbs/test_mapframes as climbsMapFrames
import ./activity/climbs/test_params as climbsParams
import
  ./activity/ff/[
    test_calc, test_calendarshades, test_curve, test_impulses, test_selectedimpulse,
    test_stats, test_summarysection, test_zonesection,
  ]
import ./activity/ff/test_completion as ffCompletion
import ./activity/ff/test_params as ffParamsTest
import ./activity/ranks/[test_places, test_ranks]
import
  ./activity/sectors/
    [test_chosen, test_efforts, test_gatecells, test_make, test_match, test_overlap]
import ./activity/sectors/test_attemptsection as sectorsAttempts
import ./activity/sectors/test_byname as sectorsByName
import ./activity/sectors/test_display as sectorsDisplay
import ./activity/sectors/test_effortpicture as sectorsEffortPicture
import ./activity/sectors/test_gap as sectorsGap
import ./activity/sectors/test_listing as sectorsListing
import ./activity/sectors/test_mapfeatures as sectorsMapFeatures
import ./activity/sectors/test_mapframes as sectorsMapFrames
import ./activity/sectors/test_profilesection as sectorsProfileSection
import ./activity/sectors/test_ranks as sectorsRanks
import ./activity/sectors/test_schema as sectorsSchema
import ./activity/sectors/test_summarysection as sectorsSection
import ./activity/segments/[test_automaton, test_detect]
import ./activity/segments/test_command as segmentsCommand
import ./activity/segments/test_mapframes as segmentsMapframes
import ./activity/segments/test_work as segmentsWork
import ./activity/smallmap/[test_mapdrawing, test_mapinsets]
import
  ./activity/tags/
    [test_devices, test_found, test_params, test_sport, test_step, test_tag]
import
  ./core/[
    test_access, test_ask, test_backticks, test_columns, test_complete, test_errors,
    test_excepts, test_fmt, test_globals, test_imports, test_inventory, test_keys,
    test_line, test_logfile, test_markup, test_modes, test_ownership, test_registry,
    test_rules, test_spans, test_tabular, test_theme, test_unitfix,
  ]
import
  ./format/fit/[
    test_activity, test_basetype, test_command, test_decode, test_fuzz, test_header,
    test_load, test_load_errors, test_params, test_profilefuzz, test_sdkcsv, test_time,
    test_tokens,
  ]
import ./format/fit/test_readings as fitReadingsTest
import ./library/args/[test_args, test_usage]
import ./library/atomic/test_atomic
import ./library/bytes/[test_bytes, test_leb128]
import ./library/child/[test_child, test_detached]
import ./library/childasync/test_childasync
import ./library/editable/test_editable
import ./library/fold/test_fold
import ./library/geo/[test_box, test_cells, test_geo, test_position]
import ./library/groups/test_groups
import ./library/hashing/test_hashing
import ./library/lookup/test_lookup
import ./library/near/test_near
import ./library/profiling/test_profiling
import ./library/readings/[test_believed, test_medians]
import ./library/readings/test_readings as readingsTest
import ./library/ride/[test_clean, test_finish, test_stretch]
import ./library/templating/test_templating
import ./library/time/test_time as timeTest
import
  ./library/ui/[
    test_about, test_braille, test_browsing, test_clockspans, test_inset, test_interval,
    test_keyhelp, test_live, test_ranges, test_search, test_style, test_units,
    test_vocabulary, test_window,
  ]
import ./library/vectortile/test_vectortile
import ./library/vectortile/test_fuzz as vectortileFuzz
import ./library/version/test_version
import ./library/warnings/test_warnings
import ./library/xlsx/test_xlsx
import ./library/xlsx/test_fuzz as xlsxFuzz
import ./library/zip/[test_gzipbytes, test_zipbytes, test_zipchild]
import ./library/zip/test_fuzz as zipFuzz
import ./library/zoneinfo/test_zoneinfo
import
  ./reference/names/[
    test_activity, test_climb, test_climbpick, test_codes, test_countries,
    test_countryinfo, test_features, test_landmarks, test_lookup, test_passroad,
    test_places, test_shape,
  ]
import ./reference/names/test_command as landmarkCommand
import ./reference/names/test_completion as landmarkCompletion
import ./reference/names/test_naming as namesNaming
import ./reference/names/test_params as landmarkParams
import ./reference/names/test_rides as landmarkRides
import ./reference/roads/[test_roads, test_routesource]
import
  ./registry/subject/[test_sort, test_steps, test_subjects, test_values, test_views]
import ./registry/upkeep/[test_read, test_upkeep]
import ./resource/cache/[test_cache, test_command, test_files, test_unpack]
import
  ./resource/db/[
    test_access, test_checkpointer, test_command, test_distance, test_functions,
    test_given, test_holding, test_importing, test_invariants, test_multirow,
    test_orders, test_plans, test_schema, test_statement, test_store,
  ]
import ./resource/download/[test_fetch, test_handle]
import ./resource/log/[test_command, test_lines]
import ./resource/themes/test_choose
import
  ./resource/web/[
    test_handler, test_libraries, test_pages, test_request, test_token, test_view,
    test_workers,
  ]
import ./resource/web/test_fuzz as webFuzz
import
  ./spine/importer/[
    test_active, test_batch, test_count, test_display, test_events, test_importer,
    test_logsink, test_params, test_paths, test_pool, test_readers, test_route,
    test_seen, test_visits, test_walk, test_work,
  ]
import ./spine/importer/test_after as importerAfter
import ./spine/importer/test_command as importCommandTests
import ./spine/importer/test_describe as importerDescribe
import ./spine/importer/test_fuzz as importerFuzz
import ./spine/selection/test_selection
import ./spine/series/test_arrays
import ./spine/series/test_step as seriesStep
import
  ./spine/user/
    [test_command, test_keep, test_params, test_session, test_users, test_zones]
import ./spine/user/test_completion as userCompletion
import ./support/timing
import ./tools/[test_dot, test_importorder, test_testrun, test_unused]
import ./view/calendar/test_calendar
import ./view/calendar/test_command as calendarCommandTests
import ./view/calendar/test_frames as calendarFrames
import
  ./view/map/[test_command, test_geojson, test_lines, test_page, test_params, test_web]
import ./view/map/test_registry as mapRegistry
import ./view/plot/test_command as plotCommandTest
import ./view/plot/test_frames as plotFramesTest
import ./view/plot/test_params as plotParamsTest
import ./view/summary/[test_blocks, test_layout]
import ./view/summary/test_command as summaryCommand
{.pop.}
