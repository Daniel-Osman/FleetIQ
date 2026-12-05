#requires -Version 7
<#
  setup.ps1 — project, billing link, APIs, budget alert, datasets.
  Idempotent. Prints every command and the readback that proves it.
  Order matters: no FleetIQ job runs before the budget readback exists.
#>
[CmdletBinding()]
param(
  [ValidateSet('project','dataset','all')][string]$Phase = 'project',
  [string]$ProjectId = 'fleetiq-analytics-2026',
  [string]$BillingAccount = '<billing-account-id>',
  [string]$Location = 'US',
  [string]$BudgetName = 'fleetiq-guard'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

function Step([string]$text) { Write-Host "`n== $text" -ForegroundColor Cyan }
function Fail([string]$text) { Write-Host "FAILED: $text" -ForegroundColor Red; exit 1 }
function Invoke-Gcloud([string[]]$cliArgs) {
  Write-Host "> gcloud $($cliArgs -join ' ')" -ForegroundColor DarkGray
  $out = & gcloud @cliArgs 2>&1
  $code = $LASTEXITCODE
  $out | ForEach-Object { Write-Host "  $_" }
  return $code
}

if ($Phase -in @('project','all')) {

  Step 'identity'
  & gcloud config list --format='value(core.account)'

  Step "project $ProjectId"
  $desc = & gcloud projects describe $ProjectId --format=json 2>$null
  if ($LASTEXITCODE -ne 0) {
    if ((Invoke-Gcloud @('projects','create',$ProjectId,'--name','FleetIQ Analytics')) -ne 0) { Fail 'project create' }
  } else { Write-Host '  project exists' }

  Step 'readback: lifecycleState'
  & gcloud projects describe $ProjectId --format='value(lifecycleState)'
  if ($LASTEXITCODE -ne 0) { Fail 'project describe' }

  Step 'readback: enabled services before enabling anything'
  & gcloud services list --enabled --project=$ProjectId --format='value(config.name)'

  Step 'link billing'
  & gcloud billing projects link $ProjectId --billing-account=$BillingAccount
  if ($LASTEXITCODE -ne 0) { Fail 'billing link' }

  Step 'readback: billingEnabled'
  & gcloud billing projects describe $ProjectId --format='value(billingEnabled)'
  if ($LASTEXITCODE -ne 0) { Fail 'billing describe' }
  if ((& gcloud billing projects describe $ProjectId --format='value(billingEnabled)') -ne 'True') { Fail 'billing not enabled' }

  Step 'enable bigquery.api (free; a job is what costs)'
  if ((Invoke-Gcloud @('services','enable','bigquery.googleapis.com',"--project=$ProjectId")) -ne 0) { Fail 'enable bigquery' }

  Step 'enable billingbudgets.api'
  if ((Invoke-Gcloud @('services','enable','billingbudgets.googleapis.com',"--project=$ProjectId")) -ne 0) { Fail 'enable billingbudgets' }

  Step 'budget: exists?'
  $budgets = & gcloud billing budgets list --billing-account=$BillingAccount --format='value(displayName)' 2>$null
  if ($budgets -contains $BudgetName) {
    Write-Host "  $BudgetName already exists"
  } else {
    Step 'create budget'
    if ((Invoke-Gcloud @(
      'billing','budgets','create',
      "--billing-account=$BillingAccount",
      "--display-name=$BudgetName",
      '--budget-amount=5USD',
      "--filter-projects=projects/$ProjectId",
      '--threshold-rule=percent=0.5',
      '--threshold-rule=percent=1.0',
      '--threshold-rule=percent=1.0,basis=forecasted-spend',
      '--calendar-period=month'
    )) -ne 0) { Fail 'budget create' }
  }

  Step 'readback: budget'
  & gcloud billing budgets list --billing-account=$BillingAccount --format=json |
    ConvertFrom-Json |
    Where-Object { $_.displayName -eq $BudgetName } |
    Select-Object displayName, @{n='amount';e={$_.amount.specifiedAmount.units}}, @{n='projects';e={$_.budgetFilter.projects -join ','}}, @{n='thresholds';e={($_.thresholdRules | ForEach-Object { "{0}:{1}" -f $_.thresholdPercent, $_.basis }) -join ' '}} |
    Format-List
}
if ($Phase -in @('dataset','all')) {
  Step 'datasets via the capped wrapper'
  & (Join-Path $PSScriptRoot 'bq.ps1') run (Join-Path $root 'sql/00_setup/datasets.sql') -MaxGiB 1
  if ($LASTEXITCODE -ne 0) { Fail 'dataset create' }

  Step 'readback: datasets'
  & bq ls "--project_id=$ProjectId" --format=json | ConvertFrom-Json | ForEach-Object { "{0}  {1}" -f $_.datasetReference.datasetId, $_.location }
}
