#requires -Version 7
<#
  gate.ps1 — every SQL test (0 rows = pass) and every frozen eval case.
  Every query goes through scripts/bq.ps1, so every one carries a byte cap and a body hash.

  What is asserted before any PASS:
  - The gating stack does not move. `scripts/bq.ps1`, `scripts/gate.ps1`, `scripts/build.ps1`,
    `scripts/preflight.ps1` and `scripts/guard-attack.ps1` are hashed at gate start and again at
    gate end; any change fails the gate. The whole `sql/` tree (minus `_rendered`, which the gate writes) is hashed into one
    manifest digest and written to `docs/evidence/sql-manifest.txt`. Both snapshots print, so the
    final tree is provable without git.
  - Discovery is set equality in both directions. A declared file that is absent fails; a file on
    disk that is not declared fails; an empty enumeration fails. Same for evals, across the case
    list, the manifest and the directory. A case list that loads fewer entries than it declares
    fails, and so do duplicate or empty case entries.
  - Provenance. Every executed file is hashed before it runs. The wrapper puts the relative path
    AND that hash in a first line marker, so the gate can require, from `bq show -j` on the ledger
    row for this run:
      a) the marker exists and names the same path,
      b) the marker carries the same hash,
      c) the body after the marker hashes to the same value — the body, not just the comment,
      d) the job was created after the gate started,
      e) the job's `maximumBytesBilled` equals the cap this gate requested, exactly,
      f) exactly one ledger row per path for this run.
    Only the first line can carry the marker: a marker-shaped string inside SQL data proves nothing
    (`-Inject marker-data`). A missing or different cap fails (`-Inject missing-cap`).
  A path plus a hash with one row is what makes two identical bodies at different paths fail: the
  hash alone would accept both against one real job id. A reused or historical job id fails on one
  of the others, whichever way the ledger is edited.

  -Recompute adds ONE live pass over silver.yellow_trips_classified and compares silver_rows and
  all seven counters, rule by rule, to what the build froze.

  Injections prove the checks can go red:
    -Inject drop-negatives   identity check, one row into bench.tmp_*
    -Inject no-tests         discovery aimed at an empty directory
    -Inject swap-eval        a case list with the same count but a different file set
    -Inject forge-ledger     three ledger attacks, each isolated to one control
    -Inject dup-body         two identical bodies at different paths, one job
    -Inject fixture-loss     the fixture conservation test, one row dropped and one repeated
    -Inject marker-data      a marker-shaped string inside SQL data, which must prove nothing
    -Inject missing-cap      a job response with no maximumBytesBilled, which must fail
    -Inject gold-drop-zone   a real mart copy one key short; both reconciles must go red, the copy
                             count must prove the mutation, and the copy must be gone afterwards

  An unknown -Inject value refuses with exit 2 before any query: a typo must not fall through and
  run the gate as if nothing were asked.

  Discovery is a set comparison: order is irrelevant by design. A same-count replacement, an extra
  file, a missing file and a truncated list each fail.
#>
[CmdletBinding()]
param(
  [ValidateSet('foundation','all')][string]$Phase = 'foundation',
  [switch]$Recompute,
  [string]$Inject = '',
  [string]$TestRoot = '',
  [string]$CasesPath = ''
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$bq = Join-Path $PSScriptRoot 'bq.ps1'
$logPath = Join-Path $root 'docs/costs/run-log.csv'
$project = 'fleetiq-analytics-2026'
$bt = [char]96
$nl = [char]10
if (-not $TestRoot) { $TestRoot = Join-Path $root 'sql/tests' }
if (-not $CasesPath) { $CasesPath = Join-Path $root 'evals/cases.psd1' }
$gateStartMs = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
$script:executions = New-Object System.Collections.Generic.List[hashtable]
$script:logSeen = if (Test-Path $logPath) { @(Import-Csv $logPath).Count } else { 0 }
$fail = 0

function Get-TextHash([string]$text) {
  if ($null -eq $text) { $text = '' }
  $bytes = [Text.Encoding]::UTF8.GetBytes($text.TrimEnd())
  return -join ([System.Security.Cryptography.SHA256]::HashData($bytes) | ForEach-Object { $_.ToString('x2') })
}

function Get-SqlHash([string]$path) { return (Get-TextHash (Get-Content $path -Raw)) }

function Get-RelLabel([string]$path) {
  # The same relative spelling the wrapper writes into the marker: repo-relative, forward slashes.
  return ([IO.Path]::GetRelativePath($root, (Resolve-Path $path).Path) -replace '\\', '/')
}

function Invoke-Capped([string[]]$cliArgs, [double]$gib) { return & $bq @cliArgs -MaxGiB $gib }

$scriptFiles = @('scripts/bq.ps1', 'scripts/bench.ps1', 'scripts/gate.ps1', 'scripts/build.ps1', 'scripts/preflight.ps1', 'scripts/guard-attack.ps1')

function Get-FileHashHex([string]$rel) {
  $p = Join-Path $root $rel
  if (-not (Test-Path $p)) { return 'MISSING' }
  return (Get-FileHash -Algorithm SHA256 -Path $p).Hash.ToLower()
}

function Get-StackSnapshot {
  # The gating stack plus a digest of the whole SQL tree. `_rendered` is excluded because the gate
  # writes there; every other SQL file is part of what the gate proves.
  $map = [ordered]@{}
  foreach ($rel in $scriptFiles) { $map[$rel] = Get-FileHashHex $rel }
  $sql = @(Get-ChildItem (Join-Path $root 'sql') -Recurse -Filter '*.sql' -File -ErrorAction SilentlyContinue |
           Where-Object { $_.FullName -notmatch '[\\/]_rendered[\\/]' } | Sort-Object FullName |
           ForEach-Object {
             $rel = ([IO.Path]::GetRelativePath($root, $_.FullName) -replace '\\', '/')
             [pscustomobject]@{ rel = $rel; sha = (Get-FileHash -Algorithm SHA256 -Path $_.FullName).Hash.ToLower() }
           })
  $lines = New-Object System.Collections.Generic.List[string]
  foreach ($k in $map.Keys) { $lines.Add("$k $($map[$k])") }
  foreach ($s in $sql) { $lines.Add("$($s.rel) $($s.sha)") }
  $text = $lines -join $nl
  return @{
    map     = $map
    sql     = $sql
    lines   = $lines
    text    = $text
    sqlHash = (Get-TextHash $text)
  }
}

function Show-StackSnapshot([string]$when, $snap) {
  $head = "stack digest at gate {0} - {1} script(s), {2} SQL file(s), manifest sha256 {3}" -f $when, $snap.map.Count, $snap.sql.Count, $snap.sqlHash.Substring(0, 16)
  Write-Host $head
  foreach ($k in $snap.map.Keys) { Write-Host ("  {0} {1}" -f $k, $snap.map[$k]) }
}

$stackStart = Get-StackSnapshot
Show-StackSnapshot 'start' $stackStart
$evidDir = Join-Path $root 'docs/evidence'
New-Item -ItemType Directory -Force -Path $evidDir | Out-Null
Set-Content -Path (Join-Path $evidDir 'sql-manifest.txt') -Value ($stackStart.lines + "manifest_sha256=$($stackStart.sqlHash)") -Encoding utf8

function Invoke-Executed([string[]]$cliArgs, [double]$gib, [string]$name, [string]$path, [switch]$NoCache) {
  $script:executions.Add(@{ name = $name; label = (Get-RelLabel $path); hash = (Get-SqlHash $path); cap = [int64][Math]::Floor([double]$gib * 1GB) })
  if ($NoCache) { return & $bq @cliArgs -MaxGiB $gib -NoCache }
  return & $bq @cliArgs -MaxGiB $gib
}

function Get-JobJson([string]$jobId) {
  $raw = & bq show --format=json "--project_id=$project" -j $jobId 2>$null
  if ($LASTEXITCODE -ne 0 -or -not $raw) { return $null }
  try { return ($raw | ConvertFrom-Json -ErrorAction Stop) } catch { return $null }
}

function Test-Provenance([hashtable]$exec, [object[]]$rows, [int]$expectedRows, [int64]$clock, [scriptblock]$resolve) {
  # Returns the list of provenance failures. Empty means the job provably ran this file, this run.
  $errs = @()
  $byFile = @($rows | Where-Object { (("$($_.file)" -replace '\\', '/') -replace '^\./', '') -eq $exec.label })
  if ($byFile.Count -ne $expectedRows) {
    return @("expected $expectedRows ledger row(s) for $($exec.label) this run, found $($byFile.Count)")
  }
  foreach ($row in $byFile) {
    if ("$($row.sha256)" -ne $exec.hash) { $errs += "ledger sha256 does not match the file for job $($row.job_id)"; continue }
    $j = & $resolve $row.job_id
    if ($null -eq $j) { $errs += "no job JSON for $($row.job_id)"; continue }
    $q = "$($j.configuration.query.query)"
    $cut = if ($q.IndexOf($nl) -ge 0) { $q.IndexOf($nl) } else { $q.Length }
    $first = $q.Substring(0, $cut).TrimEnd()
    if ($first -notmatch '^-- fleetiq-file:(\S+) sha256:([0-9a-f]{64})$') { $errs += "marker missing in job $($row.job_id)"; continue }
    if ($Matches[1] -ne $exec.label) { $errs += "job $($row.job_id) ran '$($Matches[1])', not '$($exec.label)'"; continue }
    if ($Matches[2] -ne $exec.hash) { $errs += "marker hash differs from the file in job $($row.job_id)"; continue }
    $body = $q.Substring([Math]::Min($cut + 1, $q.Length))
    if ((Get-TextHash $body) -ne $exec.hash) { $errs += "returned body hash mismatch in job $($row.job_id)"; continue }
    if ([int64]$j.statistics.creationTime -lt $clock) { $errs += "job $($row.job_id) predates this gate's clock"; continue }
    if (-not $exec.ContainsKey('cap')) { $errs += "no requested cap recorded for $($exec.label)"; continue }
    $wantCap = [int64]$exec.cap
    $rawCap = "$($j.configuration.query.maximumBytesBilled)"
    if ($rawCap -notmatch '^[0-9]+$') { $errs += "job $($row.job_id) carries no cap"; continue }
    $gotCap = [int64]$rawCap
    if ($gotCap -ne $wantCap) { $errs += "job $($row.job_id) cap $gotCap, requested $wantCap"; continue }
  }
  return $errs
}

# ===================== injections ============================================================
$knownInjections = @('no-tests','swap-eval','drop-negatives','forge-ledger','fixture-loss','dup-body','marker-data','missing-cap','gold-drop-zone')
if ($Inject -ne '' -and $knownInjections -notcontains $Inject) {
  # Nothing validated this before: an unknown value fell through to the normal gate run and read as
  # a pass. A misspelled injection must refuse, not prove something else.
  Write-Host "REFUSED: unknown -Inject value '$Inject'. Known: $($knownInjections -join ', ')" -ForegroundColor Red
  exit 2
}

if ($Inject -eq 'no-tests') {
  # A gate that passes with no tests proves nothing. Aim discovery at an empty directory.
  $empty = Join-Path $env:TEMP ("fleetiq_no_tests_" + [guid]::NewGuid().ToString('N').Substring(0, 6))
  New-Item -ItemType Directory -Path $empty -Force | Out-Null
  & $PSCommandPath -Phase $Phase -TestRoot $empty | Out-Null
  $code = $LASTEXITCODE
  Write-Host "inject no-tests -> gate exit $code"
  if ($code -ne 0) { Write-Host 'gate refused to pass with no tests — good' -ForegroundColor Yellow; exit 1 }
  Write-Host 'gate PASSED with no tests: it cannot fail' -ForegroundColor Red
  exit 2
}

if ($Inject -eq 'swap-eval') {
  # Same case count, different file set: one case repeats another's file and loses its own.
  $spec = Import-PowerShellDataFile $CasesPath
  $cases = @($spec.cases | ForEach-Object { @{ name = $_.name; file = $_.file; expected = $_.expected } })
  $cases[0].file = $cases[1].file
  $lines = @("@{", "  count = $([int]$spec.count)", "  cases = @(")
  foreach ($c in $cases) { $lines += "    @{ name = '$($c.name)'; file = '$($c.file)'; expected = '$($c.expected)' }" }
  $lines += "  )"; $lines += "}"
  $tmp = Join-Path $env:TEMP ("fleetiq_cases_swap_" + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.psd1')
  Set-Content -Path $tmp -Value ($lines -join $nl)
  & $PSCommandPath -Phase $Phase -CasesPath $tmp 2>&1 | Select-Object -First 2 | ForEach-Object { Write-Host "  $_" }
  $code = $LASTEXITCODE
  Write-Host "inject swap-eval -> gate exit $code"
  Remove-Item $tmp -Force -ErrorAction SilentlyContinue
  if ($code -ne 0) { Write-Host 'same count, different set: refused — good' -ForegroundColor Yellow; exit 1 }
  Write-Host 'gate accepted a swapped case list: set equality is not enforced' -ForegroundColor Red
  exit 2
}

if ($Inject -eq 'drop-negatives') {
  $f = Join-Path $root 'sql/tests/inject/inject_drop_negatives.sql'
  Invoke-Executed @('run', $f) 1 'inject_drop_negatives.sql' $f | Out-Null
  $sqlDiff = "SELECT CAST(bronze_rows - silver_rows - IFNULL(reject_rows,0) AS STRING) FROM $bt$project.bench.tmp_clean_dropneg$bt"
  $diff = Invoke-Capped @('q', $sqlDiff) 1
  $v = ($diff | Select-Object -Skip 1 | Where-Object { "$_" -ne '' } | Select-Object -First 1)
  $sqlDrop = "DROP TABLE $bt$project.bench.tmp_clean_dropneg$bt"
  Invoke-Capped @('q', $sqlDrop) 1 | Out-Null
  Write-Host "inject drop-negatives -> identity delta $v"
  if ([int64]$v -ne 0) { Write-Host 'identity FAILED as expected — the check can go red' -ForegroundColor Yellow; exit 1 }
  Write-Host 'identity still held after injection: the test cannot fail' -ForegroundColor Red
  exit 2
}

if ($Inject -eq 'forge-ledger') {
  # Three attacks, each isolating one control. In-memory rows only: the evidence ledger is never
  # rewritten, and the resolver replaces `bq show` so no synthetic job ever exists.
  $target = Join-Path $root 'sql/tests/test_identity.sql'
  $exec = @{ name = 'test_identity.sql'; label = (Get-RelLabel $target); hash = (Get-SqlHash $target); cap = [int64]1GB }
  Invoke-Executed @('run', $target) 1 $exec.name $target | Out-Null
  $attackClock = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
  Invoke-Executed @('run', $target) 1 $exec.name $target | Out-Null
  $newRows = @(Import-Csv $logPath | Select-Object -Skip $script:logSeen)
  $mine = @($newRows | Where-Object { (("$($_.file)" -replace '\\', '/') -replace '^\./', '') -eq $exec.label })
  if ($mine.Count -ne 2) {
    Write-Host "inject forge-ledger -> expected 2 ledger rows for the probe, found $($mine.Count)" -ForegroundColor Red
    exit 2
  }
  $staleRow = $mine[0]
  $realRow = $mine[1]
  $staleJson = Get-JobJson $staleRow.job_id
  $realJson = Get-JobJson $realRow.job_id
  $realResolve = { param($id) if ($id -eq $realRow.job_id) { return $realJson } else { return $staleJson } }

  $results = @()
  $pos = @(Test-Provenance $exec @($realRow) 1 $attackClock $realResolve)
  $results += @{ name = 'positive control (this run''s own job)'; errs = $pos; expect = 'none' }

  # A — the stale job id, same file, same hash: only the clock can catch it.
  $rowA = [pscustomobject]@{ file = $realRow.file; job_id = $staleRow.job_id; sha256 = $exec.hash }
  $errsA = @(Test-Provenance $exec @($rowA) 1 $attackClock $realResolve)
  $results += @{ name = 'A historical job id, hash and marker both valid'; errs = $errsA; expect = 'predates' }

  # B — this run's job, ledger hash valid, body tampered in the returned text: only the body hash
  # can catch it, which is the check a marker-only gate would miss.
  $q = "$($realJson.configuration.query.query)"
  $cut = $q.IndexOf($nl)
  # The body is altered, the marker line is kept byte for byte: only the body hash can catch this.
  $tampered = [pscustomobject]@{
    configuration = [pscustomobject]@{ query = [pscustomobject]@{ query = ($q + $nl + '-- tampered'); maximumBytesBilled = $realJson.configuration.query.maximumBytesBilled } }
    statistics    = [pscustomobject]@{ creationTime = $realJson.statistics.creationTime }
  }
  $errsB = @(Test-Provenance $exec @($realRow) 1 $attackClock { param($id) return $tampered })
  $results += @{ name = 'B returned body altered, marker intact'; errs = $errsB; expect = 'body hash' }

  # C — this run's job, real JSON, ledger hash replaced: only the ledger hash comparison catches it.
  $rowC = [pscustomobject]@{ file = $realRow.file; job_id = $realRow.job_id; sha256 = ('b' * 64) }
  $errsC = @(Test-Provenance $exec @($rowC) 1 $attackClock $realResolve)
  $results += @{ name = 'C ledger hash replaced'; errs = $errsC; expect = 'ledger sha256' }

  $bad = 0
  foreach ($r in $results) {
    $hit = if ($r.expect -eq 'none') { $r.errs.Count -eq 0 } else { @($r.errs | Where-Object { "$_" -like "*$($r.expect)*" }).Count -eq 1 -and $r.errs.Count -eq 1 }
    if ($hit) { $verb = if ($r.expect -eq 'none') { 'accepted as designed' } else { 'refused as designed' }; Write-Host "inject forge-ledger $($r.name) -> $verb" -ForegroundColor Yellow }
    else { Write-Host "inject forge-ledger $($r.name) -> NOT caught: $($r.errs -join ' | ')" -ForegroundColor Red; $bad++ }
  }
  if ($bad -eq 0) { Write-Host 'provenance attack caught all three, and the honest row passed'; exit 1 }
  Write-Host 'provenance check can be fooled: it does not prove the job ran the file' -ForegroundColor Red
  exit 2
}

if ($Inject -eq 'fixture-loss') {
  # The conservation test must fail when a row disappears or repeats. The relation is filtered
  # in place — no table is created, so there is nothing to estimate or drop.
  $testPath = Join-Path $root 'sql/tests/test_fixture_rules.sql'
  $raw = Get-Content $testPath -Raw
  $table = "$bt$project.bench.fixture_classified$bt"
  $key = "pickup_location_id = '132' AND trip_distance = 2.5 AND fare_amount = 10 AND total_amount = 12"
  $lossRel = "(SELECT * FROM $table WHERE NOT ($key))"
  $dupRel = "(SELECT * FROM $table UNION ALL SELECT * FROM $table WHERE pickup_location_id = '264')"
  $outDir = Join-Path $root 'sql/_rendered/inject'
  New-Item -ItemType Directory -Force -Path $outDir | Out-Null
  $bad = 0
  foreach ($case in @(@{ name = 'loss'; rel = $lossRel }, @{ name = 'duplicate'; rel = $dupRel })) {
    $body = $raw.Replace($table, $case.rel).TrimEnd()
    if ($body.EndsWith(';')) { $body = $body.Substring(0, $body.Length - 1) }
    $path = Join-Path $outDir ("fixture_" + $case.name + ".sql")
    Set-Content -Path $path -Value ("SELECT COUNT(*) AS offending_rows FROM ($nl$body$nl)") -NoNewline
    $rows = Invoke-Executed @('run', $path) 1 ("fixture_" + $case.name + ".sql") $path
    $val = ($rows | Select-Object -Skip 1 | Where-Object { "$_" -ne '' } | Select-Object -First 1)
    if ([int64]("$val".Trim()) -gt 0) { Write-Host "inject fixture-$($case.name) -> $("$val".Trim()) offending row(s): caught" -ForegroundColor Yellow }
    else { Write-Host "inject fixture-$($case.name) -> still zero: the assertion cannot fail" -ForegroundColor Red; $bad++ }
  }
  if ($bad -eq 0) { Write-Host 'fixture conservation fails on a lost row and on a repeated row'; exit 1 }
  exit 2
}

if ($Inject -eq 'dup-body') {
  # Two files, identical bytes, different paths. A hash alone accepts both against one job id; the
  # path in the marker is what separates them.
  $dir = Join-Path $root 'sql/_rendered/inject'
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  $a = Join-Path $dir 'same_a.sql'
  $b = Join-Path $dir 'same_b.sql'
  Set-Content -Path $a -Value 'SELECT 1 AS n' -NoNewline
  Set-Content -Path $b -Value 'SELECT 1 AS n' -NoNewline
  $ea = @{ name = 'same_a.sql'; label = (Get-RelLabel $a); hash = (Get-SqlHash $a); cap = [int64]1GB }
  $eb = @{ name = 'same_b.sql'; label = (Get-RelLabel $b); hash = (Get-SqlHash $b); cap = [int64]1GB }
  if ($ea.hash -ne $eb.hash) { Write-Host 'inject dup-body -> the bodies are not identical' -ForegroundColor Red; exit 2 }
  $clock = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
  Invoke-Executed @('run', $a) 1 $ea.name $a | Out-Null
  Invoke-Executed @('run', $b) 1 $eb.name $b | Out-Null
  $rows = @(Import-Csv $logPath | Select-Object -Skip $script:logSeen)
  $norm = { param($r) (("$($r.file)" -replace '\\', '/') -replace '^\./', '') }
  $rowA = @($rows | Where-Object { (& $norm $_) -eq $ea.label })[-1]
  $rowB = @($rows | Where-Object { (& $norm $_) -eq $eb.label })[-1]
  $resolve = { param($id) Get-JobJson $id }
  Write-Host "inject dup-body honest pair -> $(@(Test-Provenance $ea @($rowA) 1 $clock $resolve).Count + @(Test-Provenance $eb @($rowB) 1 $clock $resolve).Count) failure(s)"
  $forgedB = [pscustomobject]@{ file = $eb.label; job_id = $rowA.job_id; sha256 = $eb.hash }
  $errs = @(Test-Provenance $eb @($forgedB) 1 $clock $resolve)
  if ($errs.Count -eq 1 -and "$($errs[0])" -like '*ran*') { Write-Host "inject dup-body B on A's job -> refused: $($errs[0])" -ForegroundColor Yellow; exit 1 }
  Write-Host "inject dup-body B on A's job -> NOT caught: $($errs -join ' | ')" -ForegroundColor Red
  exit 2
}

if ($Inject -eq 'marker-data') {
  # A marker-shaped string inside SQL data must prove nothing. Only the first line counts: the
  # wrapper writes the real marker there, so a decoy in the body cannot claim another file.
  $dir = Join-Path $root 'sql/_rendered/inject'
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  $a = Join-Path $dir 'data_a.sql'
  $b = Join-Path $dir 'data_b.sql'
  Set-Content -Path $a -Value 'SELECT 1 AS n' -NoNewline
  $ea = @{ name = 'data_a.sql'; label = (Get-RelLabel $a); hash = (Get-SqlHash $a); cap = [int64]1GB }
  $decoy = "-- fleetiq-file:$($ea.label) sha256:$($ea.hash)"
  Set-Content -Path $b -Value ("SELECT '$decoy' AS decoy") -NoNewline
  $eb = @{ name = 'data_b.sql'; label = (Get-RelLabel $b); hash = (Get-SqlHash $b); cap = [int64]1GB }
  $clock = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
  Invoke-Executed @('run', $b) 1 $eb.name $b | Out-Null
  $rows = @(Import-Csv $logPath | Select-Object -Skip $script:logSeen)
  $norm = { param($r) (("$($r.file)" -replace '\\', '/') -replace '^\./', '') }
  $rowB = @($rows | Where-Object { (& $norm $_) -eq $eb.label })[-1]
  $resolve = { param($id) Get-JobJson $id }
  $honestB = @(Test-Provenance $eb @($rowB) 1 $clock $resolve)
  $jobB = Get-JobJson $rowB.job_id
  $qB = "$($jobB.configuration.query.query)"
  Write-Host "inject marker-data honest B -> $($honestB.Count) failure(s); decoy text in stored SQL: $($qB.Contains($decoy))"
  # The attack: A claims B's job. A's marker text sits inside B's returned SQL, on the second line.
  $forgedA = [pscustomobject]@{ file = $ea.label; job_id = $rowB.job_id; sha256 = $ea.hash }
  $errs = @(Test-Provenance $ea @($forgedA) 1 $clock $resolve)
  if ($errs.Count -eq 1 -and "$($errs[0])" -like '*ran*') { Write-Host "inject marker-data A on B's job -> refused: $($errs[0])" -ForegroundColor Yellow; exit 1 }
  Write-Host "inject marker-data A on B's job -> NOT caught: $($errs -join ' | ')" -ForegroundColor Red
  exit 2
}

if ($Inject -eq 'missing-cap') {
  # A job response with a valid marker, a valid body and no maximumBytesBilled. No job is created:
  # the control is the cap check, and it must refuse on a synthetic response alone.
  $body = 'SELECT 1 AS n'
  $hash = Get-TextHash $body
  $label = 'sql/_rendered/inject/no_cap.sql'
  $query = "-- fleetiq-file:$label sha256:$hash" + $nl + $body
  $json = [pscustomobject]@{
    configuration = [pscustomobject]@{ query = [pscustomobject]@{ query = $query } }
    statistics    = [pscustomobject]@{ creationTime = "$([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds())" }
  } | ConvertTo-Json -Depth 6 -Compress
  $exec = @{ name = 'no_cap.sql'; label = $label; hash = $hash; cap = [int64]1GB }
  $row = [pscustomobject]@{ file = $label; job_id = 'fleetiq_synthetic_nocap'; sha256 = $hash }
  $errs = @(Test-Provenance $exec @($row) 1 0 { param($id) return ($json | ConvertFrom-Json) })
  if ($errs.Count -eq 1 -and "$($errs[0])" -like '*no cap*') {
    Write-Host "inject missing-cap -> refused: $($errs[0])" -ForegroundColor Yellow
    Write-Host '  payload calls 0: the response was synthetic, no job was submitted.'
    exit 1
  }
  Write-Host "inject missing-cap -> NOT caught: $($errs -join ' | ')" -ForegroundColor Red
  exit 2
}

if ($Inject -eq 'gold-drop-zone') {
  # A real gold.zone_daily copy with exactly one key removed - (2021-03-02, '132') - so the two
  # reconciliations that consume zone_daily must see it. The copy must be proved one row short, both
  # assertions must return rows, and the copy is dropped on every path: a left-over ~32 MB table
  # would be an unaccounted bill.
  $f = Join-Path $root 'sql/tests/inject/inject_gold_drop_zone.sql'
  $tmp = "$bt$project.bench.tmp_zone_daily$bt"
  $blocked = ''
  $bad = 0
  $leftBehind = $false
  $unproven = $false
  try {
    Invoke-Executed @('run', $f) 1 'inject_gold_drop_zone.sql' $f | Out-Null
    if ($LASTEXITCODE -ne 0) { $blocked = 'the copy was not built' }
    else {
      # One row short or the mutation is a claim, not a fact. 402,813 - 1 = 402,812.
      $countSql = "SELECT CAST(COUNT(*) AS STRING) FROM $tmp"
      $copyCount = "$((Invoke-Capped @('q', $countSql) 1 | Select-Object -Skip 1 | Where-Object { "$_" -ne '' } | Select-Object -First 1))".Trim()
      Write-Host "inject gold-drop-zone -> copy rows $copyCount (402,813 minus one key, expected 402812)"
      if ($copyCount -ne '402812') {
        $blocked = "the copy holds $copyCount rows, not 402812 — the mutation did not do what it claims"
      }
      if (-not $blocked) {
        # Both assertions are the real reconciliations, run against the copy instead of the mart:
        # a per-date two-way join against exec_daily, and a per-zone join against zone_hour_profile.
        $sqlA = @(
          'WITH d AS ('
          '  SELECT service_date, SUM(trips) AS trips, SUM(gross_fare) AS gross_fare'
          "  FROM $tmp"
          "  WHERE service_date = DATE '2021-03-02'"
          '  GROUP BY service_date'
          '),'
          'e AS ('
          '  SELECT service_date, trips, gross_fare'
          "  FROM $bt$project.gold.exec_daily$bt"
          "  WHERE service_date = DATE '2021-03-02'"
          ')'
          'SELECT'
          "  CASE WHEN e.service_date IS NULL THEN 'date_missing_from_exec'"
          "       WHEN d.service_date IS NULL THEN 'date_missing_from_copy'"
          "       ELSE 'value_differs' END AS problem,"
          '  COALESCE(d.service_date, e.service_date) AS service_date,'
          '  d.trips AS copy_trips,'
          '  e.trips AS exec_trips,'
          '  d.gross_fare AS copy_fare,'
          '  e.gross_fare AS exec_fare'
          'FROM d'
          'FULL OUTER JOIN e ON d.service_date = e.service_date'
          'WHERE e.service_date IS NULL OR d.service_date IS NULL'
          '   OR d.trips != e.trips OR d.gross_fare != e.gross_fare'
        ) -join $nl
        $sqlB = @(
          'WITH d AS ('
          '  SELECT zone_id, SUM(trips) AS trips'
          "  FROM $tmp"
          "  WHERE zone_id = '132'"
          '  GROUP BY zone_id'
          '),'
          'h AS ('
          '  SELECT zone_id, SUM(trips) AS trips'
          "  FROM $bt$project.gold.zone_hour_profile$bt"
          "  WHERE zone_id = '132'"
          '  GROUP BY zone_id'
          ')'
          'SELECT'
          "  CASE WHEN h.zone_id IS NULL THEN 'zone_missing_from_hour'"
          "       WHEN d.zone_id IS NULL THEN 'zone_missing_from_copy'"
          "       ELSE 'value_differs' END AS problem,"
          '  COALESCE(d.zone_id, h.zone_id) AS zone_id,'
          '  d.trips AS copy_trips,'
          '  h.trips AS hour_trips'
          'FROM d'
          'FULL OUTER JOIN h ON d.zone_id = h.zone_id'
          'WHERE h.zone_id IS NULL OR d.zone_id IS NULL OR d.trips != h.trips'
        ) -join $nl
        foreach ($a in @(
            @{ name = 'a per-date vs exec_daily (2021-03-02)'; sql = $sqlA },
            @{ name = 'b per-zone vs zone_hour_profile (''132'')'; sql = $sqlB })) {
          $out = @(Invoke-Capped @('q', $a.sql) 1)
          $code = $LASTEXITCODE
          $rows = @($out | Select-Object -Skip 1 | Where-Object { "$_" -ne '' })
          if ($code -ne 0) {
            Write-Host "inject gold-drop-zone assertion $($a.name) -> ERROR, the query exited $code" -ForegroundColor Red
            $bad++
          } elseif ($rows.Count -eq 0) {
            Write-Host "inject gold-drop-zone assertion $($a.name) -> did not go red: no rows" -ForegroundColor Red
            $bad++
          } else {
            Write-Host "inject gold-drop-zone assertion $($a.name) -> $($rows.Count) row(s), went red:" -ForegroundColor Yellow
            $rows | ForEach-Object { Write-Host "  $_" }
          }
        }
      }
    }
  } finally {
    # Runs on the success path and every refusal above: nothing may outlive this block.
    Invoke-Capped @('q', "DROP TABLE IF EXISTS $tmp") 1 | Out-Null
    # Prove absence with a metadata probe, not by parsing command output: a query over
    # INFORMATION_SCHEMA.TABLES is authoritative for `bench`, and it must also count two
    # known bench tables (`classification`, `rule_fixture`) as witnesses — a bare 0 cannot
    # tell a dropped table from a view that cannot see the dataset at all. Zero scratch with
    # both witnesses present settles it; any other answer or any error fails closed. `bq show`
    # is a second witness: the two must agree, or the run refuses.
    $probeSql = "SELECT FORMAT('scratch=%d witnesses=%d', COUNTIF(table_name = 'tmp_zone_daily'), COUNTIF(table_name IN ('classification', 'rule_fixture'))) FROM $bt$project.bench.INFORMATION_SCHEMA.TABLES$bt"
    $probeOut = @(Invoke-Capped @('q', $probeSql) 1)
    $probeCode = $LASTEXITCODE
    $probeRows = @($probeOut | Select-Object -Skip 1 | Where-Object { "$_" -ne '' })
    $probeText = "$($probeRows -join '')".Trim()
    $probeCount = [int64]-1
    $witnessCount = [int64]-1
    if ($probeCode -eq 0 -and $probeRows.Count -eq 1 -and $probeText -match '^scratch=(\d+) witnesses=(\d+)$') {
      $probeCount = [int64]$Matches[1]
      $witnessCount = [int64]$Matches[2]
    }
    $showOut = & bq show --format=json "--project_id=$project" bench.tmp_zone_daily 2>&1
    $showCode = $LASTEXITCODE
    $showText = "$($showOut -join ' ')"
    if ($probeCount -lt 0) {
      $unproven = $true
      Write-Host "inject gold-drop-zone -> cannot prove the copy is gone: the metadata probe failed (exit $probeCode, output '$probeText'); bq show exited $showCode with $showText" -ForegroundColor Red
    } elseif ($probeCount -gt 0) {
      $leftBehind = $true
      Write-Host "inject gold-drop-zone -> the copy outlived the DROP: the metadata probe counts $probeCount row(s) for tmp_zone_daily" -ForegroundColor Red
    } elseif ($showCode -eq 0) {
      $leftBehind = $true
      Write-Host "inject gold-drop-zone -> the copy outlived the DROP: bq show still returns it, so the probe and the command disagree" -ForegroundColor Red
    } elseif ($witnessCount -ne 2) {
      $unproven = $true
      Write-Host "inject gold-drop-zone -> cannot prove the copy is gone: the metadata probe saw $witnessCount of 2 witness tables, so the view is not answering for bench; bq show exited $showCode" -ForegroundColor Red
    } else {
      Write-Host "inject gold-drop-zone -> copy dropped: the metadata probe returned '$probeText' and bq show exited $showCode" -ForegroundColor Yellow
    }
  }
  if ($leftBehind) { Write-Host 'the copy outlived the drop: storage is not cleaned up' -ForegroundColor Red; exit 2 }
  if ($unproven) { Write-Host 'cleanup is unproven: absence was not settled by the metadata count' -ForegroundColor Red; exit 2 }
  if ($blocked) { Write-Host "inject gold-drop-zone -> refused: $blocked" -ForegroundColor Red; exit 2 }
  if ($bad -gt 0) { Write-Host 'the mutation stayed invisible: this injection cannot fail the gate' -ForegroundColor Red; exit 2 }
  Write-Host 'one key removed, both reconciles went red, the copy count proved the mutation and the copy is gone' -ForegroundColor Yellow
  exit 1
}

# ===================== discovery: set equality, both directions ==============================
$manifest = Import-PowerShellDataFile (Join-Path $root 'evals/manifest.psd1')
$declared = @($manifest.tests)
$manifestEvals = @($manifest.evals)
$spec = Import-PowerShellDataFile $CasesPath
$cases = @($spec.cases)
$problems = @()

if ($declared.Count -eq 0) { $problems += 'the manifest declares no tests; a gate with no tests proves nothing' }
if ($manifestEvals.Count -eq 0) { $problems += 'the manifest declares no evals' }
if ($cases.Count -eq 0) { $problems += 'the case list is empty' }
if ($cases.Count -ne [int]$spec.count) { $problems += "loaded $($cases.Count) of $($spec.count) declared cases" }

$onDisk = @(Get-ChildItem $TestRoot -Filter 'test_*.sql' -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object { $_.Name })
if ($onDisk.Count -eq 0) { $problems += "discovery returned no test files under $TestRoot" }
$missing = @($declared | Where-Object { $onDisk -notcontains $_ })
$extra = @($onDisk | Where-Object { $declared -notcontains $_ })
if ($missing.Count -gt 0) { $problems += "$($missing.Count) declared test(s) not on disk: $($missing -join ', ')" }
if ($extra.Count -gt 0) { $problems += "$($extra.Count) test file(s) on disk but not in the manifest: $($extra -join ', ')" }
$emptyFiles = @($declared | Where-Object { (Test-Path (Join-Path $TestRoot $_)) -and "$((Get-Content (Join-Path $TestRoot $_) -Raw))".Trim().Length -eq 0 })
if ($emptyFiles.Count -gt 0) { $problems += "$($emptyFiles.Count) declared test(s) empty: $($emptyFiles -join ', ')" }

$caseFiles = @($cases | ForEach-Object { "$($_.file)" })
$dupCases = @($caseFiles | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
if ($dupCases.Count -gt 0) { $problems += "the case list repeats file(s): $($dupCases -join ', ')" }
$thinCases = @($cases | Where-Object { "$($_.name)".Trim() -eq '' -or "$($_.file)".Trim() -eq '' -or "$($_.expected)".Trim() -eq '' })
if ($thinCases.Count -gt 0) { $problems += "$($thinCases.Count) case(s) missing a name, file or expected value" }

$evalDir = Join-Path $root 'sql/evals'
$evalOnDisk = @(Get-ChildItem $evalDir -Filter '*.sql' -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object { $_.Name })
if ($evalOnDisk.Count -eq 0) { $problems += "discovery returned no eval files under $evalDir" }
$caseNotManifest = @($caseFiles | Where-Object { $manifestEvals -notcontains $_ })
$manifestNotCase = @($manifestEvals | Where-Object { $caseFiles -notcontains $_ })
if ($caseNotManifest.Count -gt 0) { $problems += "case file(s) absent from the manifest: $($caseNotManifest -join ', ')" }
if ($manifestNotCase.Count -gt 0) { $problems += "manifest eval(s) with no case: $($manifestNotCase -join ', ')" }
$caseNotDisk = @($caseFiles | Where-Object { $evalOnDisk -notcontains $_ })
$diskNotCase = @($evalOnDisk | Where-Object { $caseFiles -notcontains $_ })
if ($caseNotDisk.Count -gt 0) { $problems += "case file(s) missing from disk: $($caseNotDisk -join ', ')" }
if ($diskNotCase.Count -gt 0) { $problems += "eval file(s) on disk with no case: $($diskNotCase -join ', ')" }

if ($problems.Count -gt 0) {
  Write-Host "gate FAIL — discovery does not match what is declared ($($problems.Count) problem(s)):" -ForegroundColor Red
  $problems | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
  exit 1
}
Write-Host "discovery OK — $($declared.Count) tests set-equal both ways, $($cases.Count) evals set-equal across case list, manifest and directory"

# ===================== tests ================================================================
# Each test runs wrapped as `SELECT COUNT(*) FROM ( ... )`, so the result is always one row. A test
# that returns no row, or a count that is not 0, fails; on a non-zero count the raw test is re-run.
$passed = 0
# A test's cap follows what it scans. test_gold_oracle is the one test that reads silver again
# (18,344 MiB measured on 2026-11-26, 19,235,078,144 bytes required by the planner on 2026-12-02), so
# it runs at the plan's 25 GiB. Every other test reads a gold table and stays at 2 GiB.
$testCaps = @{ 'test_gold_oracle.sql' = 25 }
foreach ($name in $declared) {
  $f = Join-Path $TestRoot $name
  $body = (Get-Content $f -Raw).TrimEnd()
  if ($body.EndsWith(';')) { $body = $body.Substring(0, $body.Length - 1) }
  $wrappedPath = Join-Path $root "sql/_rendered/tests/$name"
  New-Item -ItemType Directory -Force -Path (Split-Path $wrappedPath) | Out-Null
  Set-Content -Path $wrappedPath -Value ("SELECT COUNT(*) AS offending_rows FROM ($nl$body$nl)") -NoNewline

  $cap = if ($testCaps.ContainsKey($name)) { $testCaps[$name] } else { 2 }
  $rows = Invoke-Executed @('run', $wrappedPath) $cap $name $wrappedPath
  $short = [IO.Path]::GetFileNameWithoutExtension($name)
  if ($LASTEXITCODE -ne 0) { Write-Host "test $short ERROR" -ForegroundColor Red; $fail++; continue }
  $val = ($rows | Select-Object -Skip 1 | Where-Object { "$_" -ne '' } | Select-Object -First 1)
  if ("$val".Trim() -eq '') { Write-Host "test $short FAIL — produced no rows" -ForegroundColor Red; $fail++; continue }
  if ([int64]$val.Trim() -ne 0) {
    Write-Host "test $short FAIL — $($val.Trim()) offending row(s)" -ForegroundColor Red
    $raw = Invoke-Capped @('run', $f) $cap
    $raw | Select-Object -Skip 1 | Where-Object { "$_" -ne '' } | Select-Object -First 3 | ForEach-Object { Write-Host "  $_" }
    $fail++
  } else { Write-Host "test $short OK"; $passed++ }
}

# ===================== evals ================================================================
$evalPass = 0
foreach ($c in $cases) {
  $p = Join-Path $root "sql/evals/$($c.file)"
  $out = Invoke-Executed @('run', $p) 2 $c.file $p
  if ($LASTEXITCODE -ne 0) { Write-Host "eval $($c.name) ERROR" -ForegroundColor Red; $fail++; continue }
  $val = ($out | Select-Object -Skip 1 | Where-Object { "$_" -ne '' } | Select-Object -First 1)
  if ("$val".Trim() -eq '') { Write-Host "eval $($c.name) FAIL — returned no row" -ForegroundColor Red; $fail++ }
  elseif ("$val".Trim() -eq "$($c.expected)") { Write-Host "eval $($c.name) OK"; $evalPass++ }
  else { Write-Host "eval $($c.name) FAIL — got '$val', expected '$($c.expected)'" -ForegroundColor Red; $fail++ }
}

# ===================== recompute ============================================================
if ($Recompute) {
  Write-Host 'recompute: one live pass over silver.yellow_trips_classified' -ForegroundColor Cyan
  $rp = Join-Path $root 'sql/tests/recompute_foundation.sql'
  $out = Invoke-Executed @('run', $rp) 30 'recompute_foundation.sql' $rp -NoCache
  if ($LASTEXITCODE -ne 0) { Write-Host 'recompute FAIL — live pass errored' -ForegroundColor Red; $fail++ }
  else {
    $head = "$($out | Select-Object -First 1)".Split(',')
    $line = "$($out | Select-Object -Skip 1 | Where-Object { "$_" -ne '' } | Select-Object -First 1)".Split(',')
    $live = @{}
    for ($i = 0; $i -lt $head.Count; $i++) { $live[$head[$i].Trim()] = $line[$i].Trim() }

    $fact = Invoke-Capped @('q', "SELECT CAST(silver_rows AS STRING) FROM $bt$project.gold.build_facts$bt") 1
    $frozenSilver = "$($fact | Select-Object -Skip 1 | Where-Object { "$_" -ne '' } | Select-Object -First 1)".Trim()
    if ($live['silver_rows'] -eq $frozenSilver) { Write-Host "recompute silver_rows $($live['silver_rows']) OK" }
    else { Write-Host "recompute silver_rows FAIL — live $($live['silver_rows']) vs frozen $frozenSilver" -ForegroundColor Red; $fail++ }

    $sumPath = Join-Path $root 'sql/silver/silver_reject_counts_print.sql'
    $sum = Invoke-Executed @('run', $sumPath) 1 'silver_reject_counts_print.sql' $sumPath
    $frozen = @{}
    foreach ($r in ($sum | Select-Object -Skip 1 | Where-Object { "$_" -ne '' })) {
      $parts = "$r".Split(',')
      $frozen[$parts[0].Trim()] = $parts[1].Trim()
    }
    foreach ($rule in $frozen.Keys) {
      if ($live[$rule] -eq $frozen[$rule]) { Write-Host "recompute counter $rule $($live[$rule]) OK" }
      else { Write-Host "recompute counter $rule FAIL — live $($live[$rule]) vs frozen $($frozen[$rule])" -ForegroundColor Red; $fail++ }
    }

    $sqlRejects = "SELECT CAST(SUM(rows_rejected) AS STRING) FROM $bt$project.gold.reject_summary$bt"
    $sumRejects = (Invoke-Capped @('q', $sqlRejects) 1 | Select-Object -Skip 1 | Where-Object { "$_" -ne '' } | Select-Object -First 1)
    $sqlBronzeRows = "SELECT CAST(bronze_rows AS STRING) FROM $bt$project.gold.build_facts$bt"
    $bronzeRows = (Invoke-Capped @('q', $sqlBronzeRows) 1 | Select-Object -Skip 1 | Where-Object { "$_" -ne '' } | Select-Object -First 1)
    $identity = [int64]$live['silver_rows'] + [int64]$sumRejects
    if ($identity -eq [int64]$bronzeRows) { Write-Host "recompute identity bronze = silver + rejects $identity OK" }
    else { Write-Host "recompute identity FAIL — $identity vs bronze $bronzeRows" -ForegroundColor Red; $fail++ }
  }
}

# ===================== provenance: did the job run this file, this run? ======================
if (-not (Test-Path $logPath)) { Write-Host 'provenance FAIL — no run log' -ForegroundColor Red; $fail++ }
else {
  $newRows = @(Import-Csv $logPath | Select-Object -Skip $script:logSeen)
  $expect = @{}
  foreach ($e in $script:executions) { if ($expect.ContainsKey($e.label)) { $expect[$e.label]++ } else { $expect[$e.label] = 1 } }
  $bad = @()
  foreach ($key in $expect.Keys) {
    $exec = @($script:executions | Where-Object { $_.label -eq $key })[-1]
    $errs = @(Test-Provenance $exec $newRows $expect[$key] $gateStartMs { param($id) Get-JobJson $id })
    foreach ($e in $errs) { $bad += "$key`: $e" }
  }
  if ($bad.Count -gt 0) {
    Write-Host "provenance FAIL — $($bad.Count) problem(s):" -ForegroundColor Red
    $bad | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
    $fail++
  } else {
    Write-Host "provenance OK — $($script:executions.Count) executions, each proved by path, body hash, marker, clock and cap"
  }
}

Write-Host ''
Write-Host 'stack digest at gate end - the gating stack and SQL tree are hashed again and compared:'
$stackEnd = Get-StackSnapshot
Show-StackSnapshot 'end' $stackEnd
if ($stackEnd.text -ne $stackStart.text) {
  $fail++
  Write-Host 'stack FAIL — a gating script or SQL file changed while the gate ran:' -ForegroundColor Red
  $before = @{}
  foreach ($l in $stackStart.lines) { $before[$l.Split(' ')[0]] = $l }
  foreach ($l in $stackEnd.lines) {
    $k = $l.Split(' ')[0]
    if (-not $before.ContainsKey($k)) { Write-Host "  added or changed: $k" -ForegroundColor Red }
    elseif ($before[$k] -ne $l) { Write-Host "  changed: $k" -ForegroundColor Red }
  }
  foreach ($k in $before.Keys) { if (-not ($stackEnd.lines | Where-Object { $_.Split(' ')[0] -eq $k })) { Write-Host "  removed: $k" -ForegroundColor Red } }
} else {
  Write-Host ("stack OK — {0} script(s) and {1} SQL file(s) unchanged from start to end" -f $stackEnd.map.Count, $stackEnd.sql.Count)
}

$testsOk = ($fail -eq 0 -and $declared.Count -gt 0 -and $passed -eq $declared.Count)
$evalsOk = ($evalPass -eq [int]$spec.count -and [int]$spec.count -gt 0)
if ($testsOk -and $evalsOk) {
  Write-Host "tests $passed/$($declared.Count) evals $evalPass/$($spec.count) - PASS"
  exit 0
}
Write-Host "tests $passed/$($declared.Count) evals $evalPass/$($spec.count) - FAIL ($fail)" -ForegroundColor Red
exit 1
