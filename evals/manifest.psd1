<#
  The gate's manifest. A file listed here must exist, be non-empty, and return output when run.
  A file on disk but not listed here is itself a failure: an unlisted test would never run.
  `evals` must match the case list in cases.psd1, one file per case.
#>
@{
  tests = @(
    'test_bronze_per_year.sql'
    'test_bronze_total.sql'
    'test_counters_agree.sql'
    'test_fixture_rules.sql'
    'test_fixture_shape.sql'
    'test_forecast_baseline_lag.sql'
    'test_forecast_calendar.sql'
    'test_forecast_metric_fixture.sql'
    'test_forecast_provenance.sql'
    'test_forecast_values.sql'
    'test_gold_grain_zone_daily.sql'
    'test_gold_grain_zone_hour.sql'
    'test_gold_keys.sql'
    'test_gold_oracle.sql'
    'test_gold_reconcile_exec_zone.sql'
    'test_gold_reconcile_zone_hour.sql'
    'test_identity.sql'
    'test_no_zero_counter.sql'
    'test_rule_names.sql'
  )
  evals = @(
    'bronze_total.sql'
    'bronze_year_2018.sql'
    'bronze_year_2019.sql'
    'bronze_year_2020.sql'
    'bronze_year_2021.sql'
    'bronze_year_2022.sql'
    'silver_total.sql'
    'counter_out_of_range_timestamp.sql'
    'counter_missing_dropoff.sql'
    'counter_unknown_zone_bucket.sql'
    'counter_null_zone.sql'
    'counter_negative_fare.sql'
    'counter_null_fare.sql'
    'counter_zero_distance.sql'
    'rejects_sum.sql'
    'identity.sql'
    'anchor_public_2018_window.sql'
    'gold_zone_dim_rows.sql'
    'gold_exec_daily_days.sql'
    'gold_zone_daily_rows.sql'
    'gold_trips_total.sql'
    'forecast_band_endpoints.sql'
    'forecast_baseline_mae_holdout.sql'
    'forecast_daily_rows.sql'
    'forecast_holdout_coverage.sql'
    'forecast_holdout_days.sql'
  )
}
