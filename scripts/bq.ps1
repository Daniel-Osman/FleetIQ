#requires -Version 7
<#
  bq.ps1 — the only door to BigQuery in this repo.

  Provenance: every SQL submitted here carries a first-line marker holding BOTH the relative path
  of the file and the SHA-256 of its body:
      -- fleetiq-file:<relative-path> sha256:<64 hex>
  The hash is sha256(UTF8(TrimEnd(body))). BigQuery appends exactly one trailing newline to the
  stored text, so both sides trim the trailing edge before hashing; measured 2026-11-24,
  263 characters in, 263 back, hashes equal. The path is there because a hash proves only the
  content: two files with identical bodies would otherwise share one job. Inline SQL, including
  the guard's own metadata query, is not a file and uses the literal path `inline`. The gate
  requires path, hash, body, clock and cap from one `bq show -j`, so a reused job id cannot pass
  and neither can two paths against one execution.

  Spend: month-to-date billed bytes are QUERIED from INFORMATION_SCHEMA.JOBS_BY_PROJECT, never
  summed from the CSV. `IFNULL(statement_type,'') <> 'SCRIPT'` — a SCRIPT parent row is the rollup
  of its children, and one snapshot showed script_parent_billed - child_billed = 0, so excluding
  SCRIPT counts each byte once. The guard's own metadata query is added to the total. If the
  metadata is missing, malformed, unattributable or unbilled, every job is refused: empty must
  never read as zero.

  Ledger: docs/costs/run-log.csv is the human record, appended on the success path and the failure
  path with the bytes `bq show -j` reports. Both `bytes_processed` and `bytes_billed` are read from
  that response. Rows written before 2026-11-24 19:50 have an empty `bytes_processed` because the
  reader never asked for it; they stay empty, and no zero is invented for them. Unknown telemetry
  is written empty and printed as `unknown`, never as 0. `-LogPath` exists so the guard attack can
  use a throwaway ledger.

  Cap: one value, resolved once. `-MaxGiB n` takes a double and keeps its legacy meaning
  (`-MaxGiB 0` is no limit to BigQuery), but a fraction is honoured: `-MaxGiB 0.0625` is
  exactly 67,108,864 B. A positive value whose byte equivalent floors below one byte refuses
  instead of becoming 0. `-MaxBytes n` is the byte-level surface, for caps a whole GiB cannot
  express (B1, tasks/plan-m02b.md), and takes a positive count: an explicit `0` or a negative
  refuses. Only the absent flag falls back to the default, still 1 GiB. Both flags on one call
  refuses. The guard decision, the submitted `--maximum_bytes_billed`, the ledger's cap_bytes
  and every message read that one resolved value, so the job and the record cannot disagree
  (D25).

  Rows: `bq query` prints at most 100 rows unless `--max_rows` is passed, and it truncates
  silently - no marker, no warning, exit 0. Every query here gets the same explicit
  `--max_rows=10000`: the guard's metadata read and the payload call. 10,000 is 5.6x the largest
  legitimate result in this repo (exec.json, 1,797 rows) and the smallest round ceiling that
  covers it with room for a wider export; the default 100 cut the 126-row forecast extract to
  100 with no error (D44). A legitimate result above 10,000 rows is a query defect, not a reason
  to raise the number quietly: raise it here, with the reason recorded.

  Usage:
    ./scripts/bq.ps1 q "SELECT 1 AS ok"
    ./scripts/bq.ps1 run sql/silver/silver_build.sql -MaxGiB 60
    ./scripts/bq.ps1 run sql/gold/gold_query.sql -MaxBytes 1048576
    ./scripts/bq.ps1 guard        # decision self-test, no BigQuery call
#>
[CmdletBinding()]
param(
  [Parameter(Position=0)][ValidateSet('q','run','guard')][string]$Mode = 'q',
  [Parameter(Position=1)][string]$Sql,
  [double]$MaxGiB = 1,
  [int64]$MaxBytes = 0,
  [switch]$NoCache,
  [string]$LogPath = ''
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$log = if ($LogPath) { $LogPath } else { Join-Path $root 'docs/costs/run-log.csv' }
$project = 'fleetiq-analytics-2026'
$bt = [char]96
$nl = [char]10
$sq = [char]39
# 250 GiB: the 150 GiB ceiling was sized for a project with billing linked. This project is in the
# BigQuery sandbox, where the allowance is per project (docs/decisions.md D11). Synchronised in the
# docs as D11, not re-decided. A one-time override comes from the environment, never from an edit:
# FLEETIQ_MTD_CEILING_GIB raises the ceiling for one cycle (D26). Unset it and 250 is back.
$ceilingGib = 250
if ($env:FLEETIQ_MTD_CEILING_GIB) {
  $parsedCeiling = 0
  if (-not [int]::TryParse("$($env:FLEETIQ_MTD_CEILING_GIB)", [ref]$parsedCeiling) -or $parsedCeiling -le 0) {
    Write-Host "REFUSED: FLEETIQ_MTD_CEILING_GIB is not a positive integer: '$($env:FLEETIQ_MTD_CEILING_GIB)'" -ForegroundColor Red
    exit 2
  }
  $ceilingGib = $parsedCeiling
}
$ceiling = [int64]$ceilingGib * 1GB

function Get-TextHash([string]$text) {
  if ($null -eq $text) { $text = '' }
  $bytes = [Text.Encoding]::UTF8.GetBytes($text.TrimEnd())
  return -join ([System.Security.Cryptography.SHA256]::HashData($bytes) | ForEach-Object { $_.ToString('x2') })
}

function Format-Bytes($b) {
  if ($null -eq $b -or "$b" -eq '') { return 'unknown' }
  return ('{0:N2} MiB' -f ([double]$b / 1MB))
}

function Resolve-BqCap {
  # The one place the cap is decided. Returns @{ ok = $true; bytes; from = 'gib'|'bytes'; gib }
  # or @{ ok = $false; reason }. Both flags refuses: two caps would let the ledger, the guard
  # and the submitted maximumBytesBilled disagree, which is exactly what D25 forbids.
  # -MaxGiB is a double: [Math]::Floor converts it once, so a fractional cap cannot truncate to
  # zero through an [int] parameter. An explicit 0 keeps the legacy no-limit meaning; a positive
  # value below one byte refuses, because a cap that cannot buy one byte is not a cap. -MaxBytes
  # is a positive count. An explicit 0 or a negative refuses; only the absent flag leaves the
  # legacy 1 GiB default in place (tasks/plan-m02b.md, Cap plumbing).
  param([bool]$GiBGiven, [double]$GiB, [bool]$BytesGiven, [int64]$Bytes)
  if ($GiBGiven -and $BytesGiven) {
    return @{ ok = $false; reason = '-MaxGiB and -MaxBytes are mutually exclusive; pass one, not both.' }
  }
  if ($BytesGiven) {
    if ($Bytes -lt 0) { return @{ ok = $false; reason = "-MaxBytes must be a positive integer: $Bytes is negative." } }
    if ($Bytes -eq 0) { return @{ ok = $false; reason = '-MaxBytes must be a positive integer; omit it for the 1 GiB default.' } }
    return @{ ok = $true; bytes = [int64]$Bytes; from = 'bytes' }
  }
  if ($GiB -lt 0) {
    return @{ ok = $false; reason = "-MaxGiB must not be negative: $GiB. Use -MaxGiB 0 only for an explicit no-limit cap." }
  }
  $gibBytes = [int64][Math]::Floor([double]$GiB * 1GB)
  if ($GiB -gt 0 -and $gibBytes -lt 1) {
    return @{ ok = $false; reason = "-MaxGiB $GiB is below one byte; use -MaxBytes for a cap that small." }
  }
  return @{ ok = $true; bytes = $gibBytes; gib = [double]$GiB; from = 'gib' }
}

function Format-Cap($cap) {
  # A cap given in bytes prints in bytes; one given in GiB prints in GiB, as before.
  # Invariant culture keeps the grouping in the message and in the self-test identical.
  if ($cap.from -eq 'bytes') {
    return [string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:N0} B', $cap.bytes)
  }
  return [string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:0.######} GiB', [double]$cap.gib)
}

function Initialize-Ledger {
  $header = 'ts,file,job_id,bytes_processed,bytes_billed,elapsed_ms,cap_bytes,sha256'
  if (-not (Test-Path $log)) { Set-Content -Path $log -Value $header; return 0 }
  $first = Get-Content $log -TotalCount 1
  if ("$first" -like '*sha256*') { return 0 }
  # An 8-field append under a 7-column header would put the hash in no column at all, so the
  # migration is an explicit step: rewrite the header and pad every existing row.
  $rows = @(Import-Csv $log)
  $out = New-Object System.Collections.Generic.List[string]
  $out.Add($header)
  foreach ($r in $rows) {
    $out.Add(("{0},{1},{2},{3},{4},{5},{6}," -f $r.ts, $r.file, $r.job_id, $r.bytes_processed, $r.bytes_billed, $r.elapsed_ms, $r.cap_bytes))
  }
  Set-Content -Path $log -Value $out
  return $rows.Count
}

function Write-Row([string]$rowLabel, [string]$rowJob, $processed, $billed, [int64]$ms, [int64]$capBytes, [string]$hash) {
  $p = if ($null -eq $processed -or "$processed" -eq '') { '' } else { "$processed" }
  $b = if ($null -eq $billed -or "$billed" -eq '') { '' } else { "$billed" }
  ("{0},{1},{2},{3},{4},{5},{6},{7}" -f (Get-Date).ToString('o'), $rowLabel, $rowJob, $p, $b, $ms, $capBytes, $hash) |
    Add-Content -Path $log
}

function Get-JobJson([string]$jobId) {
  $raw = & bq show --format=json "--project_id=$project" -j $jobId 2>$null
  if ($LASTEXITCODE -ne 0 -or -not $raw) { return $null }
  try { return ($raw | ConvertFrom-Json -ErrorAction Stop) } catch { return $null }
}

function Get-JobStats([string]$jobId) {
  # A job may still be finalising when it is read back, so a null answer is retried briefly.
  # `totalBytesProcessed` is read too: the ledger column was empty for every earlier row because
  # the reader never asked for it. Older rows stay empty — no zero is invented for them.
  for ($i = 0; $i -lt 4; $i++) {
    $j = Get-JobJson $jobId
    if ($null -ne $j -and $null -ne $j.statistics -and $null -ne $j.statistics.query) {
      $billed = $null
      $processed = $null
      if ("$($j.statistics.query.totalBytesBilled)" -ne '') { $billed = [int64]$j.statistics.query.totalBytesBilled }
      if ("$($j.statistics.query.totalBytesProcessed)" -ne '') { $processed = [int64]$j.statistics.query.totalBytesProcessed }
      return @{ billed = $billed; processed = $processed }
    }
    Start-Sleep -Milliseconds 400
  }
  return $null
}

function Get-GuardFee([string]$jobId) {
  # The fee must be attributable to THIS job, in THIS project, and finished. A response naming
  # another project or another job, or a job still RUNNING or PENDING, says nothing about what this
  # query cost — so it refuses. A completed job with no byte count also refuses: an unverifiable
  # byte count is a refusal, never a discount.
  $j = Get-JobJson $jobId
  if ($null -eq $j) { return @{ ok = $false; reason = "no job JSON for $jobId" } }
  $p = "$($j.jobReference.projectId)"
  $jid = "$($j.jobReference.jobId)"
  $state = "$($j.status.state)"
  if ($p -ne $project) { return @{ ok = $false; reason = "the response names project '$p', not '$project'" } }
  if ($jid -ne $jobId) { return @{ ok = $false; reason = "the response names job '$jid', not '$jobId'" } }
  if ($state -ne 'DONE') { $shown = if ($state) { $state } else { 'no state' }; return @{ ok = $false; reason = "job $jobId is '$shown', not DONE" } }
  $b = "$($j.statistics.query.totalBytesBilled)"
  if ($b -eq '' -or $b -notmatch '^[0-9]+$') { return @{ ok = $false; reason = "job $jobId completed without a billed byte count" } }
  $processed = $null
  $p2 = "$($j.statistics.query.totalBytesProcessed)"
  if ($p2 -match '^[0-9]+$') { $processed = [int64]$p2 }
  return @{ ok = $true; billed = [int64]$b; processed = $processed }
}

# --- the two pure decisions, shared by the live path and -Mode guard -------------------------
function ConvertFrom-MetadataOutput([string]$raw) {
  # Returns @{ ok = $true; used = [int64] } or @{ ok = $false; reason = '...' }.
  # A digits-only test cannot see a truncated number; a complete JSON array with a typed integer
  # can, which is why the query casts to STRING and this requires the whole structure.
  if ($null -eq $raw -or "$raw".Trim() -eq '') { return @{ ok = $false; reason = 'empty metadata response' } }
  # ConvertFrom-Json accepts a truncated array, so completeness is checked on the text itself.
  $t = "$raw".Trim()
  if (-not $t.StartsWith('[') -or -not $t.EndsWith(']')) { return @{ ok = $false; reason = 'metadata is not a complete JSON array (truncated or partial)' } }
  $parsed = $null
  try { $parsed = @($t | ConvertFrom-Json -ErrorAction Stop) } catch { return @{ ok = $false; reason = 'metadata is not valid JSON' } }
  if ($parsed.Count -ne 1) { return @{ ok = $false; reason = "expected 1 metadata row, got $($parsed.Count)" } }
  $v = "$($parsed[0].used)"
  if ($v -notmatch '^[0-9]+$') { return @{ ok = $false; reason = "used is not a non-negative integer: '$v'" } }
  $n = [int64]0
  if (-not [int64]::TryParse($v, [ref]$n)) { return @{ ok = $false; reason = 'used does not fit a signed 64-bit integer' } }
  return @{ ok = $true; used = $n }
}

function Test-WithinCeiling([int64]$used, [int64]$cap, [int64]$ceiling) {
  if ($used -gt $ceiling) { return $false }
  return (($used + $cap) -le $ceiling)
}

function Test-Budget([int64]$metaUsed, $fee, [int64]$cap, [int64]$ceiling) {
  # $null means the decision cannot be made: an unknown fee must never be read as zero.
  if ($null -eq $fee -or "$fee" -eq '') { return $null }
  return (Test-WithinCeiling ([int64]$metaUsed + [int64]$fee) $cap $ceiling)
}

# Resolved before anything runs, so a contradictory or negative cap refuses with 2 and no job.
$resolvedCap = Resolve-BqCap -GiBGiven $PSBoundParameters.ContainsKey('MaxGiB') -GiB $MaxGiB `
  -BytesGiven $PSBoundParameters.ContainsKey('MaxBytes') -Bytes $MaxBytes
if (-not $resolvedCap.ok) {
  Write-Host "REFUSED: $($resolvedCap.reason)" -ForegroundColor Red
  exit 2
}
$cap = [int64]$resolvedCap.bytes
$capText = Format-Cap $resolvedCap

if ($Mode -eq 'guard') {
  # The decision table. No BigQuery call, no ledger write.
  $script:fails = 0
  function Show([string]$label, [bool]$actual, [bool]$expected) {
    if ($actual -eq $expected) { Write-Host ("guard-selftest {0} -> {1} OK" -f $label, $(if ($actual) { 'allow' } else { 'REFUSE' })) }
    else { Write-Host ("guard-selftest {0} -> {1}, expected {2} FAIL" -f $label, $(if ($actual) { 'allow' } else { 'REFUSE' }), $(if ($expected) { 'allow' } else { 'REFUSE' })) -ForegroundColor Red; $script:fails++ }
  }
  $parseCases = @(
    @{ raw = '';                                          expect = $false; label = 'empty' }
    @{ raw = 'abc';                                       expect = $false; label = 'garbage' }
    @{ raw = '209237049344';                              expect = $false; label = 'bare number, no JSON' }
    @{ raw = '[]';                                        expect = $false; label = 'zero rows' }
    @{ raw = '[{"used":"1"},{"used":"2"}]';               expect = $false; label = 'two rows' }
    @{ raw = '[{"used":"209237049344"';                   expect = $false; label = 'truncated JSON' }
    @{ raw = '[{"used":"abc"}]';                          expect = $false; label = 'non-numeric used' }
    @{ raw = '[{"used":"-5"}]';                           expect = $false; label = 'negative used' }
    @{ raw = '[{"used":"0"}]';                            expect = $true;  label = 'zero' }
    @{ raw = '[{"used":"274877906944"}]';                 expect = $true;  label = '256 GiB parses' }
  )
  foreach ($c in $parseCases) { Show ("metadata " + $c.label) ((ConvertFrom-MetadataOutput $c.raw).ok) $c.expect }
  $cap = [int64]1GB
  Show 'decision 0 GiB used'          (Test-WithinCeiling 0 $cap $ceiling) $true
  Show 'decision exactly at ceiling'  (Test-WithinCeiling ([int64]$ceiling - $cap) $cap $ceiling) $true
  Show 'decision one byte over'       (Test-WithinCeiling ([int64]$ceiling - $cap + 1) $cap $ceiling) $false
  Show 'decision one byte past the ceiling' (Test-WithinCeiling ($ceiling + 1) $cap $ceiling) $false
  # The fee must change the decision: without it the job fits, with it the job does not.
  $meta = [int64]$ceiling - $cap - 20MB
  Show 'fee ignored would allow'      (Test-Budget $meta 0 $cap $ceiling) $true
  Show 'fee included crosses the line' (Test-Budget $meta 20971521 $cap $ceiling) $false
  Show 'unknown fee cannot decide'    ($null -eq (Test-Budget $meta $null $cap $ceiling)) $true

  # --- cap plumbing: -MaxGiB legacy, -MaxBytes, exclusivity. All offline. -------------------
  # A probe that throws (the resolver is missing) reads as a failed case, never as a pass.
  function Show-Cap([string]$label, [scriptblock]$probe, [bool]$expected) {
    $actual = $false
    try { $actual = [bool](& $probe) } catch { $actual = $false }
    Show $label $actual $expected
  }
  Show-Cap 'cap -MaxGiB 60 resolves 60 GiB' {
    $r = Resolve-BqCap -GiBGiven $true -GiB 60 -BytesGiven $false -Bytes 0
    $r.ok -and $r.from -eq 'gib' -and $r.bytes -eq ([int64]60 * 1GB)
  } $true
  Show-Cap 'cap default resolves 1 GiB' {
    $r = Resolve-BqCap -GiBGiven $false -GiB 1 -BytesGiven $false -Bytes 0
    $r.ok -and $r.from -eq 'gib' -and $r.bytes -eq [int64]1GB
  } $true
  Show-Cap 'cap -MaxBytes 1048576 resolves exact bytes' {
    $r = Resolve-BqCap -GiBGiven $false -GiB 1 -BytesGiven $true -Bytes 1048576
    $r.ok -and $r.from -eq 'bytes' -and $r.bytes -eq [int64]1048576
  } $true
  Show-Cap 'cap -MaxGiB with -MaxBytes refuses' {
    -not (Resolve-BqCap -GiBGiven $true -GiB 1 -BytesGiven $true -Bytes 1048576).ok
  } $true
  Show-Cap 'cap -MaxBytes -1 refuses' {
    -not (Resolve-BqCap -GiBGiven $false -GiB 1 -BytesGiven $true -Bytes -1).ok
  } $true
  Show-Cap 'cap explicit -MaxBytes 0 refuses' {
    -not (Resolve-BqCap -GiBGiven $false -GiB 1 -BytesGiven $true -Bytes 0).ok
  } $true
  Show-Cap 'cap absent -MaxBytes is the 1 GiB default' {
    $r = Resolve-BqCap -GiBGiven $false -GiB 1 -BytesGiven $false -Bytes 0
    $r.ok -and $r.bytes -eq [int64]1GB
  } $true
  Show-Cap 'cap message in bytes' { (Format-Cap (Resolve-BqCap -GiBGiven $false -GiB 1 -BytesGiven $true -Bytes 1048576)) -eq '1,048,576 B' } $true
  Show-Cap 'cap message in GiB'   { (Format-Cap (Resolve-BqCap -GiBGiven $true -GiB 60 -BytesGiven $false -Bytes 0)) -eq '60 GiB' } $true

  Show-Cap 'cap -MaxGiB 0.0625 resolves exactly 67108864 B' {
    $r = Resolve-BqCap -GiBGiven $true -GiB 0.0625 -BytesGiven $false -Bytes 0
    $r.ok -and $r.from -eq 'gib' -and $r.bytes -eq [int64]67108864 -and $r.gib -eq 0.0625
  } $true
  Show-Cap 'cap -MaxGiB below one byte refuses, never zeroes' {
    -not (Resolve-BqCap -GiBGiven $true -GiB 0.0000000001 -BytesGiven $false -Bytes 0).ok
  } $true
  Show-Cap 'cap -MaxGiB negative refuses' {
    -not (Resolve-BqCap -GiBGiven $true -GiB -0.5 -BytesGiven $false -Bytes 0).ok
  } $true
  Show-Cap 'cap message in fractional GiB' { (Format-Cap (Resolve-BqCap -GiBGiven $true -GiB 0.0625 -BytesGiven $false -Bytes 0)) -eq '0.0625 GiB' } $true

  if ($script:fails -gt 0) { Write-Host "guard self-test FAIL ($script:fails)" -ForegroundColor Red; exit 1 }
  Write-Host 'guard self-test OK'
  exit 0
}

if (-not $Sql) { Write-Host 'usage: bq.ps1 q "<sql>" | bq.ps1 run <file> [-MaxGiB n] [-MaxBytes <positive n>] | bq.ps1 guard' -ForegroundColor Red; exit 2 }

$migrated = Initialize-Ledger
if ($migrated -gt 0) { Write-Host "ledger: migrated $migrated rows to the sha256 column" -ForegroundColor DarkGray }

if ($Mode -eq 'run') {
  if (-not (Test-Path $Sql)) { Write-Host "no such SQL file: $Sql" -ForegroundColor Red; exit 2 }
  $body = Get-Content $Sql -Raw
  # One relative path, one spelling, independent of the caller's working directory: repo-relative,
  # forward slashes, no leading `./`. The gate computes its label with the same expression, so the
  # ledger, the marker and the gate compare one string and cannot agree by accident on a substring.
  $label = [IO.Path]::GetRelativePath($root, (Resolve-Path $Sql).Path) -replace '\\', '/'
} else {
  $body = $Sql
  $label = 'inline'
}
$hash = Get-TextHash $body
# Path AND hash: a hash alone proves the content, not which file ran. Two files with identical
# bodies must not be able to share one job.
$marker = "-- fleetiq-file:$label sha256:$hash"
$submitted = $marker + $nl + $body

# --- month-to-date spend, queried. Any gap in the metadata refuses every job. ----------------
$mtdJob = 'fleetiq_mtd_' + [guid]::NewGuid().ToString('N').Substring(0, 8)
$mtdCap = [int64]100MB
$mtdSql = "SELECT CAST(IFNULL(SUM(total_bytes_billed), 0) AS STRING) AS used FROM $bt$project.region-US.INFORMATION_SCHEMA.JOBS_BY_PROJECT$bt WHERE creation_time >= TIMESTAMP_TRUNC(CURRENT_TIMESTAMP(), MONTH) AND IFNULL(statement_type, $sq$sq) <> $sq" + "SCRIPT$sq"
# The guard query is inline SQL, not a file. It is the one statement here that cannot name a file
# path, so it carries the same marker with the literal path `inline` — every submitted SQL carries
# a marker; only the path is unusual.
$mtdMarker = "-- fleetiq-file:inline sha256:$(Get-TextHash $mtdSql)"
$mtdOut = ("$mtdMarker" + $nl + $mtdSql) | & bq query --use_legacy_sql=false "--job_id=$mtdJob" "--maximum_bytes_billed=$mtdCap" '--format=json' '--quiet' '--max_rows=10000' "--project_id=$project" 2>&1
$mtdCode = $LASTEXITCODE
$fee = Get-GuardFee $mtdJob
$mtdText = (@($mtdOut) | ForEach-Object { "$_" }) -join $nl

# The guard query bills too, so its row is written whether it succeeded or not.
if ($fee.ok) {
  Write-Row 'guard:information_schema' $mtdJob $fee.processed $fee.billed 0 $mtdCap (Get-TextHash $mtdSql)
  Write-Host ("guard job {0}: metadata query billed {1} of its {2:N0} MiB cap" -f $mtdJob, (Format-Bytes $fee.billed), ($mtdCap / 1MB)) -ForegroundColor DarkGray
} else {
  Write-Row 'guard:information_schema' $mtdJob $null $null 0 $mtdCap (Get-TextHash $mtdSql)
  Write-Host ("guard job {0}: metadata response is not attributable — {1}" -f $mtdJob, $fee.reason) -ForegroundColor DarkGray
}

function Refuse([string]$reason) {
  Write-Host "REFUSED: $reason" -ForegroundColor Red
  Write-Host '  Refusing to run blind rather than falling back to the CSV ledger.' -ForegroundColor Red
  Write-Host '  No target job was submitted.' -ForegroundColor Red
  exit 2
}

if ($mtdCode -ne 0) {
  @($mtdOut) | ForEach-Object { Write-Host "$_" -ForegroundColor Red }
  Refuse "the month-to-date query exited $mtdCode."
}
$meta = ConvertFrom-MetadataOutput $mtdText
if (-not $meta.ok) { Refuse "month-to-date spend could not be read: $($meta.reason)." }
if (-not $fee.ok) { Refuse "the guard query's own billed bytes cannot be verified: $($fee.reason)." }
$decision = Test-Budget $meta.used $fee.billed $cap $ceiling
if ($null -eq $decision) { Refuse 'the guard query''s own billed bytes are unknown, so no decision is possible.' }
$used = [int64]$meta.used + [int64]$fee.billed
Write-Host ("guard: month-to-date billed {0:N2} GiB (includes {1} for this check)" -f ($used / 1GB), (Format-Bytes $fee.billed)) -ForegroundColor DarkGray
Write-Host '  snapshot only; this does not reserve capacity against concurrent jobs.' -ForegroundColor DarkGray

if (-not $decision) {
  Write-Host ("REFUSED: project guard. month-to-date billed {0:N2} GiB + cap {1} > {2} GiB ceiling." -f ($used / 1GB), $capText, ($ceiling / 1GB)) -ForegroundColor Red
  Write-Host '  This guard is project-scoped; account-wide usage is not observable without billing export.' -ForegroundColor DarkGray
  Write-Host '  No target job was submitted.' -ForegroundColor Red
  exit 2
}

$jobId = "fleetiq_$(Get-Date -Format 'yyyyMMdd_HHmmss')_$([guid]::NewGuid().ToString('N').Substring(0,6))"
$cli = @('query','--use_legacy_sql=false',"--job_id=$jobId","--maximum_bytes_billed=$cap",'--format=csv','--quiet','--max_rows=10000',"--project_id=$project")
if ($NoCache) { $cli += '--nouse_cache' }

$sw = [System.Diagnostics.Stopwatch]::StartNew()
$out = $null
$code = 1
$bb = $null
$pp = $null
try {
  $out = $submitted | & bq @cli 2>&1
  $code = $LASTEXITCODE
}
finally {
  $sw.Stop()
  # A failed job still bills, so the row is written on both paths. try/finally, not if/else.
  $st = Get-JobStats $jobId
  if ($st) { $bb = $st.billed; $pp = $st.processed }
  Write-Row $label $jobId $pp $bb $sw.ElapsedMilliseconds $cap $hash
}

if ($code -ne 0) {
  $out | ForEach-Object { Write-Host "$_" -ForegroundColor Red }
  Write-Host ("job {0} FAILED  billed {1}  elapsed {2} ms  cap {3} (row written)" -f $jobId, (Format-Bytes $bb), $sw.ElapsedMilliseconds, $capText) -ForegroundColor Red
  exit $code
}

$out
Write-Host ("job {0} ok  billed {1}  elapsed {2} ms  cap {3}  sha256 {4}" -f $jobId, (Format-Bytes $bb), $sw.ElapsedMilliseconds, $capText, $hash.Substring(0, 12)) -ForegroundColor Green
Write-Host '  guard: project-scoped; account-wide usage not observable without billing export.' -ForegroundColor DarkGray
exit 0
