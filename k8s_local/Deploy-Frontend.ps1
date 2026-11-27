param([Alias('Profile')][string]$MinikubeProfile = 'minikube')
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$frontend = Join-Path $repo 'app/frontend'
$backend = Join-Path $repo 'app/backend'
$image = 'project2-frontend:static-v2'
$backendImage = 'project2-backend:stable-v2'
$drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($repo))
if ($drive.AvailableFreeSpace -lt 5GB) {
    throw 'Insufficient host disk space. Free at least 10 GB before retrying; deployment requires at least 5 GB free.'
}
function Invoke-Checked {
    param([string]$Program, [string[]]$Arguments)
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Program failed (exit $LASTEXITCODE)" }
}

# Build outside the Kubernetes node. Do not restart/delete Minikube or MongoDB.
Invoke-Checked kubectl @('--context', $MinikubeProfile, '--request-timeout=15s', 'get', '--raw=/readyz')
Invoke-Checked kubectl @('--context', $MinikubeProfile, '-n', 'kube-system', 'rollout', 'status', 'deployment/coredns', '--timeout=60s')
Invoke-Checked docker @('build', '-f', (Join-Path $frontend 'Dockerfile.local'), '-t', $image, $frontend)
# Validate entrypoint execution and Nginx configuration before importing.
Invoke-Checked docker @('run', '--rm', '--add-host=api:127.0.0.1', $image, 'nginx', '-t')
Invoke-Checked docker @('build', '-f', (Join-Path $backend 'Dockerfile.local'), '-t', $backendImage, $backend)
foreach ($imageToLoad in @($image, $backendImage)) {
if (Get-Command minikube -ErrorAction SilentlyContinue) {
    Invoke-Checked minikube @('-p', $MinikubeProfile, 'image', 'load', $imageToLoad)
} else {
    # Existing Docker-driver profile using containerd; does not need minikube.exe.
    $archive = Join-Path ([IO.Path]::GetTempPath()) ('project2-frontend-' + [guid]::NewGuid() + '.tar')
    # /tmp is a tmpfs in the node; use /var/tmp for docker cp visibility.
    $remote = '/var/tmp/' + [IO.Path]::GetFileName($archive)
    try {
        Invoke-Checked docker @('image', 'save', '-o', $archive, $imageToLoad)
        Invoke-Checked docker @('cp', $archive, "${MinikubeProfile}:$remote")
        Invoke-Checked docker @('exec', $MinikubeProfile, 'ctr', '-n', 'k8s.io', 'images', 'import', $remote)
    } finally {
        # Only remove this script's unique temporary image archives.
        if (Test-Path -LiteralPath $archive) { Remove-Item -LiteralPath $archive }
        & docker exec $MinikubeProfile rm -f $remote
    }
}
}

# Apply local application manifests, including tolerant API health probes.
# MongoDB deployment/PVC are prerequisites and are never applied here.
foreach ($manifest in @('backend-service.yaml', 'backend-deployment.yaml', 'frontend-service.yaml', 'frontend-deployment.yaml')) {
    Invoke-Checked kubectl @('--context', $MinikubeProfile, '--request-timeout=30s', 'apply', '-f', (Join-Path $PSScriptRoot $manifest))
}
Invoke-Checked kubectl @('--context', $MinikubeProfile, '-n', 'workshop', 'rollout', 'restart', 'deployment/api')
Invoke-Checked kubectl @('--context', $MinikubeProfile, '-n', 'workshop', 'rollout', 'status', 'deployment/api', '--timeout=120s')
# Reload the locally imported tag on subsequent builds as well.
Invoke-Checked kubectl @('--context', $MinikubeProfile, '-n', 'workshop', 'rollout', 'restart', 'deployment/frontend')
Invoke-Checked kubectl @('--context', $MinikubeProfile, '-n', 'workshop', 'rollout', 'status', 'deployment/frontend', '--timeout=120s')
Write-Host 'Ready. Run: kubectl --context=minikube -n workshop port-forward service/frontend 3000:3000'
Write-Host 'Open http://127.0.0.1:3000 (API is proxied through the same port).'
