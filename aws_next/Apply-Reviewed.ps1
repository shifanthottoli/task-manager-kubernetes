param([string]$Terraform = 'terraform')
$ErrorActionPreference = 'Stop'
if (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'NO-AWS-SPEND')) {
    throw 'AWS deployment is disabled by the user free-only requirement. No resources will be created.'
}
$plan = Join-Path $PSScriptRoot 'review.tfplan'
$fingerprint = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'review-fingerprint.json') | ConvertFrom-Json
if ((Get-FileHash -LiteralPath $plan).Hash -ne $fingerprint.planSha256) { throw 'Reviewed plan fingerprint changed; generate and review a new plan' }
$config = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'review.auto.tfvars.json') | ConvertFrom-Json
$account = (aws sts get-caller-identity --query Account --output text).Trim()
if ($LASTEXITCODE -ne 0 -or $account -ne $config.expected_account_id) { throw 'Wrong AWS account' }
$publicIp = (Invoke-RestMethod -Uri 'https://checkip.amazonaws.com').Trim()
if ("$publicIp/32" -ne $config.admin_cidr) { throw 'Administrator IP changed; regenerate and review the restricted endpoint plan' }
& $Terraform @("-chdir=$PSScriptRoot",'apply','-input=false','-no-color','review.tfplan')
if ($LASTEXITCODE -ne 0) { throw 'AWS infrastructure apply failed; inspect before any retry' }
& (Join-Path $PSScriptRoot 'Deploy-App.ps1') -Terraform $Terraform
