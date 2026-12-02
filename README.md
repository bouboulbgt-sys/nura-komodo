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

1. `pmbootstrap build --lax --arch aarch64` préconstruit **tous** les paquets
   locaux (noyau, firmwares, soc-google, modem, device…) sans zapper les
   buildroots. L'option `--arch aarch64` est obligatoire : sans elle,
   pmbootstrap compile les paquets `all`/`noarch` (lpac, lpa-gtk…) pour
   l'architecture native x86_64, et la dépendance `exynos-modem-lpa` (aarch64
   uniquement) n'est plus résolue.
2. `pmbootstrap install` tourne avec `build_pkgs_on_install = false` : il ne
   relance aucun build et se contente d'installer les paquets déjà compilés
   (dépôt local réindexé par `pmbootstrap index`).

## Flasher sur le téléphone

Prérequis : bootloader déverrouillé (`fastboot flashing unlock`), `adb` et
`fastboot` installés, téléphone en mode fastboot (Volume bas + Power).

```bash
fastboot devices
fastboot flash boot      boot.img
fastboot flash userdata  google-komodo.img
fastboot reboot
```

> Le nom exact de l'image rootfs peut varier : utilise le fichier `*.img`
> présent dans `out/` (autre que `boot.img`).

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
