# LUMI-FT V1
$ErrorActionPreference = 'Stop'
$MaxBytes = 500MB
$Provider = 'qurl.sh'
$Source = (Get-Location).Path

function Fail([string]$Message) {
    Write-Host "LUMI-FT: $Message" -ForegroundColor Red
    exit 1
}

function Get-Sha256([string]$Path) {
    return (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash.ToLower()
}

function New-LumiZip([string]$Root, [string]$OutFile) {
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $items = @()
    if (Test-Path -LiteralPath $Root -PathType Leaf) {
        $items = @(Get-Item -LiteralPath $Root)
    } else {
        $items = @(Get-ChildItem -LiteralPath $Root -File -Recurse -Force)
    }
    if ($items.Count -eq 0) { Fail "nothing to send in $Root" }

    $rootItem = Get-Item -LiteralPath $Root
    $rootBase = if ($rootItem.PSIsContainer) { Split-Path -Parent $Root } else { Split-Path -Parent $Root }
    $archive = [IO.File]::Open($OutFile, [IO.FileMode]::Create)
    $zip = New-Object IO.Compression.ZipArchive($archive, [IO.Compression.ZipArchiveMode]::Create)
    try {
        $n = 0
        foreach ($item in $items) {
            $n++
            $relative = if ($rootItem.PSIsContainer) {
                $item.FullName.Substring($rootBase.Length + 1)
            } else {
                $item.Name
            }
            Write-Progress -Activity "LUMI-FT: compressing" -Status "$n / $($items.Count): $relative" -PercentComplete ([int](($n / $items.Count) * 100))
            $entry = $zip.CreateEntry($relative, [IO.Compression.CompressionLevel]::Optimal)
            $in = [IO.File]::OpenRead($item.FullName)
            $out = $entry.Open()
            try { $in.CopyTo($out) } finally { $out.Dispose(); $in.Dispose() }
        }
    } finally {
        $zip.Dispose(); $archive.Dispose()
        Write-Progress -Activity "LUMI-FT: compressing" -Completed
    }
}

$target = Join-Path $env:TEMP ("LUMI-FT-" + [guid]::NewGuid().ToString("N") + ".zip")
try {
    Write-Host ""
    Write-Host "LUMI-FT | Luminous File Transport" -ForegroundColor Cyan
    Write-Host "Source: $Source"
    Write-Host "Provider: $Provider (500 MB V1 ceiling)"
    Write-Host ""
    $reply = Read-Host "Send this folder/file? [Y/N]"
    if ($reply -notmatch '^(y|yes)$') { Write-Host "Cancelled."; exit 0 }

    Write-Host "Compressing..."
    New-LumiZip $Source $target
    $size = (Get-Item $target).Length
    if ($size -gt $MaxBytes) {
        Fail "ZIP is $([math]::Round($size/1MB,2)) MB. V1 limit is 500 MB. Cloud-provider mode is reserved for V2."
    }
    $sha = Get-Sha256 $target
    Write-Host "ZIP: $([math]::Round($size/1MB,2)) MB"
    Write-Host "SHA-256: $sha"
    Write-Host ""
    Write-Host "Uploading..." -ForegroundColor Cyan
    $raw = & curl.exe --fail --silent --show-error --progress-bar -T $target https://qurl.sh 2> CON
    if ($LASTEXITCODE -ne 0) { Fail "upload failed." }

    $link = $null
    foreach ($line in $raw) {
        $idx = $line.IndexOf('https://qurl.sh/')
        if ($idx -ge 0) {
            $candidate = $line.Substring($idx).Split(' ')[0]
            if ($candidate -notlike 'https://qurl.sh/qr/*') { $link = $candidate; break }
        }
    }
    if (-not $link) { Fail "upload finished but no download link was returned." }

    try { Set-Clipboard -Value $link } catch {}
    Write-Host ""
    Write-Host "LUMI-FT COMPLETE" -ForegroundColor Green
    Write-Host "DOWNLOAD: $link" -ForegroundColor Green
    Write-Host "SHA-256:  $sha"
    Write-Host "The link has been copied to the clipboard."
}
finally {
    Remove-Item -LiteralPath $target -Force -ErrorAction SilentlyContinue
}

