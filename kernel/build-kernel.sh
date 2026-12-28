#!/usr/bin/env bash
#──────────────────────────────────────────────────────────────────────────
# build-kernel.sh — recompila o kernel do SM-T290 (gtowifi) do zero.
#
# Receita: a do void-on-gtowifi (scripts/build-kernel.sh de Kerem4838) MAIS
# a correção do painel ILI9881C deste projeto:
#   1. base: yarons/linux_msm89x7, branch gtowifi/android-7.2.8-r21
#      (commit usado: bfc65082a364 — "drm/msm/dsi: Use div64_u64()...")
#   2. patches do void-on-gtowifi: 0001 (driver painel JD9367),
#      0002 (dts: ramoops lk2nd + venus + compatible jd9367), 0003 (PM QoS)
#   3. CORREÇÃO DESTA PROJETO (tela preta nas unidades ILI9881C):
#      - config gtowifi_debian-ili9881c.config: habilita OS DOIS drivers
#        (ILI9881C_LD=y + JD9367_TXD=y)
#      - dts: compatible volta para "samsung,gtowifi-ili9881c-ld"
#      Resultado: kernel.release idêntico ao do Void
#      (7.2.8-gtowifi-gbfc65082a364-dirty) → /lib/modules existentes
#      continuam válidos.
#
# Requisitos: git, gcc/aarch64-linux-gnu- (cross), make, flex, bison,
#             libssl-dev, bc
#   (Debian/Ubuntu: sudo apt-get install git build-essential
#    gcc-aarch64-linux-gnu make flex bison libssl-dev bc)
#
# Uso:
#   bash build-kernel.sh                 # build completo (Image + dtb + modules)
#   LINUX_DIR=/caminho bash build-kernel.sh   # usar árvore já clonada/patcheada
#
# Saída:
#   kernel/build/kernel-out/arch/arm64/boot/Image
#   kernel/build/kernel-out/arch/arm64/boot/dts/qcom/sdm429-samsung-gtowifi.dtb
#   kernel/build/kernel-modules/lib/modules/<release>/
#──────────────────────────────────────────────────────────────────────────
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="${BUILD_DIR:-$HERE/build}"
LINUX_DIR="${LINUX_DIR:-$BUILD_DIR/linux}"
KBUILD_DIR="$BUILD_DIR/kernel-out"
MOD_DIR="$BUILD_DIR/kernel-modules"
BRANCH="gtowifi/android-7.2.8-r21"
JOBS="${JOBS:-$(nproc)}"

mkdir -p "$BUILD_DIR"

if [ ! -d "$LINUX_DIR/.git" ]; then
    echo "[*] Clonando yarons/linux_msm89x7 ($BRANCH)..."
    git clone --depth 50 --single-branch -b "$BRANCH" \
        https://github.com/yarons/linux_msm89x7.git "$LINUX_DIR"
fi

cd "$LINUX_DIR"
if [ ! -f .archport_patched ]; then
    echo "[*] Aplicando patches do void-on-gtowifi (JD9367 + ramoops/venus + PM QoS)..."
    cp "$HERE/patches/panel-samsung-gtowifi-jd9367-txd.c" \
       drivers/gpu/drm/panel/msm89x7-generated/panel-samsung-gtowifi-jd9367-txd.c
    git apply "$HERE/patches/0001-drm-panel-add-samsung-gtowifi-jd9367-txd.patch"
    git apply "$HERE/patches/0002-arm64-dts-qcom-sdm429-samsung-gtowifi-jd9367-ramoops-venus.patch"
    git apply "$HERE/patches/0003-PM-QoS-gtowifi-hold-2000us-runtime-cpu-latency.patch"

    echo "[*] Correção ILI9881C: config com OS DOIS painéis + dts ili9881c-ld..."
    cp "$HERE/configs/gtowifi_debian-ili9881c.config" \
       arch/arm64/configs/gtowifi_debian.config
    sed -i 's/compatible = "samsung,gtowifi-jd9367-txd";/compatible = "samsung,gtowifi-ili9881c-ld";/' \
        arch/arm64/boot/dts/qcom/sdm429-samsung-gtowifi.dts
    touch .archport_patched
fi

echo "[*] Configurando kernel..."
mkdir -p "$KBUILD_DIR"
make -C "$LINUX_DIR" O="$KBUILD_DIR" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
    msm8916_defconfig pmos.config gtowifi_debian.config

echo "[*] Compilando Image + DTB + modules (-j$JOBS)..."
make -C "$LINUX_DIR" O="$KBUILD_DIR" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
    -j"$JOBS" Image Image.gz qcom/sdm429-samsung-gtowifi.dtb modules

echo "[*] modules_install..."
rm -rf "$MOD_DIR"
mkdir -p "$MOD_DIR"
make -C "$LINUX_DIR" O="$KBUILD_DIR" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
    INSTALL_MOD_PATH="$MOD_DIR" INSTALL_MOD_STRIP=1 modules_install

KVER="$(make -C "$LINUX_DIR" O="$KBUILD_DIR" ARCH=arm64 kernelrelease)"
echo
echo "[+] Kernel compilado (release: $KVER — deve ser 7.2.8-gtowifi-gbfc65082a364-dirty):"
echo "    Image: $KBUILD_DIR/arch/arm64/boot/Image"
echo "    DTB:   $KBUILD_DIR/arch/arm64/boot/dts/qcom/sdm429-samsung-gtowifi.dtb"
echo "    Módulos: $MOD_DIR/lib/modules/$KVER"
echo
echo " Conferência rápida (ambos os drivers no Image):"
grep -c 'gtowifi-ili9881c-ld\|gtowifi-jd9367-txd' \
    "$KBUILD_DIR/.config" >/dev/null 2>&1 || true
strings "$KBUILD_DIR/arch/arm64/boot/Image" | grep -o 'panel-samsung-gtowifi-[a-z0-9-]*' | sort -u | sed 's/^/    /' || true
echo " DTB compatible:"
strings "$KBUILD_DIR/arch/arm64/boot/dts/qcom/sdm429-samsung-gtowifi.dtb" | grep -o 'samsung,gtowifi-[a-z0-9-]*' | sort -u | sed 's/^/    /' || true
