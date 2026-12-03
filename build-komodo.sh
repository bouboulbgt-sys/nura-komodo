#!/usr/bin/env bash
#
# Construit une image Nura pour le Google Pixel 9 Pro XL (google-komodo)
# a partir du fork pmaports de Trijal08 (mainteneur du port).
#
# A executer sur une machine LINUX x86_64 (PAS WSL : pmbootstrap ne le
# supporte pas). Le script utilise sudo pour les chroots/mounts.
#
# Variables d'environnement (toutes optionnelles) :
#   OUT_DIR   dossier de sortie                     (defaut: ./out)
#   UI        interface graphique                   (defaut: plasma-mobile)
#   PASSWORD  mot de passe utilisateur/chiffrement  (defaut: 147147)
#   FDE       1 pour chiffrer le disque             (defaut: 0)
#   JOBS      parallelisme de compilation           (defaut: nproc)
#   TZ        fuseau horaire                        (defaut: Europe/Paris)
#   WORK      dossier de travail pmbootstrap        (defaut: ~/.local/var/pmbootstrap)
#   SRC       dossier des clones git                (defaut: ~/komodo-build-src)
#
set -euo pipefail

OUT_DIR="${OUT_DIR:-$PWD/out}"
UI="${UI:-plasma-mobile}"
PASSWORD="${PASSWORD:-147147}"
FDE="${FDE:-0}"
JOBS="${JOBS:-$(nproc)}"
TZ="${TZ:-Europe/Paris}"
WORK="${WORK:-$HOME/.local/var/pmbootstrap}"
SRC="${SRC:-$HOME/komodo-build-src}"
CONFIG="${CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/pmbootstrap_v3.cfg}"
PMAPORTS_REPO="${PMAPORTS_REPO:-https://github.com/Trijal08/pmaports.git}"
PMAPORTS_BRANCH="${PMAPORTS_BRANCH:-main}"
PMBOOTSTRAP_REPO="${PMBOOTSTRAP_REPO:-https://gitlab.nura.eco/nura/pmbootstrap.git}"

log() { printf '\n\033[1;32m==> %s\033[0m\n' "$*"; }
die() { printf '\n\033[1;31mERREUR: %s\033[0m\n' "$*" >&2; exit 1; }

[ "$(uname -s)" = "Linux" ] || die "Ce script doit tourner sur Linux."
[ "$(id -u)" -ne 0 ] || die "Ne pas lancer en root : pmbootstrap refuse. Utilise ton compte normal (sudo sera demande)."
command -v sudo >/dev/null || die "sudo est requis."

log "Installation des dependances hote"
if command -v apt-get >/dev/null; then
  command -v add-apt-repository >/dev/null && sudo add-apt-repository -y universe >/dev/null 2>&1 || true
  sudo apt-get update -qq
  sudo apt-get install -y -qq \
    git python3 openssl tar util-linux kpartx procps curl ca-certificates \
    rsync xz-utils e2fsprogs xfsprogs btrfs-progs f2fs-tools dosfstools
  # qemu-user-static / binfmt-support : noms et disponibilite variables selon
  # la version d'Ubuntu et les depots actives. On tente plusieurs variantes.
  sudo apt-get install -y -qq qemu-user-static \
    || sudo apt-get install -y -qq qemu-user \
    || true
  sudo apt-get install -y -qq binfmt-support || true
  sudo systemctl restart systemd-binfmt 2>/dev/null || true
elif command -v pacman >/dev/null; then
  sudo pacman -Sy --noconfirm --needed \
    git python openssl tar util-linux multipath-tools procps-ng curl xz \
    e2fsprogs xfsprogs btrfs-progs f2fs-tools dosfstools qemu-user-static binfmt-qemu-static
elif command -v dnf >/dev/null; then
  sudo dnf install -y \
    git python3 openssl tar util-linux kpartx procps-ng curl xz \
    e2fsprogs xfsprogs btrfs-progs f2fs-tools dosfstools qemu-user-static
elif command -v apk >/dev/null; then
  sudo apk add \
    git python3 openssl tar util-linux multipath-tools procps curl xz \
    e2fsprogs xfsprogs btrfs-progs f2fs-tools dosfstools qemu-user-static
else
  die "Distribution non geree. Installe a la main : git python3 openssl tar util-linux kpartx procps curl xz e2fsprogs xfsprogs btrfs-progs f2fs-tools dosfstools qemu-user-static"
fi

mkdir -p "$SRC" "$OUT_DIR"

log "Recuperation de pmbootstrap"
if [ ! -d "$SRC/pmbootstrap/.git" ]; then
  git clone --depth=1 "$PMBOOTSTRAP_REPO" "$SRC/pmbootstrap"
fi
PMB="$SRC/pmbootstrap/pmbootstrap.py"
chmod +x "$PMB"
"$PMB" --version

log "Recuperation du fork pmaports (Trijal08)"
if [ ! -d "$SRC/pmaports/.git" ]; then
  git clone --depth=1 --branch "$PMAPORTS_BRANCH" "$PMAPORTS_REPO" "$SRC/pmaports"
fi
# pmbootstrap exige un remote nomme correspondant a l'URL officielle.
# Le fork Trijal08 conserve ses paquets, on ajoute juste un remote "officiel".
( cd "$SRC/pmaports" && git remote add nura https://gitlab.nura.eco/nura/pmaports.git 2>/dev/null || true )
# Utiliser le channels.cfg du fork directement (evite un fetch lourd du depot
# officiel et garantit que le canal "edge" pointe bien sur la branche main).
export PMB_CHANNELS_CFG="$SRC/pmaports/channels.cfg"

log "Preparation du dossier de travail et de la config (non interactif)"
mkdir -p "$WORK"
printf '9\n' > "$WORK/version"
mkdir -p "$(dirname "$CONFIG")"
cat > "$CONFIG" <<EOF
[pmbootstrap]
aports = $SRC/pmaports
device = google-komodo
kernel = postmarketos-zumapro
ui = $UI
user = user
hostname = komodo
timezone = $TZ
locale = en_US.UTF-8
jobs = $JOBS
work = $WORK
build_pkgs_on_install = false

[providers]

[mirrors]
EOF

log "Verification de la configuration"
"$PMB" -p "$SRC/pmaports" status || true

# --- Outils hote x86_64 ---------------------------------------------------
# 1) crossdirect : la version binaire des depots (5.3.1-r1) ne contient pas le
#    correctif argv[0] present dans le fork pmaports (5.3.1-r2). Sans lui, le
#    wrapper "cc" (utilise par meson pour ses verifications) transmet a gcc un
#    argv[0] qui pointe vers /usr/lib/crossdirect, gcc ne trouve plus cc1 :
#      cc: fatal error: cannot execute 'cc1': posix_spawnp: No such file ...
#    On le reconstruit depuis le fork : le depot local fournit alors r2.
# 2) carrier-settings-tool : firmware-google-komodo est "pmb:cross-native" et
#    execute cet outil sur l'hote. Il faut donc un binaire x86_64 dans le
#    depot local, sinon l'installation des makedepends natifs echoue :
#      ERROR: unable to select packages: carrier-settings-tool (no such package)
#    Son arch="all" le rend installable des deux cotes, mais le dossier
#    packages/<canal>/x86_64 n'existe que si on y a construit quelque chose.
log "Preconstruction des outils hote x86_64 (crossdirect, carrier-settings-tool)"
"$PMB" -p "$SRC/pmaports" -j "$JOBS" build --lax --arch x86_64 \
  crossdirect \
  carrier-settings-tool
"$PMB" -p "$SRC/pmaports" index

# Le wrapper rust-qemu-linker de crossdirect pose deux problemes avec Rust :
#  - rustc passe -fuse-linker-plugin mais le chemin qemu ne trouve pas
#    liblto_plugin.so ("fatal error: '-fuse-linker-plugin', but ... not found") ;
#  - le linker utilise ne voit pas sa libdir aarch64, d'ou :
#      ld: cannot find crtbeginS.o / cannot find -lgcc
# On reecrit le wrapper pour appeler explicitement le gcc aarch64 sous qemu,
# avec un sysroot explicite, et sans plugin LTO (inutile pour Rust).
# Ce bloc vient APRES la preconstruction de crossdirect pour que "chroot
# --add crossdirect" installe la r2 du depot local (et non la r1 des miroirs),
# puis on remplace son rust-qemu-linker par notre version.
log "Correctif crossdirect (linker Rust : gcc aarch64 explicite, sans plugin LTO)"
"$PMB" -p "$SRC/pmaports" chroot --add crossdirect -- sh -c '
  f=/usr/lib/crossdirect/rust-qemu-linker
  cat > "$f" <<"EOF"
#!/bin/sh -e
# Patched by the nura-komodo CI.
LD_LIBRARY_PATH=/lib:/usr/lib exec /usr/bin/gcc --sysroot=/ "$@" -fno-use-linker-plugin
EOF
  chmod 755 "$f"
  grep -q "/usr/bin/gcc" "$f" || { echo "PATCH CROSSDIRECT NON APPLIQUE"; exit 1; }
  cat "$f"
'

# Preconstruire tous les paquets locaux en mode --lax.
# Le mode strict (defaut de 'install') zappe les buildroots apres chaque
# paquet ; cela casse la configuration crossdirect (lien
# /lib/ld-musl-x86_64.so.1) et fait echouer l'installation.
# --arch aarch64 est indispensable : sans lui, pmbootstrap choisit l'arch
# native x86_64 pour les paquets "all"/"noarch" (lpac, lpa-gtk, etc.). Or
# lpa-gtk depend du sous-paquet exynos-modem-lpa, qui n'existe qu'en aarch64 :
# la resolution echoue ("lpa-gtk: dependency not found: exynos-modem-lpa").
log "Preconstruction des paquets locaux (--lax, arch aarch64)"
"$PMB" -p "$SRC/pmaports" -j "$JOBS" build --lax --arch aarch64 \
  linux-postmarketos-zumapro \
  firmware-google-komodo \
  soc-google \
  exynos-modem \
  carrier-settings-tool \
  lpac \
  lpa-gtk \
  modemmanager-samsung-sit \
  device-google-komodo

log "Mise a jour de l'index du depot local"
"$PMB" -p "$SRC/pmaports" index

log "Construction de l'image (patience : noyau LLVM/Rust + rootfs aarch64)"
INSTALL_ARGS=(-p "$SRC/pmaports" -j "$JOBS" install --no-sshd --password "$PASSWORD")
if [ "$FDE" = "1" ]; then
  INSTALL_ARGS+=(--fde)
fi
"$PMB" "${INSTALL_ARGS[@]}"

# pmbootstrap export ne produit pas vbmeta.img : c'est le flasher qui le cree
# a la volee avec avbtool (--flags 2 = verification desactivee). On le genere
# ici pour que le flash depuis Windows soit complet. Echec non bloquant : sans
# vbmeta on peut quand meme flasher boot/vendor_boot/userdata, mais le
# bootloader peut refuser de demarrer.
log "Generation de vbmeta.img (verification desactivee)"
VBMETA_OK=0
if "$PMB" -p "$SRC/pmaports" chroot --add android-tools-avbtool -- \
    avbtool make_vbmeta_image --flags 2 --padding_size 4096 --output /vbmeta.img; then
  if [ -f "$WORK/chroot_native/vbmeta.img" ]; then
    VBMETA_OK=1
  fi
fi

log "Export des artefacts"
"$PMB" -p "$SRC/pmaports" export
EXPORT_DIR=""
for c in \
  "/tmp/postmarketOS-export" \
  "$WORK/export" \
  "$HOME/.local/var/pmbootstrap/export" \
  "${XDG_CACHE_HOME:-$HOME/.cache}/pmbootstrap/export"; do
  if [ -d "$c" ]; then EXPORT_DIR="$c"; break; fi
done
[ -n "$EXPORT_DIR" ] || die "Dossier d'export introuvable."
log "Dossier d'export : $EXPORT_DIR"

# pmbootstrap export cree aussi un dossier "dtbs/" : un "cp" sans -r echoue
# dessus et, avec set -e, interrompt tout le script (c'etait la panne du run
# 47180554107, alors que l'image etait deja construite).
shopt -s nullglob
copied=0
for f in "$EXPORT_DIR"/*; do
  if [ -d "$f" ]; then
    cp -Lrv "$f" "$OUT_DIR"/
  elif [ -e "$f" ]; then
    cp -Lv "$f" "$OUT_DIR"/
    copied=$((copied + 1))
  fi
done
[ "$copied" -gt 0 ] || die "Aucun fichier exporte."

# vbmeta.img est genere hors de EXPORT_DIR (dans le chroot natif).
if [ "$VBMETA_OK" = "1" ]; then
  cp -Lv "$WORK/chroot_native/vbmeta.img" "$OUT_DIR/vbmeta.img"
else
  log "ATTENTION: vbmeta.img non generee ; flash optionnel a faire a la main"
fi

log "Termine"
ls -lh "$OUT_DIR"
cat <<EOF

Artefacts dans : $OUT_DIR
  - boot.img   -> noyau + initramfs  (fastboot flash boot)
  - *.img      -> image rootfs       (fastboot flash userdata)

Mot de passe par defaut : $PASSWORD  (a changer immediatement apres le 1er boot)
EOF
