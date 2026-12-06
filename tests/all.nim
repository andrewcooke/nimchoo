## Every test.  The files mirror src/nimchoo/: tests/<dir>/test_<file>.nim tests
## <dir>/<file>.nim (some cover a few neighbouring files); tests/support/ holds
## what they share.
{.push warning[UnusedImport]: off.}
import ./support/env, ./support/timing
import
  ./core/test_access,
  ./resource/db/test_access,
  ./resource/db/test_checkpointer,
  ./resource/db/test_holding,
  ./resource/db/test_orders,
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
  ./library/near/test_distance,
  ./library/near/test_near,
  ./core/test_line,
  ./core/test_markup,
  ./core/test_ruled,
  ./core/test_backticks,
  ./library/fold/test_fold,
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
import ./resource/cache/test_cache
import
  ./activity/altitude/
    [test_blend, test_ensure, test_fill, test_profile, test_stored, test_terraintiles]
import ./registry/subject/[test_sort, test_steps, test_subjects, test_views]
import ./view/summary/[test_blocks, test_command as summaryCommand, test_layout]
import ./library/zip/test_zipbytes
import ./library/zip/test_gzipbytes
import ./library/zip/test_fuzz as zipFuzz
import ./library/xlsx/test_xlsx
import ./library/xlsx/test_fuzz as xlsxFuzz
import ./library/zip/test_zipchild
import ./library/child/test_child
import ./library/templating/test_templating
import ./library/version/test_version
import ./library/atomic/test_atomic
import ./library/geo/[test_geo, test_box, test_cells, test_position]
import
  ./format/fit/[
    test_basetype, test_header, test_time, test_tokens, test_decode, test_sdkcsv,
    test_fuzz,
  ]
import ./format/fit/[test_command, test_params]
import ./library/bytes/test_bytes
import ./library/hashing/test_hashing
import ./library/lookup/test_lookup
import ./library/warnings/test_warnings
import ./library/childasync/test_childasync
import ./library/profiling/test_profiling
import ./library/bytes/test_leb128
import ./format/fit/test_load_errors
import ./format/fit/test_profilefuzz
import ./format/fit/test_load
import
  ./resource/db/[
    test_statement, test_plans, test_functions, test_store, test_multirow,
    test_invariants, test_schema,
  ]
import ./resource/db/test_command
import ./activity/channels/[test_cadence, test_step]
import
  ./activity/ff/[test_calc, test_calendarshades, test_curve, test_impulses, test_stats]
import ./activity/ff/test_params as ffParamsTest
import ./library/editable/test_editable
import ./activity/ff/test_completion as ffCompletion
import ./activity/activities/test_delete
import ./activity/activities/test_activityframes
import ./resource/cache/test_files
import ./resource/cache/test_command
import
  ./spine/importer/[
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
import ./spine/importer/test_command as importCommandTests
import ./spine/importer/test_params
import ./spine/importer/test_paths
import ./spine/importer/test_display
import ./spine/importer/test_logsink
import ./spine/selection/[test_imported, test_selection]
import ./activity/activities/test_ranges
import ./activity/activities/test_criteria
import ./activity/activities/test_completion as sportCompletion
import ./activity/activities/test_table
import ./activity/activities/test_landmarkrides
import ./activity/activities/test_command
import ./activity/activities/test_mapframes
import ./activity/activities/test_plotframes
import ./activity/activities/test_calendarframe
import ./activity/activities/test_mapfeatures
import ./activity/climbs/test_mapframes as climbsMapFrames
import ./activity/climbs/test_mapfeatures as climbsMapFeatures
import ./view/calendar/test_calendar
import ./view/calendar/test_command as calendarCommandTests
import ./view/calendar/test_frames as calendarFrames
import ./view/plot/[test_command as plotCommandTest, test_params as plotParamsTest]
import ./view/map/test_params
import ./view/map/test_geojson
import ./view/map/test_page
import ./view/map/test_registry as mapRegistry
import ./view/map/test_command
import ./view/map/test_web
import ./library/args/test_args
import ./library/args/test_usage
import
  ./activity/climbs/[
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
import ./activity/climbs/test_criterion
import ./activity/climbs/test_chosen
import ./activity/climbs/test_found
import ./activity/climbs/test_calendarframe
import ./activity/climbs/test_completion as climbCompletion
import ./activity/climbs/test_command
import ./activity/climbs/test_params as climbsParams
import
  ./activity/segments/[
    test_match,
    test_overlap,
    test_schema as segmentsSchema,
    test_gatecells,
    test_make,
    test_ranks,
    test_summarysection as segmentsSection,
  ]
import ./activity/segments/test_display as segmentsDisplay
import ./reference/names/test_params as landmarkParams
import ./reference/names/test_completion as landmarkCompletion
import ./reference/names/test_command as landmarkCommand
import ./reference/names/test_rides as landmarkRides
import ./resource/download/test_fetch
import ./resource/download/test_handle
import
  ./reference/names/[
    test_countryinfo, test_countries, test_features, test_climbpick, test_codes,
    test_climb, test_lookup, test_shape, test_activity, test_landmarks, test_places,
  ]
import
  ./resource/web/[
    test_request,
    test_token,
    test_handler,
    test_pages,
    test_libraries,
    test_view,
    test_workers,
    test_fuzz as webFuzz,
  ]
import ./spine/user/test_session
import ./spine/user/test_users
import ./spine/user/test_params
import ./spine/user/test_zones
import ./spine/user/test_completion as userCompletion
import ./spine/user/test_command
import ./spine/importer/test_count
import ./resource/bundle/test_unpack
import ./resource/themes/test_choose
import ./library/ui/[test_units, test_style, test_live, test_vocabulary, test_interval]
import ./resource/log/test_lines
import ./resource/log/test_command
import ./activity/tags/[test_tag, test_step, test_params, test_found, test_sport]
{.pop.}
