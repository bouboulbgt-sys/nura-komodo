# Flashe une image Nura (google-komodo) depuis Windows.
#
# Prerequis :
#   - bootloader deverrouille (fastboot flashing unlock) ;
#   - telephone en mode fastboot (Volume bas + Power, puis branche USB) ;
#   - images telechargees dans le dossier de ce script (boot.img,
#     vendor_boot.img, google-komodo.img, vbmeta.img).
#
# Usage :
#   powershell -ExecutionPolicy Bypass -File .\flash-komodo.ps1
#
# Le script utilise platform-tools recents (le vieux fastboot de C:\adb ne
# connait ni --disable-verity ni les slots A/B).

$ErrorActionPreference = "Stop"

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$pt   = "C:\Users\boubo\platform-tools"
if (!(Test-Path "$pt\fastboot.exe")) {
    $pt = "C:\adb"
}
$fastboot = Join-Path $pt "fastboot.exe"

$files = @{
    "boot.img"          = "boot"
    "vendor_boot.img"   = "vendor_boot"
    "google-komodo.img" = "userdata"
    "vbmeta.img"        = "vbmeta"
}

foreach ($f in $files.Keys) {
    if (!(Test-Path (Join-Path $here $f))) {
        throw "Fichier manquant : $f (attendu dans $here)"
    }
}

Write-Host "==> fastboot : $fastboot"
& $fastboot --version | Select-Object -First 1

Write-Host "==> Recherche du telephone en mode fastboot..."
$devices = & $fastboot devices
if (-not $devices) {
    throw "Aucun appareil fastboot detecte. Verifie le cable et le mode fastboot."
}
$devices | ForEach-Object { Write-Host "    $_" }

Write-Host "==> Etat du bootloader"
& $fastboot getvar unlocked 2>&1 | Where-Object { $_ -match "unlocked" } | ForEach-Object { Write-Host "    $_" }

# vbmeta : desactive la verification AVB, sinon le bootloader refuse l'image.
Write-Host "==> Flash vbmeta (verification desactivee)"
& $fastboot --disable-verity --disable-verification flash vbmeta (Join-Path $here "vbmeta.img")
if ($LASTEXITCODE -ne 0) { throw "Echec du flash vbmeta" }

Write-Host "==> Flash boot"
& $fastboot flash boot (Join-Path $here "boot.img")
if ($LASTEXITCODE -ne 0) { throw "Echec du flash boot" }

Write-Host "==> Flash vendor_boot"
& $fastboot flash vendor_boot (Join-Path $here "vendor_boot.img")
if ($LASTEXITCODE -ne 0) { throw "Echec du flash vendor_boot" }

Write-Host "==> Flash userdata (rootfs, ~4,4 Go : plusieurs minutes)"
& $fastboot flash userdata (Join-Path $here "google-komodo.img")
if ($LASTEXITCODE -ne 0) { throw "Echec du flash userdata" }

Write-Host "==> Redemarrage"
& $fastboot reboot

Write-Host ""
Write-Host "Termine. Premier boot long (1 a 3 min). Mot de passe : 147147"
