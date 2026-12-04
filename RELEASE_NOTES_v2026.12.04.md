# Nura pour Google Pixel 9 Pro XL (`google-komodo`) — 2026.12.04

Image **non officielle**, construite en CI à partir du port `Trijal08/pmaports`.

- Workflow : run [47199786794](https://github.com/bouboulbgt-sys/nura-komodo/actions/runs/47199786794)
- Commit des scripts : `16f0af4`
- Canal : `systemd-edge` · UI : `plasma-mobile` · noyau : `linux-postmarketos-zumapro` 7.4.0-rc4
- Chiffrement du disque (FDE) : **désactivé** · mot de passe : `147147`
- pmbootstrap `nura` 3.13.0 · pmaports fork `Trijal08`

## Contenu de la release

| Fichier | Taille | Rôle |
|---|---:|---|
| `boot.img` | 20,8 Mo | noyau + initramfs → `fastboot flash boot` |
| `vendor_boot.img` | 11,5 Mo | cmdline + dtb + initramfs → `fastboot flash vendor_boot` |
| `vbmeta.img` | 4 096 o | AVB avec vérification désactivée (`--flags 2`) |
| `google-komodo.img.part0` | 1,46 Gio | rootfs, partie 1/3 |
| `google-komodo.img.part1` | 1,46 Gio | rootfs, partie 2/3 |
| `google-komodo.img.part2` | 1,42 Gio | rootfs, partie 3/3 |
| `SHA256SUMS.txt` | — | empreintes de tous les fichiers |
| `reassemble-komodo.ps1` | — | réassemble et vérifie le rootfs (Windows) |
| `flash-komodo.ps1` | — | flash complet (Windows, platform-tools récents) |

Le rootfs fait 4,67 Go, au-dessus de la limite GitHub de 2 Gio par fichier : il
est donc découpé en 3 parties.

## 1. Télécharger et réassembler

Télécharge **tous** les fichiers de la release dans un même dossier, puis :

```powershell
powershell -ExecutionPolicy Bypass -File .\reassemble-komodo.ps1
```

Le script reconstruit `google-komodo.img` et vérifie son SHA-256 :

```
22ab2af8e534a9f64a4576e5e7a64c688a86dc12ea1eaf338a056613524b81e2
```

Sous Linux/macOS : `cat google-komodo.img.part* > google-komodo.img` puis
`sha256sum google-komodo.img`.

## 2. Flasher

Prérequis :

- bootloader déverrouillé (`fastboot flashing unlock`) ;
- `adb`/`fastboot` **récents** (platform-tools Google ; un vieux fastboot ne
  gère ni `--disable-verity` ni les slots A/B) ;
- téléphone en mode fastboot (Volume bas + Power) ;
- **`userdata` sera effacé** : sauvegarde tes données Android d'abord.

Ordre de flash (le `vbmeta` doit passer en premier, sinon le bootloader peut
refuser la nouvelle image) :

```bash
fastboot devices
fastboot --disable-verity --disable-verification flash vbmeta vbmeta.img
fastboot flash boot        boot.img
fastboot flash vendor_boot vendor_boot.img
fastboot flash userdata    google-komodo.img
fastboot reboot
```

Ou sous Windows :

```powershell
powershell -ExecutionPolicy Bypass -File .\flash-komodo.ps1
```

Premier démarrage : 1 à 3 minutes. Mot de passe `147147`, **à changer
immédiatement**.

## État du port

Fonctionnel : empreinte, appels, SMS, données mobiles, Wi-Fi, Bluetooth, GPS,
NFC, audio, haptics.

Non fonctionnel : caméras, chargeurs (filaires et sans fil), eSE, UWB, LDAF.

## Avertissements

- Port **non officiel**, non mergé dans les pmaports Nura : aucune garantie.
- Le fork peut être rebasé/cassé à tout moment.
- **Pas de chiffrement du disque** dans cette image : les données sont en clair
  sur `userdata`.
- Garde l'image usine Google (`komodo-cp4a.261105.040.a1-factory-*.zip`,
  SHA-256 `ef15b7ca51ba393a836cbb07727d9b24aeecec80a9a40b11d5fe0dcef63a3aa5`)
  pour restaurer Android en cas de problème.
