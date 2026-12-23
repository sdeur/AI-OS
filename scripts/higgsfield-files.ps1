# Save result images without sending API credentials to the media host.
function Save-HiggsfieldImages {
    param([Parameter(Mandatory)]$Result, [Parameter(Mandatory)][string]$OutputRoot, [string]$ImageName)
    if ($Result.status -ne 'completed' -or -not $Result.images) { return @() }
    if ($Result.request_id -notmatch '^[A-Za-z0-9_-]+$') { throw 'Invalid result request ID.' }
    $folder = Join-Path $OutputRoot $Result.request_id
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    $nameFile = Join-Path $folder '.image-name.txt'
    if (Test-Path -LiteralPath $nameFile) { $ImageName = Get-Content -LiteralPath $nameFile -Raw }
    if ([string]::IsNullOrWhiteSpace($ImageName)) { $ImageName = 'generated-image' }
    # Keep readable words, remove path characters, and bound Windows path length.
    $stem = ($ImageName.ToLowerInvariant() -replace '[^\p{L}\p{Nd}]+', '-').Trim('-')
    if ($stem.Length -gt 80) { $stem = $stem.Substring(0, 80).TrimEnd('-') }
    if (-not $stem) { $stem = 'generated-image' }
    if (-not (Test-Path -LiteralPath $nameFile)) { Set-Content -LiteralPath $nameFile -Value $stem -Encoding UTF8 }
    $index = 0
    foreach ($image in $Result.images) {
        $index++
        $mediaUri = [uri]$image.url
        if (-not $mediaUri.IsAbsoluteUri -or $mediaUri.Scheme -ne 'https' -or $mediaUri.UserInfo) {
            throw 'Image download requires an HTTPS result URL without embedded credentials.'
        }
        $extension = [IO.Path]::GetExtension($mediaUri.AbsolutePath).ToLowerInvariant()
        if ($extension -notin @('.png', '.jpg', '.jpeg', '.webp', '.avif', '.gif')) { $extension = '.png' }
        $destination = Join-Path $folder ('{0}-{1:D2}{2}' -f $stem, $index, $extension)
        $legacyPath = Join-Path $folder ('image-{0:D2}{1}' -f $index, $extension)
        if ((Test-Path -LiteralPath $legacyPath) -and (Get-Item -LiteralPath $legacyPath).Length -gt 0) { $destination = $legacyPath }
        if (-not (Test-Path -LiteralPath $destination) -or (Get-Item -LiteralPath $destination).Length -eq 0) {
            $temporary = $destination + '.' + [guid]::NewGuid().ToString('N') + '.partial'
            try {
                Invoke-WebRequest -Uri $mediaUri.AbsoluteUri -OutFile $temporary -UseBasicParsing -MaximumRedirection 0 -TimeoutSec 60 | Out-Null
                if ((Get-Item -LiteralPath $temporary).Length -eq 0) { throw 'Empty image download.' }
                Move-Item -LiteralPath $temporary -Destination $destination -Force
            } catch {
                throw "Image download failed for request $($Result.request_id), image $index. Run Status for this request to retry saving; do not submit another generation."
            } finally {
                if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary }
            }
        }
        (Get-Item -LiteralPath $destination).FullName
    }
}
