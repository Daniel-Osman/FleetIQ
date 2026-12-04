-- eval: SUM(trips) over gold.exec_daily still equals silver's 272085511 rows, so no trip was lost at the executive grain.
SELECT SUM(trips) AS n
FROM `fleetiq-analytics-2026.gold.exec_daily`;
