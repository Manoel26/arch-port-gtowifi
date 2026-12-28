#!/bin/bash
#──────────────────────────────────────────────────────────────────────────
# post-install.sh — pós-pacman: sudo, servicos, conflitos de rede
#──────────────────────────────────────────────────────────────────────────
set -euo pipefail

BASE="/mnt/projetos/arch-port"
R="$BASE/rootfs"

echo "=== 1. sudo: habilita %wheel ==="
sudo sed -i 's/^#\s*\(%wheel\s*ALL=(ALL:ALL)\s*ALL\)/\1/' "$R/etc/sudoers"
sudo grep -E '^\s*%wheel' "$R/etc/sudoers" | sed 's/^/  /' || { echo "ERRO: wheel nao habilitado"; exit 1; }

echo
echo "=== 2. desabilitando servicos que conflitam com NM/gadget ==="
for u in systemd-networkd.service dhcpcd.service iwd.service wpa_supplicant.service systemd-resolved.service; do
    state=$(sudo systemctl --root="$R" is-enabled "$u" 2>/dev/null || echo "nao-existe")
    if [ "$state" = "enabled" ]; then
        sudo systemctl --root="$R" disable "$u" >/dev/null 2>&1 && echo "  $u: desabilitado" || echo "  $u: falha ao desabilitar"
    else
        echo "  $u: $state"
    fi
done

echo
echo "=== 3. habilitando servicos do gtowifi/GNOME ==="
sudo systemctl --root="$R" enable \
    gdm.service \
    NetworkManager.service \
    sshd.service \
    bluetooth.service \
    systemd-timesyncd.service \
    fstrim.timer \
    gtowifi-firstboot.service \
    gtowifi-usb-gadget.service 2>&1 | sed 's/^/  /'

echo
echo "=== 4. verificacoes ==="
echo -n "  display-manager -> "; readlink "$R/etc/systemd/system/display-manager.service" || echo "AUSENTE!"
echo "  multi-user wants:"; ls "$R/etc/systemd/system/multi-user.target.wants/" 2>/dev/null | sed 's/^/    /'
echo "  sysinit wants (gtowifi):"; ls "$R/etc/systemd/system/sysinit.target.wants/" 2>/dev/null | grep gtowifi | sed 's/^/    /'
echo -n "  swapfile: "; ls -la "$R/swapfile" | awk '{print $5" bytes"}'
echo -n "  fstab swap: "; grep -c swapfile "$R/etc/fstab"
echo -n "  firmware extraction script: "; ls "$R/usr/local/sbin/gtowifi-firstboot-firmware.sh" >/dev/null 2>&1 && echo OK || echo AUSENTE
echo -n "  modulos do kernel gtowifi: "; ls -d "$R/usr/lib/modules/7.2.8-gtowifi-gbfc65082a364-dirty" >/dev/null 2>&1 && echo OK || echo AUSENTE
echo -n "  UCM2 audio: "; ls "$R/usr/share/alsa/ucm2/Samsung/gtowifi/gtowifi.conf" >/dev/null 2>&1 && echo OK || echo AUSENTE

echo
echo POST_INSTALL_OK
