# FleetIQ — project conventions

Deck rules in `../../AGENTS.md` apply. This file adds only what is local.

- **No query without a cap.** Every `bq query` goes through `scripts/bq.ps1`, which passes
  `--maximum_bytes_billed`, stamps the SQL with the file's relative path and SHA-256 as
  `-- fleetiq-file:<path> sha256:<hash>`, writes
  `docs/costs/run-log.csv`, and enforces a 250 GiB monthly project ceiling by querying
  `INFORMATION_SCHEMA`, never by summing the CSV. Inline SQL in a shell command is banned twice
  over: the tool scanner rejects backticks, and the cap is easy to forget.
- **Layer is the dataset.** `bronze.`, `silver.`, `gold.`, `bench.` — no object prefixes.
- **Tests are SQL that return the offending rows.** Empty result = pass. A test that cannot return
  rows is not a test.
- **Reject rules are ordered** and first match wins. Changing an order changes every count; it is
  a spec change, recorded in `docs/decisions.md`.
- **Frozen numbers.** `evals/cases.psd1` holds the expected counters. Changing one needs a
  recorded reason, never an edit to reach green.
- **Cost first.** A new table or copy needs a storage estimate before it is created.
- **Never** delete the budget alert, commit credentials, or present a modelled number as measured.
