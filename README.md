# Build Nura — Google Pixel 9 Pro XL (`google-komodo`)

Ce dossier contient tout ce qu'il faut pour produire une image Nura pour le
Pixel 9 Pro XL à partir du fork `Trijal08/pmaports` (le port n'est pas dans les
dépôts officiels Nura).

## Pourquoi pas directement sur ce PC ?

- `pmbootstrap` ne fonctionne **que sous Linux**.
- Le README officiel indique que **WSL n'est pas supporté** (« WSL does not
  work! Please use VirtualBox instead »).
- Cette machine n'a ni WSL, ni Docker, ni droits administrateur, et seulement
  **3,86 Go de RAM** (0,89 Go libres), insuffisant pour compiler un noyau.

Il faut donc construire ailleurs : GitHub Actions (cloud) ou une vraie machine
Linux.

## Option A — GitHub Actions (recommandé)

1. Créer un dépôt GitHub (public de préférence), par exemple `nura-komodo`.
2. Y pousser le contenu de ce dossier :

   ```bash
   cd komodo-build
   git init
   git add .
   git commit -m "Build Nura for google-komodo"
   git branch -M main
   git remote add origin https://github.com/<TON_COMPTE>/nura-komodo.git
   git push -u origin main
   ```

3. Ouvrir l'onglet **Actions** → **Build Nura image (google-komodo)** →
   **Run workflow**.
4. Attendre la fin (compilation du noyau LLVM + Rust : ~1 à 3 h).
5. Télécharger l'artefact **nura-google-komodo** (contient `boot.img` et
   l'image rootfs).

## Option B — Machine Linux

Sur une machine Linux x86_64 avec au moins 8 Go de RAM et ~30 Go libres :

```bash
chmod +x build-komodo.sh
./build-komodo.sh
```

Les fichiers arrivent dans `./out/`.

### Comment le script travaille

Le script fait le build en deux temps, ce qui évite un bug de zap des chroots
de pmbootstrap (le mode strict supprime `chroot_native` et les
`chroot_buildroot_*` entre deux paquets, puis échoue sur la recréation du lien
`/lib/ld-musl-*.so.1` de crossdirect) :

1. `pmbootstrap build --lax --arch x86_64 carrier-settings-tool` préconstruit
   l'outil qui tourne sur la machine de build (voir plus bas).
2. `pmbootstrap build --lax --arch aarch64` préconstruit **tous** les paquets
   locaux (noyau, firmwares, soc-google, modem, device…) sans zapper les
   buildroots. L'option `--arch aarch64` est obligatoire : sans elle,
   pmbootstrap compile les paquets `all`/`noarch` (lpac, lpa-gtk…) pour
   l'architecture native x86_64, et la dépendance `exynos-modem-lpa` (aarch64
   uniquement) n'est plus résolue.
3. `pmbootstrap install` tourne avec `build_pkgs_on_install = false` : il ne
   relance aucun build et se contente d'installer les paquets déjà compilés
   (dépôt local réindexé par `pmbootstrap index`).

### Correctifs spécifiques au port (crossdirect)

Cinq problèmes rencontrés en CI et corrigés dans le script :

- **LTO** : `rustc` passe `-fuse-linker-plugin`, mais le chemin qemu de
  crossdirect ne trouve pas `liblto_plugin.so` → `gcc: fatal error:
  '-fuse-linker-plugin', but liblto_plugin.so not found`. Le wrapper
  `rust-qemu-linker` est réécrit sans plugin LTO (inutile pour Rust).
- **Libdir gcc** : le linker invoqué ne trouvait pas `crtbeginS.o` ni `-lgcc`
  (mauvais `argv[0]`). Le wrapper appelle désormais explicitement
  `/usr/bin/gcc --sysroot=/`.
- **Outil hôte x86_64** : `firmware-google-komodo` est `pmb:cross-native` et
  exécute `carrier-settings-tool` sur l'hôte x86_64. Comme c'est un paquet
  `arch="all"`, il doit exister **aussi** dans le dépôt local `x86_64`, sinon :
  `unable to select packages: carrier-settings-tool (no such package)`.
- **crossdirect `cc1`** : le paquet binaire des miroirs (5.3.1-r1) n'a pas le
  correctif `argv[0]` du fork (5.3.1-r2) ; les vérifications meson échouent avec
  `cc: fatal error: cannot execute 'cc1': posix_spawnp: No such file`. Le script
  reconstruit `crossdirect` pour x86_64 depuis le fork avant de l'installer.
- **Dossier `dtbs/`** : `pmbootstrap export` crée un sous-dossier, et un `cp`
  sans `-r` échouait dessus en interrompant la copie des artefacts (alors que
  l'image était déjà construite). Le script copie désormais les dossiers
  récursivement.

### vbmeta

`pmbootstrap export` ne produit pas `vbmeta.img` : c'est le flasher qui la
génère à la volée (`avbtool make_vbmeta_image --flags 2 --padding_size 4096`,
vérification désactivée). Le script la génère donc dans le chroot natif et la
place dans `out/` (échec non bloquant, avec avertissement).

## Images publiées

La première image construite est publiée dans
[Releases](https://github.com/bouboulbgt-sys/nura-komodo/releases) : le rootfs
est découpé en 3 parties (limite GitHub de 2 Gio/fichier), à réassembler avec
`reassemble-komodo.ps1` (voir `RELEASE_NOTES_v2026.12.04.md`).

## Flasher sur le téléphone

Prérequis : bootloader déverrouillé (`fastboot flashing unlock`), `adb` et
`fastboot` **récents** (platform-tools Google, pas le vieux `C:\adb` : il ne
connaît ni `--disable-verity` ni les slots A/B), téléphone en mode fastboot
(Volume bas + Power).

Sur Windows, le script `flash-komodo.ps1` fait tout (vérifications + flash) :

```powershell
powershell -ExecutionPolicy Bypass -File .\flash-komodo.ps1
```

Ou à la main :

```bash
fastboot devices
fastboot --disable-verity --disable-verification flash vbmeta vbmeta.img
fastboot flash boot        boot.img
fastboot flash vendor_boot vendor_boot.img
fastboot flash userdata    google-komodo.img
fastboot reboot
```

`vbmeta.img` est généré par le script (voir plus haut). Si tu ne l'as pas,
flashe au minimum `boot`, `vendor_boot` et `userdata` : sur ce port le
bootloader peut alors refuser de démarrer à cause de la vérification AVB.

## Après le premier boot

- Mot de passe par défaut : `147147` — **à changer immédiatement**.
- Vérifier Wi-Fi, appels, SMS, empreinte, audio (voir la page wiki du device).
- Caméras, chargeur filaire/sans-fil, eSE, UWB et LADF ne fonctionnent pas.

## Avertissements

- Port **non officiel**, non mergé dans les pmaports Nura : pas de CI, pas de
  garantie que le fork compile à un instant donné.
- Le fork peut être rebasé/cassé à tout moment par son auteur.
- Garde l'image usine Google (`komodo-cp4a.261105.040.a1-factory-*.zip`) pour
  restaurer Android en cas de problème.
