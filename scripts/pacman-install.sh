#!/bin/bash
#──────────────────────────────────────────────────────────────────────────
# pacman-install.sh — instala GNOME + stack completo no rootfs via chroot
# (qemu-aarch64 via binfmt). Precisa de /dev /proc /sys montados.
#──────────────────────────────────────────────────────────────────────────
set -euo pipefail

BASE="/mnt/projetos/arch-port"
R="$BASE/rootfs"

echo "=== montando pseudofs p/ chroot ==="
# /proc: SEMPRE bind do host — o proc que ja existia no rootfs mostrava um
# mountinfo truncado (3 entradas), quebrando a deteccao de mountpoint do
# pacman ("cachedir" / "espaco livre").
for d in dev sys; do
    mountpoint -q "$R/$d" || sudo mount --bind "/$d" "$R/$d"
done
if mountpoint -q "$R/proc"; then sudo umount "$R/proc"; fi
sudo mount --bind /proc "$R/proc"
echo "montados: $(mountpoint "$R/dev" >/dev/null && echo dev) $(mountpoint "$R/proc" >/dev/null && echo proc) $(mountpoint "$R/sys" >/dev/null && echo sys)"
echo "mountinfo no chroot: $(sudo chroot "$R" sh -c 'wc -l < /proc/self/mountinfo') linhas (esperado ~60)"

# /etc/mtab: DENTRO do chroot /proc/self/mounts so lista os mounts abaixo do
# root do processo (sem a raiz "/"), e o libalpm falha em determinar o
# mountpoint do cachedir. /proc/1/mounts (init = raiz /) traz a visao completa
# e tambem funciona no dispositivo (mesmo namespace do systemd).
sudo ln -sfn /proc/1/mounts "$R/etc/mtab"
echo "mtab: $(sudo readlink "$R/etc/mtab")"

echo "=== pacman-key ==="
sudo chroot "$R" /usr/bin/pacman-key --init 2>&1 | tail -2 || true
sudo chroot "$R" /usr/bin/pacman-key --populate archlinuxarm 2>&1 | tail -4 || true

echo "=== ajustando pacman.conf (kernel sem CONFIG_SECURITY_LANDLOCK) ==="
if ! sudo grep -qE '^\s*DisableSandbox\s*$' "$R/etc/pacman.conf"; then
    sudo sed -i 's/^#\?\s*DownloadUser\s*=.*/#&/' "$R/etc/pacman.conf"   # comenta DownloadUser se existir
    sudo awk 'BEGIN{done=0}
        /^\[options\]/ && !done {print; print "# gtowifi: kernel mainline sem CONFIG_SECURITY_LANDLOCK (e builds"; print "# cross via qemu-user nao repassam syscalls landlock) -> sem sandbox"; print "DisableSandbox"; done=1; next}
        {print}' "$R/etc/pacman.conf" > /tmp/pacman.conf.new
    sudo cp /tmp/pacman.conf.new "$R/etc/pacman.conf"
fi
# gnome-books/gnome-boxes exigem webkit2gtk (4.0) -> libsoup, inexistente no ALARM
if ! sudo grep -qE '^\s*IgnorePkg\s*=' "$R/etc/pacman.conf"; then
    sudo awk 'BEGIN{done=0}
        /^\[options\]/ && !done {print; print "# ALARM: webkit2gtk 4.0 requer \"libsoup\" (repo so tem libsoup3) -> ininstalaveis"; print "IgnorePkg = gnome-books gnome-boxes"; done=1; next}
        {print}' "$R/etc/pacman.conf" > /tmp/pacman.conf.ig
    sudo cp /tmp/pacman.conf.ig "$R/etc/pacman.conf"
fi
sudo grep -nE 'DisableSandbox|IgnorePkg|DownloadUser' "$R/etc/pacman.conf" | sed 's/^/  /'

echo "=== atualizando base + instalando GNOME/stack (pode demorar) ==="
# Monta a lista explicita do grupo gnome (IgnorePkg nao filtra membros de
# grupo na resolucao de dependencias) — exclui os ininstalaveis no ALARM:
#   gnome-books / gnome-boxes -> webkit2gtk(4.0) -> "libsoup" inexistente
GROUP_PKGS=$(sudo chroot "$R" pacman -Sg gnome 2>/dev/null | awk '$1=="gnome"{print $2}' \
    | grep -vE '^(gnome-books|gnome-boxes)$' | tr '\n' ' ')
echo "  grupo gnome: $(echo $GROUP_PKGS | wc -w) pacotes (excluidos: gnome-books gnome-boxes)"

EXPLICIT="gdm networkmanager wpa_supplicant openssh sudo dnsmasq \
    pipewire pipewire-alsa pipewire-pulse pipewire-jack wireplumber \
    mesa xf86-video-freedreno xorg-xwayland \
    noto-fonts noto-fonts-cjk noto-fonts-emoji \
    onboard udisks2 e2fsprogs bluez bluez-utils"

echo "=== dry-run de resolucao ==="
RESOLVE_ERR=$(sudo chroot "$R" /usr/bin/pacman -S --print --noconfirm --disable-sandbox \
    $GROUP_PKGS $EXPLICIT 2>&1 >/dev/null | grep -c "não foi possível satisfazer" || true)
if [ "$RESOLVE_ERR" != "0" ]; then
    echo "ERRO: dependencias nao resolvidas ($RESOLVE_ERR):"
    sudo chroot "$R" /usr/bin/pacman -S --print --noconfirm --disable-sandbox \
        $GROUP_PKGS $EXPLICIT 2>&1 >/dev/null | head -10
    exit 1
fi
echo "  resolucao OK ✓"

sudo chroot "$R" /usr/bin/pacman -Syu --noconfirm --needed --disable-sandbox \
    $GROUP_PKGS $EXPLICIT \
    2>&1 | tail -35

echo
echo "=== verificacoes pos-install ==="
sudo chroot "$R" /usr/bin/pacman -Q gnome gdm networkmanager openssh sudo dnsmasq pipewire mesa e2fsprogs 2>&1 | sed 's/^/  /' || true
ls "$R/usr/lib/systemd/system/gdm.service" && echo "  gdm.service OK"
ls "$R/usr/lib/systemd/system/NetworkManager.service" && echo "  NetworkManager OK"
ls "$R/usr/lib/systemd/system/sshd.service" && echo "  sshd OK"
ls "$R/usr/lib/systemd/system/dnsmasq.service" 2>/dev/null || echo "  dnsmasq: sem unit do sistema (usamos a nossa)"

echo PACMAN_DONE
