-- Injection: a deliberate ONE-KEY mutation of gold.zone_daily, which holds 402,813 rows. This copy
-- removes exactly one row — service_date 2021-03-02 in zone '132' — and nothing else, so the copy is
-- 402,812 rows and the gate's count check can prove the mutation did what it claims.
-- Why that key: 2021-03-02 is a real service date in the mart and '132' is a real zone, so the
-- removed row is an actual zone-day, not an invented one. `zone_id` is STRING in this project, so
-- the literal is '132', never a bare number. A key that did not exist would leave 402,813 rows, and
-- the gate must refuse that rather than pass it.
-- The gate drops `bench.tmp_zone_daily` afterwards on the success path and on the failure path,
-- then proves the drop in `INFORMATION_SCHEMA.TABLES`: it counts this name plus two known bench
-- witnesses, `classification` and `rule_fixture`. Absence counts only when both witnesses are still
-- visible, so a probe that cannot see `bench` fails closed; it must also agree with a failing
-- `bq show`, or the run refuses. Nothing else reads this table; this injection owns it.
CREATE OR REPLACE TABLE `fleetiq-analytics-2026.bench.tmp_zone_daily` AS
SELECT *
FROM `fleetiq-analytics-2026.gold.zone_daily`
WHERE NOT (service_date = DATE '2021-03-02' AND zone_id = '132');
