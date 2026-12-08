-- eval: gold.zone_hour_profile holds 42,173 measured (zone, day_of_week, hour_of_day) cells
-- against the 43,680 ceiling. The mart is sparse by construction, so a dropped or duplicated cell
-- changes this count; M-02a froze the other three marts, not this one.
SELECT COUNT(*) AS n
FROM `fleetiq-analytics-2026.gold.zone_hour_profile`;
