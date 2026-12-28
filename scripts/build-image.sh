#!/bin/bash
#──────────────────────────────────────────────────────────────────────────
# build-image.sh — gera o arch-rootfs.img (ext4) a partir do rootfs montado
# Tamanho: usado*1.15 + 1GB (partição userdata = 23439 MB; o resize no
# primeiro boot do tablet ocupa o resto).
#──────────────────────────────────────────────────────────────────────────
set -euo pipefail

BASE="/mnt/projetos/arch-port"
# ROOTFS/IMAGE permitem build de variantes (ex.: build-pshell.sh):
#   sudo ROOTFS=$BASE/rootfs-pshell IMAGE=$BASE/arch-rootfs-pshell.img bash build-image.sh
R="${ROOTFS:-$BASE/rootfs}"
IMG="${IMAGE:-$BASE/arch-rootfs.img}"

echo "=== 1. desmontando pseudofs ==="
for d in dev proc sys; do
    if mountpoint -q "$R/$d"; then sudo umount "$R/$d" && echo "  $d desmontado"; fi
done

echo "=== 2. limpando cache pacman ==="
sudo rm -rf "$R/var/cache/pacman/pkg/"*
echo "  ok"

echo "=== 3. calculando tamanho ==="
USED_K=$(sudo du -sk "$R" | awk '{print $1}')
SIZE_K=$(( USED_K * 115 / 100 + 1048576 ))   # +15% + 1 GB de folga
MAX_K=$(( 22 * 1024 * 1024 ))                 # limite: partição de 23439 MB
if [ "$SIZE_K" -gt "$MAX_K" ]; then SIZE_K=$MAX_K; fi
echo "  rootfs: $((USED_K/1024)) MB  ->  imagem: $((SIZE_K/1024)) MB"

echo "=== 4. criando imagem ext4 ==="
rm -f "$IMG"
truncate -s $((SIZE_K * 1024)) "$IMG"
sudo mke2fs -q -F -t ext4 -b 4096 -L gtowifi-arch -d "$R" "$IMG"

echo "=== 5. verificando ==="
echo "--- e2fsck:"
e2fsck -fn "$IMG" 2>&1 | tail -3
echo "--- raiz:"
debugfs -R 'ls -l /' "$IMG" 2>/dev/null | grep -v '^$' | sed 's/^/    /'
echo "--- swapfile (deve ter 2 GiB):"
debugfs -R 'stat /swapfile' "$IMG" 2>/dev/null | grep -E 'Inode|Size|Mode' | head -3 | sed 's/^/    /'
echo "--- fstab:"
debugfs -R 'cat /etc/fstab' "$IMG" 2>/dev/null | sed 's/^/    /'
echo "--- units gtowifi:"
debugfs -R 'ls -l /etc/systemd/system' "$IMG" 2>/dev/null | grep gtowifi | sed 's/^/    /'
echo "--- modulos:"
debugfs -R 'ls -l /usr/lib/modules' "$IMG" 2>/dev/null | sed 's/^/    /'
echo "--- servicos habilitados:"
debugfs -R 'ls -l /etc/systemd/system/multi-user.target.wants' "$IMG" 2>/dev/null | sed 's/^/    /'
debugfs -R 'ls -l /etc/systemd/system/display-manager.service' "$IMG" 2>/dev/null | sed 's/^/    /'

echo
echo "=== md5 / tamanho / disco ==="
md5sum "$IMG"
du -h "$IMG"
df -h / | tail -1
echo IMAGE_BUILD_OK
