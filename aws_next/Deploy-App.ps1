param(
    [string]$Terraform = 'terraform',
    [string]$ReleaseTag = ('release-' + (Get-Date -Format 'yyyyMMddHHmmss'))
)
$ErrorActionPreference = 'Stop'
if (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'NO-AWS-SPEND')) {
    throw 'AWS deployment is disabled by the user free-only requirement.'
}
if ($ReleaseTag -notmatch '^[A-Za-z0-9][A-Za-z0-9_.-]{0,127}$') { throw 'Invalid image tag' }
function Checked {
    param([string]$Program, [string[]]$Arguments)
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Program failed (exit $LASTEXITCODE)" }
}
$repo = Split-Path $PSScriptRoot -Parent
$raw = & $Terraform "-chdir=$PSScriptRoot" output -json
if ($LASTEXITCODE -ne 0) { throw 'Apply the reviewed infrastructure plan before deploying the app' }
$outputs = $raw | ConvertFrom-Json
$region = $outputs.region.value
$cluster = $outputs.cluster_name.value
$repositories = $outputs.repositories.value
$config = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'review.auto.tfvars.json') | ConvertFrom-Json
$account = (aws sts get-caller-identity --query Account --output text).Trim()
if ($LASTEXITCODE -ne 0 -or $account -ne $config.expected_account_id) { throw 'AWS account does not match the reviewed plan' }
$registry = ($repositories.frontend -split '/')[0]
aws ecr get-login-password --region $region | docker login --username AWS --password-stdin $registry
if ($LASTEXITCODE -ne 0) { throw 'Private registry login failed' }
$digests = @{}
foreach ($component in @('backend','frontend')) {
    $context = Join-Path $repo "app/$component"
    $remote = "$($repositories.$component):$ReleaseTag"
    Checked docker @('build','--platform=linux/amd64','-f',(Join-Path $context 'Dockerfile.local'),'-t',$remote,$context)
    Checked docker @('push',$remote)
    $repositoryName = ($repositories.$component -split '/',2)[1]
    $digest = (aws ecr describe-images --region $region --repository-name $repositoryName --image-ids "imageTag=$ReleaseTag" --query 'imageDetails[0].imageDigest' --output text).Trim()
    if ($LASTEXITCODE -ne 0 -or $digest -notmatch '^sha256:[a-f0-9]{64}$') { throw 'Pushed image digest lookup failed' }
    $digests[$component] = "$($repositories.$component)@$digest"
}
$kubeconfig = Join-Path $PSScriptRoot 'kubeconfig'
Checked aws @('eks','update-kubeconfig','--name',$cluster,'--region',$region,'--alias','project2-aws','--kubeconfig',$kubeconfig)
Checked kubectl @('--kubeconfig',$kubeconfig,'create','namespace','workshop','--dry-run=client','-o','yaml')
# Create namespace using the prepared manifest; avoid changing local kubeconfig.
$namespace = @{apiVersion='v1';kind='Namespace';metadata=@{name='workshop'}} | ConvertTo-Json
$namespace | & kubectl --kubeconfig $kubeconfig apply -f -
if ($LASTEXITCODE -ne 0) { throw 'Namespace apply failed' }
$existing = & kubectl --kubeconfig $kubeconfig -n workshop get secret mongo-auth --ignore-not-found -o name
if ($LASTEXITCODE -ne 0) { throw 'Database secret check failed' }
if (-not $existing) {
    $password = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    $secret = @{apiVersion='v1';kind='Secret';metadata=@{name='mongo-auth';namespace='workshop'};type='Opaque';stringData=@{username='project2admin';password=$password}}
    $secret | ConvertTo-Json -Depth 6 | & kubectl --kubeconfig $kubeconfig apply -f -
    if ($LASTEXITCODE -ne 0) { throw 'Database credential creation failed' }
    $password = $null
    $secret = $null
}
$rendered = Join-Path $PSScriptRoot 'rendered'
New-Item -ItemType Directory -Path $rendered -Force | Out-Null
$yaml = (Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'app.yaml')).Replace('__BACKEND_IMAGE__',$digests.backend).Replace('__FRONTEND_IMAGE__',$digests.frontend)
$manifest = Join-Path $rendered 'app.yaml'
Set-Content -LiteralPath $manifest -Value $yaml
Checked kubectl @('--kubeconfig',$kubeconfig,'apply','-f',$manifest)
foreach ($resource in @('statefulset/mongodb','deployment/api','deployment/frontend')) {
    Checked kubectl @('--kubeconfig',$kubeconfig,'-n','workshop','rollout','status',$resource,'--timeout=600s')
}
Write-Host "Ready. Use: kubectl --kubeconfig `"$kubeconfig`" -n workshop port-forward service/frontend 3001:3000"
Write-Host 'The cloud database is separate; local data and PVCs were not migrated or deleted.'
