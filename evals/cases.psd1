<#
  Frozen expectations. Values written from the rule-table pass printed by
  `./scripts/build.ps1 -Phase silver` on 2026-11-24, plus shard metadata for the per-year rows,
  plus the gold build measured 2026-11-26 (M-02a).
  Never edited to reach green: a change is a spec change, recorded in docs/decisions.md.

  The SQL lives in sql/evals/<file> and is run through scripts/bq.ps1, so no query is inline and
  no quote escaping sits in this data file. `count` is the expected case total: the gate refuses
  to report success when the loaded count differs, because a truncated list once ran 3 of 16.

  Twenty-one of these are drift checks against our own build outputs, including the four gold cases
  added for M-02a (`gold_zone_dim_rows`, `gold_exec_daily_days`, `gold_zone_daily_rows`,
  `gold_trips_total`). `anchor_public_2018_window` is the one independent anchor: its expected
  value comes from the public shard itself, measured on 2026-11-24 under a 1 GiB cap (785 MiB
  billed), not from anything we built.

  Two gold expectations are stronger than a repeated build number. `gold_trips_total` = 272085511
  is the frozen `silver_rows` count, so a trip lost at the executive grain changes it: the sum of
  `gold.exec_daily.trips` must still equal silver's row count. `gold_exec_daily_days` = 1797 is
  proven the same way: `test_gold_oracle` matched `exec_daily` against silver's own distinct
  service dates in both directions, so the day count comes from silver, not from the mart.
#>
@{
  count = 27
  cases = @(
    @{ name = 'bronze_total';   file = 'bronze_total.sql';   expected = '279279726' }
    @{ name = 'bronze_year_2018'; file = 'bronze_year_2018.sql'; expected = '102871376' }
    @{ name = 'bronze_year_2019'; file = 'bronze_year_2019.sql'; expected = '84598433' }
    @{ name = 'bronze_year_2020'; file = 'bronze_year_2020.sql'; expected = '24649081' }
    @{ name = 'bronze_year_2021'; file = 'bronze_year_2021.sql'; expected = '30904297' }
    @{ name = 'bronze_year_2022'; file = 'bronze_year_2022.sql'; expected = '36256539' }
    @{ name = 'silver_total';    file = 'silver_total.sql';    expected = '272085511' }
    @{ name = 'counter_out_of_range_timestamp'; file = 'counter_out_of_range_timestamp.sql'; expected = '677385' }
    @{ name = 'counter_missing_dropoff';        file = 'counter_missing_dropoff.sql';        expected = '0' }
    @{ name = 'counter_unknown_zone_bucket';    file = 'counter_unknown_zone_bucket.sql';    expected = '3527294' }
    @{ name = 'counter_null_zone';              file = 'counter_null_zone.sql';              expected = '1741' }
    @{ name = 'counter_negative_fare';          file = 'counter_negative_fare.sql';          expected = '679368' }
    @{ name = 'counter_null_fare';              file = 'counter_null_fare.sql';              expected = '0' }
    @{ name = 'counter_zero_distance';          file = 'counter_zero_distance.sql';          expected = '2308427' }
    @{ name = 'rejects_sum';    file = 'rejects_sum.sql';    expected = '7194215' }
    @{ name = 'identity';       file = 'identity.sql';       expected = '0' }
    @{ name = 'anchor_public_2018_window'; file = 'anchor_public_2018_window.sql'; expected = '1282' }
    @{ name = 'gold_zone_dim_rows';    file = 'gold_zone_dim_rows.sql';    expected = '260' }
    @{ name = 'gold_exec_daily_days';  file = 'gold_exec_daily_days.sql';  expected = '1797' }
    @{ name = 'gold_zone_daily_rows';  file = 'gold_zone_daily_rows.sql';  expected = '402813' }
    @{ name = 'gold_trips_total';      file = 'gold_trips_total.sql';      expected = '272085511' }
    # seasonal-naive holdout MAE, frozen from job fleetiq_20261206_111141_f4d55b on 2026-12-06 (A3;
    # ROUND(AVG(ABS(y_t - y_{t-364})), 6) over the 84 frozen holdout days). Never edited to reach green.
    @{ name = 'forecast_baseline_mae_holdout'; file = 'forecast_baseline_mae_holdout.sql'; expected = '11958.690476' }
    # forecast table shape and the frozen holdout window, measured from gold.forecast_daily on
    # 2026-12-06 under A2 (98 rows, 84 eval dates) and read from A3's frozen lag (which proves the
    # 84-day holdout). These are structural, not model accuracy: the model's MAE/MAPE/MASE move on
    # retrain and are recorded with their job id in docs/costs/forecast.md, never frozen here.
    @{ name = 'forecast_daily_rows';            file = 'forecast_daily_rows.sql';            expected = '98' }
    @{ name = 'forecast_holdout_days';          file = 'forecast_holdout_days.sql';          expected = '84' }
    @{ name = 'forecast_holdout_coverage';      file = 'forecast_holdout_coverage.sql';      expected = '0' }
    @{ name = 'forecast_band_endpoints';        file = 'forecast_band_endpoints.sql';        expected = '0' }
    # the profile's measured row count (docs/model/dictionary.md): sparse by construction, so a
    # dropped or duplicated cell changes it. M-02a froze the other three marts, not this one.
    @{ name = 'gold_zone_hour_profile_rows';    file = 'gold_zone_hour_profile_rows.sql';    expected = '42173' }
  )
}
