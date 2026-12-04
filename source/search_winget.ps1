param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$Query,

    [ValidateSet("all", "winget", "msstore")]
    [string]$Source = "all",

    [switch]$Add,
    [switch]$AddAll,

    [string]$AddId = ""
)

$ErrorActionPreference = "SilentlyContinue"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$RepoFile = Join-Path $PSScriptRoot "repositories_2612.txt"
if (-not (Test-Path $RepoFile)) {
    $RepoFile = Join-Path $PSScriptRoot "repositories.txt"
}

$winget = Get-Command winget -ErrorAction SilentlyContinue
if (-not $winget) {
    Write-Error "winget not found"
    exit 1
}

$agreeArgs = @()
if ($env:ACCEPT_SOURCE_AGREEMENTS -eq "1" -or $Add -or $AddAll -or ($AddId -ne "")) {
    $agreeArgs = @("--accept-source-agreements")
}

$sourcesToQuery = if ($Source -eq "all") { @("winget", "msstore") } else { @($Source) }
$results = @()
$seenKeys = @{}

foreach ($src in $sourcesToQuery) {
    $output = winget search --query $Query --source $src @agreeArgs --disable-interactivity 2>$null
    if (-not $output) { continue }

    $started = $false
    foreach ($line in $output) {
        if ($line -match "^-{3,}") {
            $started = $true
            continue
        }
        if (-not $started) { continue }
        if ([string]::IsNullOrWhiteSpace($line)) { continue }

        $parts = $line -split "\s{2,}" | Where-Object { $_ -ne "" }
        if ($parts.Count -lt 2) { continue }

        $name = $parts[0].Trim()
        $id   = $parts[1].Trim()
        $ver  = if ($parts.Count -ge 3) { $parts[2].Trim() } else { "" }

        if ([string]::IsNullOrWhiteSpace($id) -or $id -in @("Id", "ID")) { continue }

        $key = "$id|$src"
        if ($seenKeys.ContainsKey($key)) { continue }
        $seenKeys[$key] = $true

        $results += [PSCustomObject]@{
            ID      = $id
            Source  = $src
            Name    = $name
            Version = $ver
        }
    }
}

if (-not $Add -and -not $AddAll -and ($AddId -eq "")) {
    foreach ($r in $results) {
        Write-Output "$($r.ID)|$($r.Source)|$($r.Name)|$($r.Version)"
    }
    exit 0
}

if (-not (Test-Path $RepoFile)) {
    Write-Error "Repository file not found: $RepoFile"
    exit 1
}

$existingLines = [System.IO.File]::ReadAllLines($RepoFile, [System.Text.Encoding]::UTF8)
$existingIds = @{}
foreach ($ex in $existingLines) {
    if ($ex -match "^\s*([^|#\s\[]+)\s*\|") {
        $existingIds[$matches[1].Trim().ToLowerInvariant()] = $true
    }
}

if ($AddAll) {
    $toAppend = @("")
    foreach ($r in $results) {
        $idKey = $r.ID.ToLowerInvariant()
        if ($existingIds.ContainsKey($idKey)) {
            Write-Output "[SKIP] $($r.ID) already in $(Split-Path $RepoFile -Leaf)"
            continue
        }
        $toAppend += "$($r.ID)|$($r.Source)|$($r.Name)"
        $existingIds[$idKey] = $true
        Write-Output "Added: $($r.ID)|$($r.Source)|$($r.Name)"
    }
    if ($toAppend.Count -gt 1) {
        [System.IO.File]::AppendAllLines($RepoFile, $toAppend, [System.Text.Encoding]::UTF8)
    }
    Write-Output "[OK] Done: $RepoFile"
    exit 0
}

$target = $null
if ($AddId -ne "") {
    if ($Source -ne "all") {
        $target = $results | Where-Object { $_.ID -ieq $AddId -and $_.Source -ieq $Source } | Select-Object -First 1
    }
    if (-not $target) {
        $target = $results | Where-Object { $_.ID -ieq $AddId } | Select-Object -First 1
    }
    $targetId = if ($target) { $target.ID } else { $AddId }
    $targetSrc = if ($target) {
        $target.Source
    } elseif ($Source -eq "msstore" -or ($targetId -ieq "9NMPJ99VJBWV")) {
        "msstore"
    } else {
        "winget"
    }
    $targetName = if ($target) { $target.Name } else { $targetId }
} elseif ($Add) {
    if ($results.Count -eq 0) {
        Write-Error "No results to add"
        exit 1
    }
    $target = $results[0]
    $targetId = $target.ID
    $targetSrc = $target.Source
    $targetName = $target.Name
} else {
    Write-Error "No target ID to add"
    exit 1
}

if ($existingIds.ContainsKey($targetId.ToLowerInvariant())) {
    Write-Output "[SKIP] $targetId already in $(Split-Path $RepoFile -Leaf)"
    exit 0
}

[System.IO.File]::AppendAllLines($RepoFile, @("", "$targetId|$targetSrc|$targetName"), [System.Text.Encoding]::UTF8)
Write-Output "[OK] Added: $targetId|$targetSrc|$targetName"
exit 0
