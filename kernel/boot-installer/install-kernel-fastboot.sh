#!/usr/bin/env bash
#──────────────────────────────────────────────────────────────────────────
# install-kernel-fastboot.sh
#
# Instala o kernel do SM-T290 (gtowifi) via lk2nd fastboot, na partição
# CACHE (a mesma onde vive o /boot com extlinux.conf + Image + dtbs).
#
# Uso:
#   ./install-kernel-fastboot.sh              instala o kernel ILI9881C (novo)
#   ./install-kernel-fastboot.sh --revert     volta para o kernel JD9367 (original)
#   ./install-kernel-fastboot.sh --build-only só gera a imagem .img (não flasha)
#   ./install-kernel-fastboot.sh --help
#
# Como entrar no lk2nd fastboot:
#   - Reinicie o tablet (ex.: sudo reboot) e SEGURE o botão de volume
#     PRA BAIXO (Vol-) durante o boot até aparecer o lk2nd fastboot; ou
#   - Desligue (segure o botão de ligar ~15s) e ligue segurando Vol-.
#
# Requisitos no PC: fastboot, mke2fs/debugfs/e2fsck (e2fsprogs), truncate.
#
# Segurança:
#   - Verifica md5 de todos os arquivos antes de montar a imagem.
#   - Cada imagem é autocontida: traz o kernel do OUTRO painel como
#     fallback no extlinux, então dá para reverter sem PC/SSH.
#   - A partição BOOT (lk2nd) não é tocada; se algo falhar no meio do
#     flash, refaça com heimdall (README do void-on-gtowifi).
#──────────────────────────────────────────────────────────────────────────
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FS_SIZE=125784064            # bytes: mesmo tamanho do filesystem original do cache
MODE="ili9881c"
DO_FLASH=1

usage() { sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; }

for arg in "$@"; do
    case "$arg" in
        --revert)      MODE="jd9367" ;;
        --build-only)  DO_FLASH=0 ;;
        -h|--help)     usage; exit 0 ;;
        *) echo "ERRO: opção desconhecida: $arg (use --help)"; exit 1 ;;
    esac
done

SRC="$DIR/files-$MODE"
IMG="$DIR/arch-boot-cache-$MODE.img"

echo "==> Variante: $MODE  (fonte: files-$MODE/)"
[ -d "$SRC" ] || { echo "ERRO: pasta $SRC não encontrada"; exit 1; }

echo "==> [1/5] Verificando integridade (md5sums.txt)"
( cd "$SRC" && md5sum -c md5sums.txt )

echo "==> [2/5] Criando imagem ext2 de $FS_SIZE bytes"
rm -f "$IMG"
truncate -s "$FS_SIZE" "$IMG"
mke2fs -q -F -t ext2 -b 4096 -d "$SRC" "$IMG"

echo "==> [3/5] Conferindo o filesystem (e2fsck -fn) e o conteúdo"
e2fsck -fn "$IMG" | tail -2 || true
echo "    raiz:";        debugfs -R 'ls -l /'      "$IMG" 2>/dev/null | grep -v '^$' || true
echo "    dtbs:";       debugfs -R 'ls -l /dtbs'  "$IMG" 2>/dev/null | grep -v '^$' || true
echo "    extlinux:";   debugfs -R 'ls -l /extlinux' "$IMG" 2>/dev/null | grep -v '^$' || true

echo "==> [4/5] Conferindo o /Image dentro da imagem (deve bater com o md5 acima)"
TMPX="$(mktemp)"
trap 'rm -f "$TMPX"' EXIT
debugfs -R "dump /Image $TMPX" "$IMG" 2>/dev/null
md5sum "$TMPX" | awk '{print "    md5 extraido: "$1}'
md5sum "$SRC/Image" | awk '{print "    md5 original: "$1}'
EXTRACTED="$(md5sum "$TMPX" | awk '{print $1}')"
ORIGINAL="$(md5sum "$SRC/Image" | awk '{print $1}')"
[ "$EXTRACTED" = "$ORIGINAL" ] || { echo "ERRO: md5 não bate!"; exit 1; }
echo "    OK - imagem íntegra"
echo "    Imagem gerada: $IMG ($(du -h "$IMG" | cut -f1) usados em disco)"

if [ "$DO_FLASH" = "0" ]; then
    echo "==> Modo --build-only: nada foi flashado."
    exit 0
fi

echo "==> [5/5] Flash via fastboot"
command -v fastboot >/dev/null || { echo "ERRO: fastboot não instalado. sudo apt-get install fastboot"; exit 1; }

FB="fastboot"
echo "    Aguardando o dispositivo em lk2nd fastboot (até 120s)..."
echo "    >> Segure Vol- durante o boot até aparecer o lk2nd fastboot <<"
FOUND=""
for i in $(seq 1 120); do
    if fastboot devices 2>/dev/null | grep -q 'fastboot$'; then
        FOUND="1"; break
    fi
    if [ "$i" = "10" ] || [ "$i" = "40" ]; then
        # tenta com sudo (regra udev ausente)
        if sudo -n fastboot devices 2>/dev/null | grep -q 'fastboot$'; then
            FB="sudo fastboot"; FOUND="1"; break
        fi
        echo "    ... ainda aguardando (se nada aparecer, rode com sudo ou adicione regras udev)"
    fi
    sleep 1
done
[ -n "$FOUND" ] || { echo "ERRO: dispositivo fastboot não encontrado."; exit 1; }

echo "    Dispositivo encontrado:"
$FB devices

echo "    Flashando partição CACHE com $IMG ..."
$FB flash cache "$IMG"

echo "    Reiniciando o tablet..."
$FB reboot || true

echo ""
echo "✓ Pronto! O tablet vai reiniciar. Com a variante $MODE:"
if [ "$MODE" = "ili9881c" ]; then
    echo "  - A tela deve LIGAR (painel ILI9881C) e subir o GNOME/GDM."
    echo "  - Se precisar reverter: entre no lk2nd fastboot e rode:"
    echo "        ./install-kernel-fastboot.sh --revert"
else
    echo "  - Volta ao kernel original JD9367 (tela preta, como era antes)."
    echo "  - Para reativar a tela: ./install-kernel-fastboot.sh"
fi
echo "  - Também dá para trocar pelo menu do lk2nd (fallback no extlinux)."
