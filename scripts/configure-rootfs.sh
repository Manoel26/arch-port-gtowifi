#!/bin/bash
#──────────────────────────────────────────────────────────────────────────
# configure-rootfs.sh — configura o rootfs Arch Linux ARM para o SM-T290
# (port do overlay void-on-gtowifi para systemd + configs base + swap 2 GB)
# Rodar com sudo disponível sem senha.
#──────────────────────────────────────────────────────────────────────────
set -euo pipefail

BASE="/mnt/projetos/arch-port"
R="$BASE/rootfs"
VOID="/tmp/opencode/gtowifi/build/void/overlay"
CFG="$BASE/configs"

step() { echo; echo "=== $* ==="; }

#──────────────────────────────────────────────────────────────────────────
step "1. copiando overlay do Void (scripts/configs de hardware)"
#──────────────────────────────────────────────────────────────────────────
sudo mkdir -p "$R/usr/local/sbin" "$R/usr/local/bin" \
    "$R/usr/share/alsa" "$R/etc/wireplumber/wireplumber.conf.d" \
    "$R/etc/NetworkManager/conf.d" "$R/etc/NetworkManager/system-connections" \
    "$R/etc/udev/rules.d" "$R/etc/ssh/sshd_config.d" \
    "$R/etc/X11/xorg.conf.d" "$R/etc/modules-load.d" \
    "$R/etc/xdg/autostart" "$R/etc/systemd/system" \
    "$R/etc/systemd/logind.conf.d" "$R/etc/systemd/sleep.conf.d" \
    "$R/var/log/journal"

# scripts (firstboot firmware + gadget usb + utilitarios)
sudo cp "$VOID/usr/local/sbin/gtowifi-firstboot-firmware.sh" "$R/usr/local/sbin/"
sudo cp "$CFG/sbin/gtowifi-usb-gadget.sh"                    "$R/usr/local/sbin/"
sudo cp "$VOID/usr/local/bin/gtowifi-touch-sync"              "$R/usr/local/bin/"
sudo cp "$VOID/usr/local/bin/gtowifi-vol"                     "$R/usr/local/bin/"
sudo cp "$VOID/usr/local/bin/rotate-screen"                   "$R/usr/local/bin/"
sudo chmod 755 "$R/usr/local/sbin/"*.sh "$R/usr/local/bin/"*

# audio UCM2 + wireplumber
sudo cp -a "$VOID/usr/share/alsa/ucm2" "$R/usr/share/alsa/"
sudo cp "$VOID/etc/wireplumber/wireplumber.conf.d/51-gtowifi-alsa.conf" \
    "$R/etc/wireplumber/wireplumber.conf.d/"

# networkmanager (usb0 unmanaged + wifi sem powersave)
sudo cp "$VOID/etc/NetworkManager/conf.d/99-unmanaged-usb0.conf" \
       "$VOID/etc/NetworkManager/conf.d/99-wifi-powersave-off.conf" \
    "$R/etc/NetworkManager/conf.d/"

# udev (esconde particoes eMMC do udisks2, monta cartao externo), sshd, xorg, modulos, autostart
sudo cp "$VOID/etc/udev/rules.d/99-gtowifi-hide-emmc-partitions.rules" "$R/etc/udev/rules.d/"
sudo cp "$CFG/udev/98-gtowifi-automount.rules"                         "$R/etc/udev/rules.d/"
sudo install -m755 "$CFG/bin/gtowifi-automount" "$CFG/bin/gtowifi-desmontar" "$R/usr/local/bin/"
# File transfer (MTP): daemon + switch script + sudoers do Settings
sudo install -m755 "$CFG/bin/umtprd" "$R/usr/local/bin/"
sudo install -m755 "$CFG/sbin/gtowifi-mtp" "$R/usr/local/sbin/"
sudo install -Dm440 "$CFG/sudoers/gtowifi-mtp" "$R/etc/sudoers.d/gtowifi-mtp"
# umtprd é GPLv3 (uMTP-Responder de viveris): a licença vai junto
sudo install -Dm644 "$CFG/bin/umtprd.LICENSE" "$R/usr/share/licenses/umtprd/LICENSE"
sudo install -m644 "$CFG/systemd/gtowifi-automount@.service" "$CFG/systemd/gtowifi-desmontar@.service" "$CFG/systemd/obexd-gtowifi.service" "$R/etc/systemd/system/"
sudo cp "$VOID/etc/ssh/sshd_config.d/99-gtowifi.conf"                  "$R/etc/ssh/sshd_config.d/"
sudo cp "$VOID/etc/X11/xorg.conf.d/99-gtowifi-landscape.conf"          "$R/etc/X11/xorg.conf.d/"
sudo cp "$VOID/etc/modules-load.d/gtowifi.conf"                        "$R/etc/modules-load.d/"
sudo cp "$VOID/etc/xdg/autostart/gtowifi-touch-sync.desktop"           "$R/etc/xdg/autostart/"
sudo cp "$VOID/etc/xdg/autostart/onboard-autostart.desktop"            "$R/etc/xdg/autostart/"

# logind/sleep do elogind -> drop-ins do systemd-logind (mesmo formato)
sudo cp "$VOID/etc/elogind/logind.conf.d/99-gtowifi-power.conf"   "$R/etc/systemd/logind.conf.d/"
sudo cp "$VOID/etc/elogind/sleep.conf.d/99-gtowifi-s2idle.conf"   "$R/etc/systemd/sleep.conf.d/"
echo "OK overlay"

#──────────────────────────────────────────────────────────────────────────
step "2. scripts firstboot (firmware + resize) portados p/ systemd"
#──────────────────────────────────────────────────────────────────────────
sudo tee "$R/usr/local/sbin/gtowifi-firstboot.sh" >/dev/null <<'EOF'
#!/bin/sh
# Port do 90-gtowifi-firstboot.sh (runit) do void-on-gtowifi:
# 1) extrai firmware Qualcomm (wcnss/adsp/venus/modem) dos partitions eMMC
# 2) redimensiona /dev/mmcblk0p69 para ocupar a partição inteira (23,4 GB)
set -e
/usr/local/sbin/gtowifi-firstboot-firmware.sh || true
if [ ! -f /var/lib/gtowifi-resized ] && [ -b /dev/mmcblk0p69 ]; then
    resize2fs /dev/mmcblk0p69 >/dev/null 2>&1 && touch /var/lib/gtowifi-resized || true
fi
touch /var/lib/gtowifi-firstboot-done
EOF
sudo chmod 755 "$R/usr/local/sbin/gtowifi-firstboot.sh"

# wrapper de servico do gadget (setup + dnsmasq em foreground)
sudo tee "$R/usr/local/sbin/gtowifi-usb-gadget-service.sh" >/dev/null <<'EOF'
#!/bin/sh
# Port do /etc/sv/gtowifi-usb-gadget/run (runit) do void-on-gtowifi
/usr/local/sbin/gtowifi-usb-gadget.sh
exec dnsmasq \
    --keep-in-foreground \
    --interface=usb0 \
    --bind-interfaces \
    --dhcp-range=172.16.42.2,172.16.42.20,12h \
    --dhcp-option=3 \
    --dhcp-option=6 \
    --port=0 \
    --dhcp-leasefile=/run/gtowifi-usb0.leases
EOF
sudo chmod 755 "$R/usr/local/sbin/gtowifi-usb-gadget-service.sh"
echo "OK scripts"

#──────────────────────────────────────────────────────────────────────────
step "3. units systemd"
#──────────────────────────────────────────────────────────────────────────
sudo tee "$R/etc/systemd/system/gtowifi-firstboot.service" >/dev/null <<'EOF'
[Unit]
Description=gtowifi first boot (extracao de firmware + resize do rootfs)
DefaultDependencies=no
After=local-fs.target
Before=systemd-modules-load.service sysinit.target
Conflicts=shutdown.target
ConditionPathExists=!/var/lib/gtowifi-firstboot-done

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/gtowifi-firstboot.sh

[Install]
WantedBy=sysinit.target
EOF

sudo tee "$R/etc/systemd/system/gtowifi-usb-gadget.service" >/dev/null <<'EOF'
[Unit]
Description=USB CDC-ECM gadget Ethernet (172.16.42.1) + dnsmasq DHCP
After=local-fs.target

[Service]
Type=simple
ExecStart=/usr/local/sbin/gtowifi-usb-gadget-service.sh
Restart=on-failure
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF
echo "OK units"

#──────────────────────────────────────────────────────────────────────────
step "4. configs base (hostname, locale, timezone, senhas, sudo)"
#──────────────────────────────────────────────────────────────────────────
echo "gtowifi" | sudo tee "$R/etc/hostname" >/dev/null
sudo sed -i 's/^127\.0\.1\.1.*/127.0.1.1\tgtowifi/' "$R/etc/hosts" || true
grep -q "gtowifi" "$R/etc/hosts" || echo -e "127.0.1.1\tgtowifi" | sudo tee -a "$R/etc/hosts" >/dev/null

# locale: pt_BR + en_US
sudo sed -i 's/^#\s*\(pt_BR\.UTF-8 UTF-8\)/\1/' "$R/etc/locale.gen"
sudo sed -i 's/^#\s*\(en_US\.UTF-8 UTF-8\)/\1/'  "$R/etc/locale.gen"
grep -q '^pt_BR.UTF-8 UTF-8' "$R/etc/locale.gen" || echo "pt_BR.UTF-8 UTF-8" | sudo tee -a "$R/etc/locale.gen" >/dev/null
echo "LANG=pt_BR.UTF-8" | sudo tee "$R/etc/locale.conf" >/dev/null
sudo chroot "$R" /usr/bin/locale-gen 2>&1 | tail -3

# timezone
sudo ln -sf /usr/share/zoneinfo/America/Sao_Paulo "$R/etc/localtime"

# senhas: root/alarm e alarm/alarm
echo -e "root:alarm\nalarm:alarm" | sudo chroot "$R" /usr/bin/chpasswd
echo "senhas definidas (root:alarm, alarm:alarm)"

# sudo: garante %wheel liberado
if ! sudo grep -qE '^\s*%wheel\s+ALL=\(ALL:ALL\)\s+ALL' "$R/etc/sudoers"; then
    sudo sed -i 's/^#\s*\(%wheel\s*ALL=(ALL:ALL)\s*ALL\)/\1/' "$R/etc/sudoers" || true
fi
sudo grep -E '^\s*%wheel' "$R/etc/sudoers" || echo "AVISO: wheel nao encontrado em sudoers"

#──────────────────────────────────────────────────────────────────────────
step "5. fstab + SWAP DE 2 GB"
#──────────────────────────────────────────────────────────────────────────
sudo cp "$CFG/fstab" "$R/etc/fstab"
sudo fallocate -l 2G "$R/swapfile"
sudo chmod 600 "$R/swapfile"
sudo mkswap "$R/swapfile" | tail -1
cat "$R/etc/fstab"
ls -la "$R/swapfile"

#──────────────────────────────────────────────────────────────────────────
step "6. resolv.conf p/ chroot (sem rede pré-configurada: nenhuma"
step "   conexão WiFi vem na imagem — por privacidade da senha)"
#──────────────────────────────────────────────────────────────────────────
sudo rm -f "$R/etc/resolv.conf"
sudo cp /etc/resolv.conf "$R/etc/resolv.conf"
echo "NM keyfile + resolv.conf OK"

#──────────────────────────────────────────────────────────────────────────
step "7. habilitando servicos"
#──────────────────────────────────────────────────────────────────────────
sudo systemctl --root="$R" enable \
    gdm.service \
    NetworkManager.service \
    sshd.service \
    systemd-timesyncd.service \
    fstrim.timer \
    gtowifi-firstboot.service \
    gtowifi-usb-gadget.service 2>&1 | sed 's/^/  /'

echo
echo "=== symlinks criados ==="
ls -l "$R/etc/systemd/system/display-manager.service" 2>/dev/null || echo "  display-manager: AUSENTE"
ls "$R/etc/systemd/system/multi-user.target.wants/" 2>/dev/null
ls "$R/etc/systemd/system/sysinit.target.wants/" 2>/dev/null | grep gtowifi

#──────────────────────────────────────────────────────────────────────────
step "8. driver Vulkan Doraji + Gnome File Transferitor (novos)"
#──────────────────────────────────────────────────────────────────────────
# Driver Vulkan: .so é artifact de build local (82 MB, não versionado aqui);
# apenas o ICD json entra no rootfs. O .so deve ser copiado à mão antes de
# gerar a imagem (veja configs/drivers/vulkan-doraji/install.sh).
if [ -f "$CFG/drivers/vulkan-doraji/freedreno_icd.aarch64.json" ]; then
    sudo mkdir -p "$R/usr/share/vulkan/icd.d"
    sudo install -m644 "$CFG/drivers/vulkan-doraji/freedreno_icd.aarch64.json" \
        "$R/usr/share/vulkan/icd.d/"
    echo "  ICD Vulkan Doraji instalado"
else
    echo "  AVISO: ICD Vulkan Doraji não encontrado em configs/drivers/vulkan-doraji/"
fi
if [ -f "$CFG/drivers/vulkan-doraji/install.sh" ]; then
    echo "  (install.sh disponível para colocar libvulkan_freedreno.so no lugar)"
fi

# hyprphone: shell quickshell (nandoroid) + config Hyprland + launcher do
# Settings na gaveta. O file transfer é o tile/página do próprio Settings
# (backend gtowifi-mtp + umtprd instalados acima); o app GNOME foi removido.
sudo mkdir -p "$R/home/alarm/.config/quickshell" "$R/home/alarm/.config" \
    "$R/home/alarm/.local/share/applications" \
    "$R/home/alarm/.local/share/icons/hicolor/scalable/apps"
sudo cp -a "$CFG/hyprphone/.config/quickshell/nandoroid" "$R/home/alarm/.config/quickshell/"
sudo cp -a "$CFG/hyprphone/.config/hypr" "$R/home/alarm/.config/"
sudo install -m644 "$CFG/hyprphone/.bash_profile" "$R/home/alarm/.bash_profile"
sudo install -m644 "$CFG/hyprphone/.local/share/applications/hyprphone-settings.desktop" \
    "$R/home/alarm/.local/share/applications/"
sudo install -m644 "$CFG/hyprphone/.local/share/icons/hicolor/scalable/apps/hyprphone-settings.svg" \
    "$R/home/alarm/.local/share/icons/hicolor/scalable/apps/"
sudo chown -R 1000:1000 "$R/home/alarm/.config/quickshell" "$R/home/alarm/.config/hypr" \
    "$R/home/alarm/.bash_profile" "$R/home/alarm/.local/share/applications" \
    "$R/home/alarm/.local/share/icons"
echo "  hyprphone instalado (shell nandoroid + Hyprland + launcher do Settings)"

echo
echo "CONFIGURE_A_OK"
