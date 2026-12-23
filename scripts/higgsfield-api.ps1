# Direct prepaid Higgsfield API access. Never prints credentials.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Configure', 'Check', 'Verify', 'Estimate', 'Status', 'Submit')][string]$Action,
    [string]$RequestId,
    [string]$ModelPath,
    [string]$PayloadFile,
    [string]$ImageName,
    [switch]$ApproveSpend,
    [ValidateRange(5, 600)][int]$WaitTimeoutSeconds = 300
)
$ErrorActionPreference = 'Stop'
$credentialPath = Join-Path $PSScriptRoot '../.local/higgsfield.credentials.xml'
. (Join-Path $PSScriptRoot 'higgsfield-files.ps1')
$outputRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../assets/higgsfield'))

if ($Action -eq 'Configure') {
    if (-not $IsWindows -and $PSVersionTable.PSVersion.Major -ge 6) {
        throw 'Credential setup requires Windows encryption.'
    }
    $keyId = Read-Host 'Higgsfield API key ID'
    $secret = Read-Host 'Higgsfield API secret (hidden)' -AsSecureString
    if ([string]::IsNullOrWhiteSpace($keyId) -or $keyId -match '[\s:]' -or $secret.Length -eq 0) {
        throw 'Enter a nonempty key ID and secret from the API console.'
    }
    New-Item -ItemType Directory -Path (Split-Path $credentialPath) -Force | Out-Null
    [pscredential]::new($keyId, $secret) | Export-Clixml -LiteralPath $credentialPath
    Write-Output 'Credentials saved with Windows encryption for this Windows user on this computer. API access has not yet been verified.'
    return
}

if (-not (Test-Path -LiteralPath $credentialPath)) {
    throw 'No local credentials. Run this script with -Action Configure first.'
}
$credential = Import-Clixml -LiteralPath $credentialPath
if ($credential -isnot [pscredential]) { throw 'Invalid local credential file.' }
if ($Action -eq 'Check') {
    Write-Output 'Local credentials can be loaded. This is not a live API or balance check.'
    return
}

if ($Action -eq 'Verify') {
    # Official price-estimation endpoint. This does not submit a generation.
    $uri = 'https://api.higgsfield.ai/estimate/higgsfield-ai/soul/v2/standard'
    $method = 'POST'
    $body = '{"prompt":"Editorial portrait in soft daylight"}'
} elseif ($Action -eq 'Status') {
    if ($RequestId -notmatch '^[A-Za-z0-9_-]+$') { throw 'Provide a valid request ID.' }
    $uri = 'https://api.higgsfield.ai/requests/' + $RequestId + '/status'
    $method = 'GET'
} else {
    if ($Action -eq 'Submit' -and -not $ApproveSpend) { throw 'Submission spends API funds. Obtain approval for the model, settings and cost, then pass -ApproveSpend.' }
    if ($ModelPath -notmatch '^[A-Za-z0-9_-]+(/[A-Za-z0-9_.-]+)*$') {
        throw 'Provide the exact relative model endpoint from its current API documentation.'
    }
    if (-not $PayloadFile) { throw 'Provide a JSON payload file.' }
    $body = Get-Content -LiteralPath $PayloadFile -Raw
    $payload = $body | ConvertFrom-Json
    if ($Action -eq 'Submit' -and [string]::IsNullOrWhiteSpace($ImageName)) {
        $ImageName = (([string]$payload.prompt -split '\s+' | Select-Object -First 10) -join ' ')
        if ([string]::IsNullOrWhiteSpace($ImageName)) { $ImageName = $ModelPath.Replace('/', '-') + '-image' }
    }
    $uri = 'https://api.higgsfield.ai/' + $ModelPath
    if ($Action -eq 'Estimate') { $uri = 'https://api.higgsfield.ai/estimate/' + $ModelPath }
    $method = 'POST'
}

$headers = @{ Authorization = 'Key ' + $credential.UserName + ':' + $credential.GetNetworkCredential().Password }
try {
    $arguments = @{ Uri = $uri; Method = $method; Headers = $headers; TimeoutSec = 60; MaximumRedirection = 0 }
    if ($method -eq 'POST') { $arguments.Body = $body; $arguments.ContentType = 'application/json' }
    $result = Invoke-RestMethod @arguments
    if ($Action -eq 'Submit') {
        if ($result.request_id -notmatch '^[A-Za-z0-9_-]+$') { throw 'Missing request ID after submission.' }
        # Persist the accepted job before polling; never submit again on a timeout.
        $receiptFolder = Join-Path $PSScriptRoot '../.local/higgsfield-requests'
        New-Item -ItemType Directory -Path $receiptFolder -Force | Out-Null
        $result | Add-Member -NotePropertyName local_image_name -NotePropertyValue $ImageName -Force
        $result | ConvertTo-Json -Depth 50 | Set-Content -LiteralPath (Join-Path $receiptFolder ($result.request_id + '.json')) -Encoding UTF8
        Write-Host ('Submitted request ' + $result.request_id + '. Waiting for completion and automatic image saving.')
        $deadline = [DateTime]::UtcNow.AddSeconds($WaitTimeoutSeconds)
        $statusUri = 'https://api.higgsfield.ai/requests/' + $result.request_id + '/status'
        while ($result.status -in @('queued', 'in_progress', 'running', 'processing') -and [DateTime]::UtcNow -lt $deadline) {
            Start-Sleep -Seconds 5
            $result = Invoke-RestMethod -Uri $statusUri -Method GET -Headers $headers -TimeoutSec 60 -MaximumRedirection 0
        }
    }
} catch {
    $statusCode = if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { 'unavailable' }
    $knownRequest = if ($result.request_id) { ' Known request ID: ' + $result.request_id + '.' } else { '' }
    throw "Higgsfield request failed (HTTP $statusCode).$knownRequest No automatic submission retry was made. If submitting, the outcome may be unknown; check the API console before retrying."
} finally {
    $headers.Clear()
    $credential = $null
}

if ($Action -eq 'Verify') {
    if ($null -eq $result.usd) { throw 'Unexpected estimate response.' }
    Write-Output ('API price-estimation request succeeded. Estimated generation cost in USD: ' + $result.usd + '. No generation submitted.')
} else {
    if ($Action -in @('Submit', 'Status') -and $result.status -eq 'completed') {
        if ($Action -eq 'Status' -and [string]::IsNullOrWhiteSpace($ImageName)) {
            $receiptPath = Join-Path $PSScriptRoot ('../.local/higgsfield-requests/' + $RequestId + '.json')
            if (Test-Path -LiteralPath $receiptPath) { $ImageName = (Get-Content -LiteralPath $receiptPath -Raw | ConvertFrom-Json).local_image_name }
        }
        $savedFiles = @(Save-HiggsfieldImages -Result $result -OutputRoot $outputRoot -ImageName $ImageName)
        $result | Add-Member -NotePropertyName local_images -NotePropertyValue $savedFiles -Force
    }
    $result | ConvertTo-Json -Depth 50
    if ($Action -eq 'Submit' -and $result.status -ne 'completed') {
        Write-Warning ('Request ' + $result.request_id + ' is ' + $result.status + '. Images are not saved yet. Use Status with this request ID to resume; do not resubmit.')
    }
}
