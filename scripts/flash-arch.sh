#!/bin/bash
#──────────────────────────────────────────────────────────────────────────
# flash-arch.sh — flasha o rootfs Arch no SM-T290 via lk2nd fastboot
#
# Como entrar no lk2nd fastboot:
#   - Reinicie o tablet (ou desligue segurando o botão ~15s) e SEGURE
#     VOL− (volume pra baixo) durante o boot até aparecer o texto do
#     lk2nd fastboot (tela branca com letras).
#
# Uso:
#   ./flash-arch.sh            # espera o device, flasha userdata, reinicia
#   ./flash-arch.sh --check    # só verifica a imagem, não flasha
#──────────────────────────────────────────────────────────────────────────
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IMG="$DIR/../arch-rootfs.img"

[ -f "$IMG" ] || { echo "ERRO: imagem nao encontrada: $IMG"; exit 1; }
command -v fastboot >/dev/null || { echo "ERRO: fastboot nao instalado (sudo apt-get install fastboot)"; exit 1; }

echo "==> Verificando imagem ($(du -h "$IMG" | cut -f1))..."
e2fsck -fn "$IMG" 2>&1 | tail -2 || true

if [ "${1:-}" = "--check" ]; then
    echo "==> Modo --check: nada foi flashado."
    exit 0
fi

echo "==> Aguardando lk2nd fastboot (até 180s)..."
echo "    >> SEGURE Vol− durante o boot até aparecer o lk2nd fastboot <<"
FB=fastboot
FOUND=""
for i in $(seq 1 180); do
    if fastboot devices 2>/dev/null | grep -q 'fastboot$'; then FOUND=1; break; fi
    if [ "$i" = "20" ] || [ "$i" = "60" ]; then
        if sudo -n fastboot devices 2>/dev/null | grep -q 'fastboot$'; then FB="sudo fastboot"; FOUND=1; break; fi
        echo "    ... ainda aguardando (se nada aparecer, rode com sudo)"
    fi
    sleep 1
done
[ -n "$FOUND" ] || { echo "ERRO: dispositivo fastboot nao encontrado."; exit 1; }

echo "==> Dispositivo encontrado:"
$FB devices

echo "==> FLASHANDO partição USERDATA — NAO desconecte o USB!"
$FB flash userdata "$IMG"

echo "==> Reiniciando o tablet..."
$FB reboot || true

echo
echo "✓ Pronto! No primeiro boot o Arch vai:"
echo "   1. extrair o firmware Qualcomm dos partitions eMMC (gtowifi-firstboot)"
echo "   2. redimensionar o rootfs para a partição toda (23,4 GB)"
echo "   3. subir o GDM/GNOME com a tela ILI9881C (kernel ja instalado)"
echo
echo "   Login : alarm / alarm   (root: alarm)"
echo "   WiFi  : nenhuma rede salva (conecte em Config. -> WiFi)"
echo "   SSH   : ssh alarm@<ip-do-tablet>"
echo "   Swap  : 2 GB (/swapfile, via fstab)"
