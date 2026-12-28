#!/bin/bash
#──────────────────────────────────────────────────────────────────────────
# fix-hardware.sh — corrige Wi-Fi, Bluetooth, rotação/sensores, GPU e áudio
# no rootfs Arch do SM-T290 (gtowifi), com base nos fixes do void-on-gtowifi
# (mesmo kernel 7.2.8-gtowifi) e do cheip-os.
#
# Diagnóstico (rootfs Aud de 27/12/2026 vs rootfs Void funcional):
#   - Módulos (574), firmware (251 arquivos), modules.builtin e configs de
#     hardware são IDÊNTICOS ao Void → o kernel não é o problema.
#   - Bugs encontrados:
#     1) FIRSTBOOT: o gtowifi-firstboot.service do Arch roda UMA vez
#        (ConditionPathExists=!done) e pode disparar ANTES do udev criar
#        /dev/disk/by-partlabel → a extração do firmware Qualcomm
#        (wcnss/adsp/venus/modem/persist) falha silenciosa e NUNCA mais
#        tenta. Sem firmware: wcn36xx (Wi-Fi), btqcomsmd (Bluetooth),
#        ADSP (áudio) e qcom_smgr (sensores/rotação) não funcionam —
#        para sempre. O Void (runit) re-verificava a cada boot.
#     2) GPU: faltava o /etc/profile.d/99-gtowifi-gnome.sh do Void
#        (FD_MESA_DEBUG=noubwc, GSK_RENDERER=cairo,
#        MUTTER_DEBUG_DISABLE_DIRECT_SCANOUT=1). Em systemd (Arch) o que
#        vale para a sessão GNOME/Wayland do GDM é /etc/environment.d.
#     3) DNS: /etc/resolv.conf era cópia do stub do resolved (127.0.0.53,
#        desabilitado no device) e o NetworkManager.conf só tinha comentários
#        (sem plugins=keyfile/rc-manager) → MARO Could não ser gerenciado e
#        o DNS nunca era escrito.
#     4) bluetooth.service/iio-sensor-proxy: só iniciava sob demanda
#        (ativação D-Bus/udev); agora sobem no boot (determinístico).
#     5) NetworkManager-wait-online: segura o boot ~45s sem Wi-Fi → off.
#     6) GDM sem auto-login (o Void entrava direto no desktop).
#     7) alsa-utils/rtkit ausentes (Void tinha alsactl restore + realtime
#        p/ pipewire em 2 GB de RAM).
#
# Uso: sudo bash fix-hardware.sh          (aplica tudo + rebuild da imagem)
#      sudo bash fix-hardware.sh --no-build  (só corrige o rootfs)
#──────────────────────────────────────────────────────────────────────────
set -uo pipefail

BASE="/mnt/projetos/arch-port"
R="$BASE/rootfs"
V="/mnt/projetos/tmp-void/mnt"     # rootfs Void montado (referência)
DO_BUILD=1
[ "${1:-}" = "--no-build" ] && DO_BUILD=0

step() { echo; echo "=== $* ==="; }
ok()   { echo "  OK: $*"; }
warn() { echo "  AVISO: $*"; }

[ -d "$R" ] || { echo "ERRO: rootfs não encontrado: $R"; exit 1; }

#──────────────────────────────────────────────────────────────────────────
step "1/8 firstboot: extração de firmware à prova de corrida (self-healing)"
#──────────────────────────────────────────────────────────────────────────
# 1a. script: espera udev + re-executa a extração TODO boot até o firmware
#     existir (mesma lógica do 90-gtowifi-firstboot.sh do Void)
cat > "$R/usr/local/sbin/gtowifi-firstboot.sh" <<'EOF'
#!/bin/sh
# gtowifi-firstboot v2 — correções 27/12/2026:
# - espera o udev rotular as partições do eMMC (by-partlabel) ANTES de
#   procurar apnhlos/modem/persist (no v1 corria em paralelo ao coldplug e
#   a extração falhava silenciosa; como o unit só rodava uma vez, o
#   firmware nunca mais era extraído → Wi-Fi/BT/áudio/sensores mortos);
# - a extração em si (gtowifi-firstboot-firmware.sh) já sai na hora se o
#   firmware existir, então rodar todo boot é barato e se autocorrige;
# - resize do rootfs continua uma única vez (marker próprio).
set -e

# espera o udev popular /dev/disk/by-partlabel (no máx. ~30 s)
i=0
while [ $i -lt 60 ]; do
    [ -n "$(ls /dev/disk/by-partlabel/ 2>/dev/null)" ] && break
    udevadm settle --timeout=1 2>/dev/null || true
    i=$((i + 1))
    sleep 0.5
done
udevadm settle --timeout=10 2>/dev/null || true

# 1) firmware Qualcomm (wcnss/adsp/venus/modem/persist) — idempotente
/usr/local/sbin/gtowifi-firstboot-firmware.sh || true

# 2) resize do rootfs (uma única vez)
if [ ! -f /var/lib/gtowifi-resized ] && [ -b /dev/mmcblk0p69 ]; then
    resize2fs /dev/mmcblk0p69 >/dev/null 2>&1 && touch /var/lib/gtowifi-resized || true
fi

touch /var/lib/gtowifi-firstboot-done
EOF
chmod 755 "$R/usr/local/sbin/gtowifi-firstboot.sh"
ok "gtowifi-firstboot.sh reescrito (udev settle + retry a cada boot)"

# 1b. unit: sem ConditionPathExists (o script se autocorrige), depende do udevd
cat > "$R/etc/systemd/system/gtowifi-firstboot.service" <<'EOF'
[Unit]
Description=gtowifi first boot (extracao de firmware + resize do rootfs)
DefaultDependencies=no
After=local-fs.target systemd-udevd.service
Wants=systemd-udevd.service
Before=systemd-modules-load.service sysinit.target
Conflicts=shutdown.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/sbin/gtowifi-firstboot.sh

[Install]
WantedBy=sysinit.target
EOF
ok "gtowifi-firstboot.service sem condition + Wants/After systemd-udevd"
# garante o symlink de enable (sysinit.target.wants)
mkdir -p "$R/etc/systemd/system/sysinit.target.wants"
ln -sf ../gtowifi-firstboot.service "$R/etc/systemd/system/sysinit.target.wants/gtowifi-firstboot.service"

#──────────────────────────────────────────────────────────────────────────
step "1b/8 chroot: instalando alsa-utils + rtkit (best-effort)"
#──────────────────────────────────────────────────────────────────────────
# ANTES de trocar o /etc/resolv.conf: no chroot o stub do resolved do host
# (127.0.0.53) resolve normalmente (mesmo netns).
for d in dev proc sys; do
    mountpoint -q "$R/$d" 2>/dev/null || mount --bind "/$d" "$R/$d" 2>/dev/null
done
# um pacote por vez: se o repo não tiver rtkit, alsa-utils ainda entra
for pkg in alsa-utils rtkit; do
    if chroot "$R" /usr/bin/pacman -S --needed --noconfirm --disable-sandbox "$pkg" >/tmp/opencode/pacman-$pkg.log 2>&1; then
        ok "$pkg instalado"
    else
        warn "$pkg falhou (repo/rede?) — veja /tmp/opencode/pacman-$pkg.log"
    fi
done
for d in dev proc sys; do
    mountpoint -q "$R/$d" 2>/dev/null && umount "$R/$d" 2>/dev/null
done

#──────────────────────────────────────────────────────────────────────────
step "2/8 GPU/tela: fixes de ambiente do Void (freedreno/mutter/GTK4)"
#──────────────────────────────────────────────────────────────────────────
# 2a. profile.d (shells de login / sessão X11) — cópia fiel do Void
if [ -f "$V/etc/profile.d/99-gtowifi-gnome.sh" ]; then
    cp "$V/etc/profile.d/99-gtowifi-gnome.sh" "$R/etc/profile.d/99-gtowifi-gnome.sh"
    chmod 644 "$R/etc/profile.d/99-gtowifi-gnome.sh"
    ok "profile.d/99-gtowifi-gnome.sh copiado do Void"
else
    cat > "$R/etc/profile.d/99-gtowifi-gnome.sh" <<'EOF'
export FD_MESA_DEBUG=noubwc
export GSK_RENDERER=cairo
export MUTTER_DEBUG_DISABLE_DIRECT_SCANOUT=1
EOF
    chmod 644 "$R/etc/profile.d/99-gtowifi-gnome.sh"
    warn "Void não estava montado; profile.d recriado na mão"
fi

# 2b. environment.d — ESTE é o que vale para a sessão systemd do GDM/Wayland
mkdir -p "$R/etc/environment.d"
cat > "$R/etc/environment.d/99-gtowifi-gnome.conf" <<'EOF'
# Fixes de GPU/tela do gtowifi (port do /etc/profile.d/99-gtowifi-gnome.sh
# do void-on-gtowifi). Em Arch (systemd) a sessão GNOME do GDM é uma user
# session systemd: só /etc/environment.d (*.conf) chega nela de forma
# confiável. Origem dos fixes:
#   FD_MESA_DEBUG=noubwc            freedreno: sem UBWC (render corrompido)
#   GSK_RENDERER=cairo              GTK4: renderer GL quebrado na Adreno 5xx
#   MUTTER_DEBUG_DISABLE_DIRECT_SCANOUT=1   mutter: sem direct scanout no MDP5
FD_MESA_DEBUG=noubwc
GSK_RENDERER=cairo
MUTTER_DEBUG_DISABLE_DIRECT_SCANOUT=1
EOF
chmod 644 "$R/etc/environment.d/99-gtowifi-gnome.conf"
ok "environment.d/99-gtowifi-gnome.conf criado (sessões systemd/GDM)"

#──────────────────────────────────────────────────────────────────────────
step "3/8 NetworkManager: keyfile + DNS gerenciado + resolv.conf válido"
#──────────────────────────────────────────────────────────────────────────
cat > "$R/etc/NetworkManager/NetworkManager.conf" <<'EOF'
[main]
# keyfile: lê as conexões em /etc/NetworkManager/system-connections/*.nmconnection
# (a rede MARO do tablet é keyfile). Sem isso o NM não carrega a rede.
plugins=keyfile
# dns=default + rc-manager=file: o NM escreve o /etc/resolv.conf diretamente
# com o DNS do DHCP (no device o systemd-resolved está desabilitado; o
# resolv.conf anterior apontava para 127.0.0.53 que não existe lá).
dns=default
rc-manager=file
EOF
chmod 644 "$R/etc/NetworkManager/NetworkManager.conf"
ok "NetworkManager.conf: plugins=keyfile + dns=default + rc-manager=file"

# resolv.conf válido como fallback (o NM sobrescreve ao conectar)
cat > "$R/etc/resolv.conf" <<'EOF'
# Fallback estático — o NetworkManager (rc-manager=file) sobrescreve este
# arquivo com o DNS do DHCP assim que alguma conexão subir.
nameserver 1.1.1.1
nameserver 9.9.9.9
EOF
chmod 644 "$R/etc/resolv.conf"
ok "resolv.conf com DNS de fallback (antes: stub 127.0.0.53 inválido no device)"

# conf.d conferidos (já eram idênticos ao Void):
for f in 99-unmanaged-usb0.conf 99-wifi-powersave-off.conf; do
    [ -f "$R/etc/NetworkManager/conf.d/$f" ] && ok "conf.d/$f presente" || warn "conf.d/$f AUSENTE"
done
# (nenhuma conexão WiFi vem na imagem — por privacidade da senha)

#──────────────────────────────────────────────────────────────────────────
step "4/8 Serviços: bluetooth + iio-sensor-proxy no boot; wait-online off"
#──────────────────────────────────────────────────────────────────────────
MW="$R/etc/systemd/system/multi-user.target.wants"
mkdir -p "$MW"
# bluetooth: sobe no boot (antes só por ativação D-Bus org.bluez)
ln -sf /usr/lib/systemd/system/bluetooth.service "$MW/bluetooth.service"
ok "bluetooth.service → multi-user.target.wants"
# iio-sensor-proxy: sobe no boot (o gatilho udev SYSTEMD_WANTS continua valendo)
ln -sf /usr/lib/systemd/system/iio-sensor-proxy.service "$MW/iio-sensor-proxy.service"
ok "iio-sensor-proxy.service → multi-user.target.wants"
# wait-online: segura o boot ~45 s quando o Wi-Fi não conectou (Void não tinha)
rm -f "$R/etc/systemd/system/network-online.target.wants/NetworkManager-wait-online.service"
ok "NetworkManager-wait-online desabilitado"

#──────────────────────────────────────────────────────────────────────────
step "5/8 GDM: auto-login do alarm (parity com o Void)"
#──────────────────────────────────────────────────────────────────────────
cat > "$R/etc/gdm/custom.conf" <<'EOF'
[daemon]
AutomaticLoginEnable=True
AutomaticLogin=alarm

[security]

[debug]
EOF
chmod 644 "$R/etc/gdm/custom.conf"
ok "GDM auto-login: alarm"

#──────────────────────────────────────────────────────────────────────────
step "6/8 áudio: restore do mixer no boot (parity c/ serviço alsa do Void)"
#──────────────────────────────────────────────────────────────────────────
if [ -x "$R/usr/bin/alsactl" ]; then
    cat > "$R/etc/systemd/system/gtowifi-alsa-restore.service" <<'EOF'
[Unit]
Description=gtowifi: restaura o estado do mixer ALSA no boot
After=systemd-modules-load.service

[Service]
Type=oneshot
RemainAfterExit=yes
# a sound card qcom só aparece depois que o ADSP sobe: tenta algumas vezes
ExecStart=/bin/sh -c 'i=0; while [ $i -lt 10 ]; do /usr/bin/alsactl restore 2>/dev/null && exit 0; i=$((i+1)); sleep 1; done; exit 0'

[Install]
WantedBy=multi-user.target
EOF
    ln -sf ../gtowifi-alsa-restore.service "$MW/gtowifi-alsa-restore.service"
    ok "gtowifi-alsa-restore.service criado e habilitado"
else
    warn "alsactl ausente — pulando (UCM2/wireplumber cobrem o básico)"
fi

#──────────────────────────────────────────────────────────────────────────
step "7/8 verificação final do rootfs"
#──────────────────────────────────────────────────────────────────────────
echo "  --- serviços habilitados (multi-user.wants):"
ls "$MW" | sed 's/^/    /'
echo "  --- sysinit.wants (gtowifi):"
ls "$R/etc/systemd/system/sysinit.target.wants/" | grep gtowifi | sed 's/^/    /'
echo "  --- environment.d:"
ls "$R/etc/environment.d/" 2>/dev/null | sed 's/^/    /'
echo "  --- profile.d gtowifi:"
ls "$R/etc/profile.d/" | grep gtowifi | sed 's/^/    /'
echo "  --- módulos hardware (contagem):"
find "$R/usr/lib/modules" -name '*.ko.zst' | wc -l | sed 's/^/    /'
echo "  --- firstboot v2:"
head -3 "$R/usr/local/sbin/gtowifi-firstboot.sh" | tail -1 | sed 's/^/    /'

#──────────────────────────────────────────────────────────────────────────
step "8/8 rebuild da imagem"
#──────────────────────────────────────────────────────────────────────────
if [ "$DO_BUILD" = "1" ]; then
    bash "$BASE/scripts/build-image.sh" || { echo "ERRO no build"; exit 1; }
    echo "--- convertendo p/ sparse (fastboot exige) ---"
    img2simg "$BASE/arch-rootfs.img" "$BASE/arch-rootfs.sparse.img"
    ls -la "$BASE"/arch-rootfs*.img
    md5sum "$BASE/arch-rootfs.img" "$BASE/arch-rootfs.sparse.img"
else
    echo "  (--no-build: imagem não reconstruída)"
fi

echo
echo "FIX_HARDWARE_DONE"
