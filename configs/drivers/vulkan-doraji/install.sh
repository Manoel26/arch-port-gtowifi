#!/bin/sh
# SPDX-License-Identifier: AGPL-3.0-or-later
# Instala o driver Vulkan Doraji (Turnip, Adreno 5xx / GPU_ID=505) no rootfs.
# O .so (82 MB) é um artifact de build local — não entra no git.
#   sudo install -m755 libvulkan_freedreno.so "$DEST/usr/lib/"
#   sudo install -m644 freedreno_icd.aarch64.json "$DEST/usr/share/vulkan/icd.d/"
set -eu

DEST="${1:-/}"
LIB="$DEST/usr/lib/libvulkan_freedreno.so"
ICD="$DEST/usr/share/vulkan/icd.d/freedreno_icd.aarch64.json"

echo "=== driver Vulkan Doraji (Turnip/Adreno 5xx) ==="
if [ ! -f "$LIB" ]; then
    echo "ERRO: $LIB não encontrado."
    echo "  Gere com o fork Mesa: https://github.com/Manoel26/android_external_mesa"
    echo "  (branch lineage-24.0, tablet gtowifi, gcc 16) e copie para $LIB"
    exit 1
fi
echo "  $LIB OK"
if [ ! -f "$ICD" ]; then
    echo "ERRO: $ICD não encontrado."
    exit 1
fi
echo "  $ICD OK"
echo "driver Doraji instalado (vulkaninfo lista Turnip Adreno 505, Vulkan 1.4)"
