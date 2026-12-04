-- Independent anchor, not a regression against our own build.
-- Source: bigquery-public-data.new_york_taxi_trips.tlc_yellow_trips_2018, a public shard we did
-- not produce. The expected value is whatever this query returns on the real shard, measured once
-- under a 1 GiB cap and frozen in evals/cases.psd1.
-- It states a property of the source alone: every pickup in the 2018 shard sits inside the 2018 UTC
-- calendar year. It reads nothing of ours, so only a change in the public shard or in this window
-- moves the number, and that is exactly what it is here to notice.
SELECT CAST(COUNTIF(
         pickup_datetime <  TIMESTAMP '2018-01-01 00:00:00+00:00'
      OR pickup_datetime >= TIMESTAMP '2019-01-01 00:00:00+00:00'
    ) AS STRING) AS pickups_outside_2018_utc
FROM `bigquery-public-data.new_york_taxi_trips.tlc_yellow_trips_2018`;
