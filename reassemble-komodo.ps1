# Reassemble google-komodo.img from the release parts (Windows).
#
# The rootfs image is 4.67 GB, above GitHub's 2 GiB per-asset limit, so it is
# published as 3 parts. Put part0/part1/part2 next to this script, then run:
#
#   powershell -ExecutionPolicy Bypass -File .\reassemble-komodo.ps1
#
# The script rebuilds google-komodo.img and verifies its SHA-256.

$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$expected = "22ab2af8e534a9f64a4576e5e7a64c688a86dc12ea1eaf338a056613524b81e2"

$parts = @(
    (Join-Path $here "google-komodo.img.part0"),
    (Join-Path $here "google-komodo.img.part1"),
    (Join-Path $here "google-komodo.img.part2")
)
foreach ($p in $parts) {
    if (!(Test-Path $p)) { throw "Partie manquante : $p" }
}

$out = Join-Path $here "google-komodo.img"
if (Test-Path $out) { throw "$out existe deja ; supprime-le d'abord." }

Write-Host "==> Assemblage des 3 parties..."
$cmd = 'copy /b "' + ($parts -join '"+') + '" "' + $out + '"'
cmd /c $cmd | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Echec de copy /b" }

Write-Host "==> Verification SHA-256 (quelques secondes)..."
$h = (Get-FileHash $out -Algorithm SHA256).Hash.ToLower()
Write-Host "    attendu : $expected"
Write-Host "    obtenu  : $h"
if ($h -ne $expected) {
    throw "SHA-256 different : le telechargement est incomplet ou corrompu."
}

$len = (Get-Item $out).Length
Write-Host ""
Write-Host "OK : $out ($len octets)"
