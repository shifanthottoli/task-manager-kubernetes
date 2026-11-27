param([switch]$WithAuth)
$ErrorActionPreference = 'Stop'
$suffix = [guid]::NewGuid().ToString('N').Substring(0,8)
$apiId = $null
$dbId = $null
try {
    $uri = 'mongodb://127.0.0.1:27017/retry_check'
    $apiArgs = @('run','-d','--rm','--name',"project2-recovery-api-$suffix",'-p','127.0.0.1:18080:8080')
    if ($WithAuth) {
        $password = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(24))
        $uri += '?authSource=admin'
        $apiArgs += @('-e','USE_DB_AUTH=true','-e','MONGO_USERNAME=project2test','-e',"MONGO_PASSWORD=$password")
    }
    $apiArgs += @('-e',"MONGO_CONN_STR=$uri",'project2-backend:stable-v2')
    $apiId = (docker @apiArgs).Trim()
    if ($LASTEXITCODE -ne 0) { throw 'Temporary API could not start' }
    $alive = $false
    foreach ($attempt in 1..30) {
        try {
            $live = Invoke-WebRequest -Uri 'http://127.0.0.1:18080/ok' -TimeoutSec 2 -SkipHttpErrorCheck
            if ($live.StatusCode -eq 200) { $alive = $true; break }
        } catch {}
        Start-Sleep -Seconds 1
    }
    if (-not $alive) { docker logs $apiId; throw 'Temporary API HTTP startup timed out' }
    $notReady = Invoke-WebRequest -Uri 'http://127.0.0.1:18080/readyz' -TimeoutSec 5 -SkipHttpErrorCheck
    if ($notReady.StatusCode -ne 503) { throw 'Unavailable database must produce readiness 503' }
    $retried = $false
    foreach ($attempt in 1..15) {
        $log = docker logs $apiId 2>&1 | Out-String
        if ($log -match 'retrying in 5 seconds') { $retried = $true; break }
        Start-Sleep -Seconds 1
    }
    if (-not $retried) { throw 'Initial connection retry was not observed' }
    # A separate disposable database shares only this test API's network.
    # Both database paths use tmpfs; no user or Kubernetes volume is mounted.
    $dbArgs = @('run','-d','--rm','--name',"project2-recovery-db-$suffix",'--network',"container:$apiId",'--tmpfs','/data/db:rw,size=256m','--tmpfs','/data/configdb:rw,size=16m')
    if ($WithAuth) { $dbArgs += @('-e','MONGO_INITDB_ROOT_USERNAME=project2test','-e',"MONGO_INITDB_ROOT_PASSWORD=$password") }
    $dbArgs += @('mongo:7','--bind_ip_all','--wiredTigerCacheSizeGB','0.25')
    $dbId = (docker @dbArgs).Trim()
    if ($LASTEXITCODE -ne 0) { throw 'Temporary MongoDB could not start' }
    $recovered = $false
    foreach ($attempt in 1..30) {
        $ready = Invoke-WebRequest -Uri 'http://127.0.0.1:18080/readyz' -TimeoutSec 5 -SkipHttpErrorCheck
        if ($ready.StatusCode -eq 200) { $recovered = $true; break }
        Start-Sleep -Seconds 2
    }
    if (-not $recovered) { docker logs $apiId; throw 'API did not reconnect after database startup' }
    $restarts = [int](docker inspect $apiId --format '{{.RestartCount}}')
    if ($restarts -ne 0) { throw 'API restarted during recovery' }
    @{passed=$true;authenticatedDatabase=$WithAuth.IsPresent;initialRetryObserved=$retried;liveness=200;unavailableDatabaseReadiness=503;recoveredReadiness=200;restarts=$restarts} | ConvertTo-Json
} finally {
    if ($dbId) { docker stop -t 15 $dbId | Out-Null }
    if ($apiId) { docker stop -t 15 $apiId | Out-Null }
}
