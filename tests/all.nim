## Every test.  The files mirror src/nimchoo/: tests/<dir>/test_<file>.nim tests
## <dir>/<file>.nim (some cover a few neighbouring files); tests/support/ holds
## what they share.
{.push warning[UnusedImport]: off.}
import ./support/env, ./support/timing
import
  ./core/test_access,
  ./db/test_access,
  ./db/test_checkpointer,
  ./db/test_holding,
  ./db/test_orders,
  ./core/test_registry,
  ./core/test_inventory,
  ./core/test_imports,
  ./core/test_excepts,
  ./core/test_fmt,
  ./core/test_rules,
  ./core/test_spans,
  ./core/test_ownership,
  ./core/test_logfile,
  ./core/test_theme,
  ./core/test_globals,
  ./core/test_ask,
  ./core/test_keys,
  ./core/test_unitfix,
  ./core/test_modes,
  ./near/test_distance,
  ./near/test_near,
  ./core/test_line,
  ./core/test_markup,
  ./core/test_ruled,
  ./core/test_backticks,
  ./text/fold/test_fold,
  ./core/test_errors,
  ./test_structure,
  ./core/test_complete,
  ./test_introspect,
  ./test_settings,
  ./test_head,
  ./test_completion,
  ./tools/test_dot,
  ./tools/test_testrun,
  ./tools/test_unused
import ./cache/test_cache
import
  ./altitude/
    [test_blend, test_ensure, test_fill, test_profile, test_stored, test_terraintiles]
import ./subject/[test_sort, test_steps, test_subjects, test_views]
import ./summary/[test_blocks, test_command as summaryCommand, test_layout]
import ./util/zip/test_zipbytes
import ./util/zip/test_gzipbytes
import ./util/zip/test_fuzz as zipFuzz
import ./util/xlsx/test_xlsx
import ./util/xlsx/test_fuzz as xlsxFuzz
import ./util/zip/test_zipchild
import ./util/child/test_child
import ./text/templating/test_templating
import ./util/version/test_version
import ./util/atomic/test_atomic
import ./geo/[test_geo, test_box, test_cells, test_position]
import
  ./fit/[
    test_basetype, test_header, test_time, test_tokens, test_decode, test_sdkcsv,
    test_fuzz,
  ]
import ./fit/[test_command, test_params]
import ./util/bytes/test_bytes
import ./util/hashing/test_hashing
import ./util/lookup/test_lookup
import ./util/warnings/test_warnings
import ./util/childasync/test_childasync
import ./util/profiling/test_profiling
import ./util/bytes/test_leb128
import ./fit/test_load_errors
import ./fit/test_profilefuzz
import ./fit/test_load
import
  ./db/[
    test_statement, test_plans, test_functions, test_store, test_multirow,
    test_invariants, test_schema,
  ]
import ./db/test_command
import ./channels/[test_cadence, test_step]
import ./ff/[test_calc, test_calendarshades, test_curve, test_impulses, test_stats]
import ./ff/test_params as ffParamsTest
import ./editable/test_editable
import ./ff/test_completion as ffCompletion
import ./activities/test_delete
import ./activities/test_activityframes
import ./cache/test_files
import ./cache/test_command
import
  ./importer/[
    test_active,
    test_extract,
    test_route,
    test_importer,
    test_seen,
    test_work,
    test_visits,
    test_clean,
    test_series,
    test_batch,
    test_walk,
    test_pool,
    test_events,
    test_stretch,
    test_naming as importerNaming,
    test_describe as importerDescribe,
    test_fuzz as importerFuzz,
  ]
import ./importer/test_command as importCommandTests
import ./importer/test_params
import ./importer/test_paths
import ./importer/test_display
import ./importer/test_logsink
import ./selection/[test_imported, test_selection]
import ./activities/test_ranges
import ./activities/test_criteria
import ./activities/test_completion as sportCompletion
import ./activities/test_table
import ./activities/test_landmarkrides
import ./activities/test_command
import ./activities/test_mapframes
import ./activities/test_plotframes
import ./activities/test_calendarframe
import ./activities/test_mapfeatures
import ./climbs/test_mapframes as climbsMapFrames
import ./climbs/test_mapfeatures as climbsMapFeatures
import ./calendar/test_calendar
import ./calendar/test_command as calendarCommandTests
import ./calendar/test_frames as calendarFrames
import ./plot/[test_command as plotCommandTest, test_params as plotParamsTest]
import ./map/test_params
import ./map/test_geojson
import ./map/test_page
import ./map/test_registry as mapRegistry
import ./map/test_command
import ./map/test_web
import ./util/args/test_args
import ./util/args/test_usage
import
  ./climbs/[
    test_detect,
    test_pipeline,
    test_work,
    test_report,
    test_attempts,
    test_imported as climbsImported,
    test_naming,
    test_duplicates,
    test_describe as climbsDescribe,
    test_edit as climbsEdit,
  ]
import ./climbs/test_criterion
import ./climbs/test_chosen
import ./climbs/test_found
import ./climbs/test_calendarframe
import ./climbs/test_completion as climbCompletion
import ./climbs/test_command
import ./climbs/test_params as climbsParams
import
  ./segments/[
    test_match,
    test_overlap,
    test_schema as segmentsSchema,
    test_gatecells,
    test_make,
    test_ranks,
    test_summarysection as segmentsSection,
  ]
import ./segments/test_display as segmentsDisplay
import ./names/test_params as landmarkParams
import ./names/test_completion as landmarkCompletion
import ./names/test_command as landmarkCommand
import ./names/test_rides as landmarkRides
import ./download/test_fetch
import ./download/test_handle
import
  ./names/[
    test_countryinfo, test_countries, test_features, test_climbpick, test_codes,
    test_climb, test_lookup, test_shape, test_activity, test_landmarks, test_places,
  ]
import
  ./web/[
    test_request,
    test_token,
    test_handler,
    test_pages,
    test_libraries,
    test_view,
    test_workers,
    test_fuzz as webFuzz,
  ]
import ./user/test_session
import ./user/test_users
import ./user/test_params
import ./user/test_zones
import ./user/test_completion as userCompletion
import ./user/test_command
import ./importer/test_count
import ./bundle/test_unpack
import ./themes/test_choose
import ./ui/[test_units, test_style, test_live, test_vocabulary, test_interval]
import ./log/test_lines
import ./log/test_command
import ./tags/[test_tag, test_step, test_params, test_found, test_sport]
{.pop.}
