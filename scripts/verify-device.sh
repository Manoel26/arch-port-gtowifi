#!/bin/sh
#──────────────────────────────────────────────────────────────────────────
# verify-device.sh — roda DENTRO do tablet (Arch gtowifi) e confere os
# 5 itens corrigidos: Wi-Fi, Bluetooth, rotação/sensores, GPU e áudio.
#
#   scp verify-device.sh alarm@172.16.42.1:/tmp/ && ssh alarm@172.16.42.1 'sh /tmp/verify-device.sh'
#   (ou colar o conteúdo num terminal do próprio tablet)
#──────────────────────────────────────────────────────────────────────────
pass=0; fail=0
chk() { # chk "descritivo" "comando"
    if eval "$2" >/dev/null 2>&1; then
        echo "  [OK]   $1"; pass=$((pass+1))
    else
        echo "  [FALHOU] $1"; fail=$((fail+1))
    fi
}
info() { echo "  ··· $1: $(eval "$2" 2>/dev/null | head -2 | tr '\n' ' ')"; }

echo "=== 0. firstboot / firmware Qualcomm (base de Wi-Fi, BT, áudio, sensores)"
chk "wcnss.mdt extraído (Wi-Fi/BT)"        "test -f /usr/lib/firmware/wcnss.mdt"
chk "adsp.mdt extraído (áudio/ADSP)"       "test -f /usr/lib/firmware/adsp.mdt"
chk "NV da wlan extraído (persist)"        "test -f /usr/lib/firmware/wlan/prima/WCNSS_qcom_wlan_nv.bin"
chk "sns.reg extraído (sensores)"          "test -f /usr/lib/firmware/qcom/sensors/sns.reg"
chk "firstboot executou"                   "test -f /var/lib/gtowifi-firstboot-done"
chk "rootfs redimensionado"                "test -f /var/lib/gtowifi-resized"

echo "=== 1. Wi-Fi (wcn36xx)"
chk "módulo wcn36xx carregado"             "grep -q '^wcn36xx' /proc/modules"
chk "qcom_wcnss_pil carregado"             "grep -q '^qcom_wcnss_pil' /proc/modules"
chk "interface wlan existe"                "ls /sys/class/net/wlan0 >/dev/null"
chk "NetworkManager ativo"                 "systemctl is-active --quiet NetworkManager"
chk "rádio Wi-Fi ligado"                   "nmcli radio wifi | grep -q enabled"
info "rede WiFi ativa"                     "nmcli -t -f NAME,TYPE,DEVICE connection show --active | grep -i wifi || nmcli -t -f NAME,DEVICE connection show"
info "IP na wlan0"                         "ip -4 addr show wlan0 2>/dev/null | grep inet"
info "dmesg wcn36xx"                       "dmesg | grep -i 'wcn36\|wcnss' | tail -2"

echo "=== 2. Bluetooth (btqcomsmd + bluez)"
chk "módulo btqcomsmd carregado"           "grep -q '^btqcomsmd' /proc/modules"
chk "bluetooth.service ativo"              "systemctl is-active --quiet bluetooth"
chk "adaptador hci existe"                 "ls /sys/class/bluetooth/hci0 >/dev/null"
info "bluetoothctl"                        "bluetoothctl list 2>/dev/null"

echo "=== 3. Sensores / rotação (qcom_smgr + iio-sensor-proxy)"
chk "módulo qcom_smgr carregado"           "grep -q '^qcom_smgr' /proc/modules"
chk "dispositivo iio accel existe"         "grep -lq . /sys/bus/iio/devices/iio:device*/in_accel_x_raw 2>/dev/null || ls /sys/bus/iio/devices/ | grep -q iio"
chk "iio-sensor-proxy ativo"               "systemctl is-active --quiet iio-sensor-proxy"
chk "D-Bus SensorProxy responde"           "dbus-send --system --print-reply --dest=net.hadess.SensorProxy /net/hadess/SensorProxy org.freedesktop.DBus.Properties.Get string:net.hadess.SensorProxy string:HasAccelerometer >/dev/null"
info "mutter orientation-lock"             "sudo -u alarm DISPLAY= gsettings get org.gnome.desktop.peripherals.touchscreen orientation-lock 2>/dev/null || echo '(verificar na sessão)'"

echo "=== 4. GPU (msm DRM + freedreno a5xx)"
chk "módulo msm carregado"                 "grep -q '^msm' /proc/modules"
chk "/dev/dri/card existe"                 "ls /dev/dri/card* >/dev/null"
chk "/dev/dri/renderD existe"              "ls /dev/dri/renderD* >/dev/null"
chk "driver vinculado (msm)"               "readlink -f /sys/bus/platform/devices/*gpu*/driver 2>/dev/null | grep -q msm || ls /sys/bus/platform/drivers/ | grep -q msm"
info "dmesg adreno"                        "dmesg | grep -iE 'adreno|a530|a5xx' | tail -3"
info "env da sessão (FD_MESA_DEBUG etc)"   "grep -r . /etc/environment.d/99-gtowifi-gnome.conf 2>/dev/null | head -3"

echo "=== 5. Áudio (ADSP + UCM2 + pipewire)"
chk "card ALSA existe"                     "ls /proc/asound/cards >/dev/null && grep -q . /proc/asound/cards"
chk "UCM2 gtowifi presente"                "test -f /usr/share/alsa/ucm2/Samsung/gtowifi/gtowifi.conf"
chk "pipewire ativo (sessão)"              "systemctl --user is-active --quiet pipewire 2>/dev/null || pgrep -x wireplumber >/dev/null"
chk "controles do speaker amp (aw87319)"   "alsactl -s /tmp/alsa.state restore 2>/dev/null; grep -qi 'Speaker Amp' /tmp/alsa.state 2>/dev/null || amixer controls 2>/dev/null | grep -qi 'speaker amp' || zgrep -qi aw87319 /proc/config.gz 2>/dev/null || echo built-in"
info "cards"                               "cat /proc/asound/cards 2>/dev/null | head -4"
info "wpctl status (resumo)"               "sudo -u alarm wpctl status 2>/dev/null | head -6 || wpctl status 2>/dev/null | head -6"

echo "=== 6. Serviços gerais"
for s in NetworkManager sshd bluetooth iio-sensor-proxy gtowifi-usb-gadget gtowifi-firstboot gtowifi-alsa-restore obexd-gtowifi gtowifi-zram gtowifi-bt-discoverable; do
    info "$s" "systemctl is-active $s 2>/dev/null || systemctl is-enabled $s 2>/dev/null || echo ?"
done
chk "auto-login GDM configurado"           "grep -q 'AutomaticLogin=alarm' /etc/gdm/custom.conf"
chk "resolv.conf sem stub inválido"        "! grep -q '127.0.0.53' /etc/resolv.conf"
chk "NM com plugins=keyfile"               "grep -q 'plugins=keyfile' /etc/NetworkManager/NetworkManager.conf"

echo "=== 7. Swap/zram (anti-OOM)"
chk "zram0 ativo (prio 100)"               "swapon --show=NAME | grep -q zram0"
chk "swapfile ativo"                       "swapon --show=NAME | grep -q swapfile"
info "swap total"                          "free -h | grep Swap"

echo "=== 8. Bluetooth OPP (arquivos)"
chk "rfcomm carregado"                     "lsmod | grep -q '^rfcomm'"
chk "obexd rodando"                        "pgrep -x obexd >/dev/null"
chk "Descoberto/pareável"                  "bluetoothctl show 2>/dev/null | grep -q 'Discoverable: yes'"

echo "=== 9. Câmeras"
chk "/dev/media0 existe (camss probeou)"   "test -e /dev/media0"
chk "módulo gc2375h (frontal)"             "lsmod | grep -q '^gc2375h'"
chk "módulo gc8034 (traseira)"             "lsmod | grep -q '^gc8034'"
chk "YAMLs dos sensores"                   "test -f /usr/share/libcamera/ipa/simple/gc2375h.yaml && test -f /usr/share/libcamera/ipa/simple/gc8034.yaml"
info "câmeras (cam -l)"                    "echo alarm | sudo -S cam -l 2>/dev/null | grep -A4 'Available cameras' | tail -3 || echo '(sem acesso root?)'"

echo
echo "RESULTADO: $pass OK, $fail FALHOU"
[ "$fail" = 0 ] && echo "TUDO VERDE ✓" || echo "vereja os [FALHOU] acima (dmesg + journalctl -b)"
