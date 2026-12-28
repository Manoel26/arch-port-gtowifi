#!/bin/bash
#──────────────────────────────────────────────────────────────────────────
# build-umtprd.sh — compila o umtprd (uMTP-Responder 1.8.1), o daemon MTP
# usado pelo File transfer (configs/sbin/gtowifi-mtp). Não está nos repos do
# Arch Linux ARM; cross-compiler nativo do Ubuntu/Debian:
#
#   sudo apt install gcc-aarch64-linux-gnu
#   sh scripts/build-umtprd.sh          # gera configs/bin/umtprd (aarch64)
#
# Nativo no próprio tablet (sem cross):
#   pacman -S base-devel git && sh scripts/build-umtprd.sh --native
#──────────────────────────────────────────────────────────────────────────
set -euo pipefail

BASE="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$BASE/configs/bin/umtprd"
VER=1.8.1
SRC="/tmp/opencode/umtprd/uMTP-Responder-umtprd-$VER"

mkdir -p /tmp/opencode/umtprd
if [ ! -d "$SRC" ]; then
    curl -sL -o /tmp/opencode/umtprd/src.tar.gz \
        "https://github.com/viveris/uMTP-Responder/archive/refs/tags/umtprd-$VER.tar.gz"
    tar xzf /tmp/opencode/umtprd/src.tar.gz -C /tmp/opencode/umtprd
fi

cd "$SRC"
if [ "${1:-}" = --native ]; then
    make clean 2>/dev/null || true
    make -j"$(nproc)"
else
    make clean 2>/dev/null || true
    make CC=aarch64-linux-gnu-gcc -j"$(nproc)"
fi

install -m755 umtprd "$OUT"
file "$OUT"
echo "ok: $OUT"
