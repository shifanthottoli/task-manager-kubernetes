param([string]$MinikubeProfile = 'minikube')
$ErrorActionPreference = 'Stop'
function Checked {
    param([string]$Program, [string[]]$Arguments)
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Program failed (exit $LASTEXITCODE)" }
}
$profiles = minikube profile list -o json | ConvertFrom-Json
if (-not ($profiles.valid | Where-Object Name -eq $MinikubeProfile)) {
    throw 'The existing profile is missing. This script will not recreate or delete a cluster.'
}
Checked docker @('info','--format','{{.ServerVersion}}')
Checked minikube @('start','-p',$MinikubeProfile)
$cpus = [int](docker info --format '{{.NCPU}}')
if ($cpus -ge 4) { Checked docker @('update','--cpus=4',$MinikubeProfile) }
foreach ($resource in @('deployment/coredns','daemonset/kube-proxy')) {
    Checked kubectl @('--context',$MinikubeProfile,'-n','kube-system','rollout','status',$resource,'--timeout=180s')
}
Checked kubectl @('--context',$MinikubeProfile,'-n','kube-system','wait','--for=condition=Ready','pod/storage-provisioner','--timeout=180s')
foreach ($resource in @('deployment/mongodb','deployment/api','deployment/frontend')) {
    Checked kubectl @('--context',$MinikubeProfile,'-n','workshop','rollout','status',$resource,'--timeout=180s')
}
Write-Host 'Existing cluster is ready. No cluster, PVC or data was deleted.'
Write-Host 'Run: kubectl --context=minikube -n workshop port-forward service/frontend 3000:3000'
