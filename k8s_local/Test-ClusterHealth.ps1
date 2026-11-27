param([string]$MinikubeProfile='minikube', [int]$Samples=10)
$ErrorActionPreference='Stop'
function Get-ApplicationPods {
    $json = kubectl --context $MinikubeProfile --request-timeout=15s get pods -n workshop -o json
    if ($LASTEXITCODE -ne 0) { throw 'Could not read application pod status' }
    return ($json | ConvertFrom-Json).items | Where-Object { -not $_.metadata.deletionTimestamp -and $_.status.phase -ne 'Succeeded' }
}
$before=@{}
foreach($pod in Get-ApplicationPods){foreach($container in $pod.status.containerStatuses){$before["$($pod.metadata.uid)/$($container.name)"]=$container.restartCount}}
$results=@()
foreach($sample in 1..$Samples){
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $status=kubectl --context $MinikubeProfile --request-timeout=10s get --raw=/readyz
    $results += [pscustomobject]@{sample=$sample;success=($LASTEXITCODE -eq 0 -and $status.Trim() -eq 'ok');milliseconds=$timer.ElapsedMilliseconds}
    if($sample -lt $Samples){Start-Sleep -Seconds 1}
}
if($results.success -contains $false){$results | ConvertTo-Json;throw 'A control-plane health request failed'}
foreach($pod in Get-ApplicationPods){
    foreach($container in $pod.status.containerStatuses){
        if(-not $container.ready){throw "Container is not ready: $($pod.metadata.name)/$($container.name)"}
        $key="$($pod.metadata.uid)/$($container.name)"
        if($before.ContainsKey($key) -and $container.restartCount -ne $before[$key]){throw 'Unexpected application restart during health sampling'}
    }
}
@{passed=$true;samples=$Samples;maxMilliseconds=($results.milliseconds|Measure-Object -Maximum).Maximum;applicationReady=$true;unexpectedRestarts=0;results=$results} | ConvertTo-Json -Depth 5
