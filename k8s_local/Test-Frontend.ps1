param([string]$BaseUrl = 'http://127.0.0.1:3000')
$ErrorActionPreference = 'Stop'
$api = $BaseUrl.TrimEnd('/') + '/api/tasks'
$before = Invoke-RestMethod -Uri $api -TimeoutSec 20
$snapshot = $before | Sort-Object _id | ConvertTo-Json -Depth 10 -Compress
$createdId = $null
try {
    $health = Invoke-WebRequest -Uri ($BaseUrl + '/healthz') -TimeoutSec 10
    if ($health.StatusCode -ne 200 -or $health.Content.Trim() -ne 'ok') { throw 'Frontend health check failed' }
    $html = Invoke-WebRequest -Uri $BaseUrl -TimeoutSec 10
    if ($html.Content -notmatch '<div id="root"></div>') { throw 'React HTML was not served' }
    $assets = [regex]::Matches($html.Content, '(?:src|href)="(/static/[^\"]+\.(?:js|css))"')
    if ($assets.Count -lt 2) { throw 'React JS/CSS asset references are missing' }
    foreach ($match in $assets) {
        $assetPath = $match.Groups[1].Value
        $asset = Invoke-WebRequest -Uri ($BaseUrl.TrimEnd('/') + $assetPath) -TimeoutSec 15
        $expectedType = if ($assetPath.EndsWith('.js')) { 'javascript' } else { 'text/css' }
        if ($asset.StatusCode -ne 200 -or $asset.RawContentLength -le 0 -or $asset.Headers['Content-Type'] -notmatch $expectedType) {
            throw "Static asset failed: $assetPath"
        }
    }
    $label = 'frontend-api-smoke-' + [guid]::NewGuid().ToString('N')
    $task = Invoke-RestMethod -Uri $api -Method Post -ContentType 'application/json' -Body (@{task=$label} | ConvertTo-Json) -TimeoutSec 20
    $createdId = $task._id
    if (-not $createdId -or $task.task -ne $label) { throw 'Create failed' }
    $readTasks = Invoke-RestMethod -Uri $api -TimeoutSec 20
    $read = $readTasks | Where-Object _id -eq $createdId
    if ($read.task -ne $label -or $read.completed) { throw 'Read failed' }
    $null = Invoke-RestMethod -Uri "$api/$createdId" -Method Put -ContentType 'application/json' -Body '{"completed":true}' -TimeoutSec 20
    # Express currently returns the pre-update document: confirm with a fresh GET.
    $updatedTasks = Invoke-RestMethod -Uri $api -TimeoutSec 20
    $updated = $updatedTasks | Where-Object _id -eq $createdId
    if ($updated.completed -ne $true) { throw 'Update did not persist' }
    $null = Invoke-RestMethod -Uri "$api/$createdId" -Method Delete -TimeoutSec 20
    $remaining = Invoke-RestMethod -Uri $api -TimeoutSec 20
    if ($remaining._id -contains $createdId) { throw 'Delete failed' }
    $createdId = $null
    $after = $remaining | Sort-Object _id | ConvertTo-Json -Depth 10 -Compress
    if ($after -cne $snapshot) { throw 'Existing task data changed during test' }
    Write-Output 'PASS: frontend health, React HTML/JS/CSS assets, API create/read/update/delete through Nginx, existing tasks unchanged.'
} finally {
    if ($createdId) {
        # Remove only the task created by this test; never touch existing tasks.
        $null = Invoke-RestMethod -Uri "$api/$createdId" -Method Delete -TimeoutSec 20
    }
}
