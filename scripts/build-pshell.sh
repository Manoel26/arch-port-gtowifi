#!/bin/bash
#──────────────────────────────────────────────────────────────────────────
# build-pshell.sh — gera o rootfs Arch do SM-T290 (gtowifi) com o
# pShellMaterial (shell Material 3 estilo Android, https://github.com/apexsur/pShellMaterial)
# como interface gráfica, SEM o GNOME.
#
# Base: rootfs-pshell/ (cópia do rootfs GNOME já corrigido — herda todos os
# fixes de hardware: firstboot firmware self-healing, USB gadget, UCM2,
# NetworkManager, bluetooth, iio-sensor-proxy, environment.d de GPU etc.)
#
# O que faz:
#   1. baixa os DEBs arm64 do release (binário do shell é ESTÁTICO → roda
#      direto no Arch ARM; arara é glibc-dinâmico só com libc/libgcc)
#   2. instala greetd + hicolor-icon-theme (pacman/chroot)
#   3. remove GNOME/GDM/pilha X11 + pacotes órfãos
#   4. instala pshellmaterial + arara (arquivos do DEB)
#   5. PAM (system-auth), udev (backlight/lanterna p/ grupo video),
#      greetd.toml (alarm no boot, greeter no login), grupos video+input
#   6. systemd: tira o display-manager (gdm), habilita o greetd
#   7. gera a imagem: arch-rootfs-pshell{.img,.sparse.img} + .xz em releases/
#
# Uso: sudo bash build-pshell.sh [--no-image]
#──────────────────────────────────────────────────────────────────────────
set -uo pipefail

BASE="/mnt/projetos/arch-port"
R="$BASE/rootfs-pshell"
PSHELL_REL="v26.12.6"
ARARA_DEB="arara_26.12.7-1_arm64.deb"
PSHELL_DEB="pshellmaterial_26.12.6_arm64.deb"
STAGE="/tmp/opencode/pshell-build"
DO_IMAGE=1
[ "${1:-}" = "--no-image" ] && DO_IMAGE=0

step() { echo; echo "=== $* ==="; }
ok()   { echo "  OK: $*"; }
warn() { echo "  AVISO: $*"; }

[ -d "$R" ] || { echo "ERRO: $R não existe (copie rootfs/ primeiro: cp -a rootfs rootfs-pshell)"; exit 1; }
mkdir -p "$STAGE"

#──────────────────────────────────────────────────────────────────────────
step "1/7 baixando DEBs arm64 (pShellMaterial $PSHELL_REL + arara)"
#──────────────────────────────────────────────────────────────────────────
cd "$STAGE"
for f in "$PSHELL_DEB" "$ARARA_DEB"; do
    [ -s "$f" ] || curl -sfL -o "$f" "https://github.com/apexsur/pShellMaterial/releases/download/$PSHELL_REL/$f" \
        || { echo "ERRO: download falhou: $f"; exit 1; }
done
curl -sfL -o SHA256SUMS "https://github.com/apexsur/pShellMaterial/releases/download/$PSHELL_REL/SHA256SUMS" || true
if [ -s SHA256SUMS ]; then
    grep -E "$PSHELL_DEB|$ARARA_DEB" SHA256SUMS | sha256sum -c - --quiet 2>/dev/null \
        && ok "sha256 conferidos" || warn "sha256 não conferiu (seguindo mesmo assim)"
fi
rm -rf x-pshell x-arara && mkdir x-pshell x-arara
(cd x-pshell && ar x "../$PSHELL_DEB" && tar --zstd -xf data.tar.zst 2>/dev/null || tar -xf data.tar.*)
(cd x-arara && ar x "../$ARARA_DEB" && tar --zstd -xf data.tar.zst 2>/dev/null || tar -xf data.tar.*)
[ -f x-pshell/usr/bin/pshellmaterial ] && [ -f x-arara/usr/bin/ara ] || { echo "ERRO: DEBs não extraíram"; exit 1; }
file x-pshell/usr/bin/pshellmaterial | grep -q "statically linked" \
    && ok "binário do shell: estático aarch64 ✓" || warn "binário do shell não é estático?!"
ok "DEBs extraídos em $STAGE"

#──────────────────────────────────────────────────────────────────────────
step "2/7 chroot: instalando greetd + hicolor-icon-theme"
#──────────────────────────────────────────────────────────────────────────
for d in dev proc sys; do
    mountpoint -q "$R/$d" 2>/dev/null || mount --bind "/$d" "$R/$d"
done
chroot "$R" /usr/bin/pacman -S --needed --noconfirm --disable-sandbox greetd hicolor-icon-theme 2>&1 | tail -3
chroot "$R" /usr/bin/pacman -Q greetd >/dev/null 2>&1 && ok "greetd instalado" || { echo "ERRO: greetd não instalou"; exit 1; }
# em chroot os hooks do pacman podem não rodar sysusers: garante o usuário greeter
if ! chroot "$R" /usr/bin/grep -q '^greeter:' /etc/passwd 2>/dev/null; then
    warn "usuário greeter ausente — rodando systemd-sysusers"
    chroot "$R" /usr/bin/systemd-sysusers 2>&1 | tail -2 || true
fi
chroot "$R" /usr/bin/grep -q '^greeter:' /etc/passwd 2>/dev/null && ok "usuário greeter ok" || warn "greeter ausente — greetd pode falhar no login!"

#──────────────────────────────────────────────────────────────────────────
step "3/7 removendo GNOME/GDM/pilha X11 + órfãos"
#──────────────────────────────────────────────────────────────────────────
GROUP_PKGS=$(chroot "$R" /usr/bin/pacman -Qg gnome 2>/dev/null | awk '$1=="gnome"{print $2}' | tr '\n' ' ')
# só remove o que está instalado (pacman aborta a transação com nome inexistente)
X11_PKGS=""
for p in gdm xf86-video-freedreno xorg-xwayland onboard xf86-input-libinput; do
    chroot "$R" /usr/bin/pacman -Q "$p" >/dev/null 2>&1 && X11_PKGS="$X11_PKGS $p"
done
echo "  grupo gnome: $(echo $GROUP_PKGS | wc -w) pacotes + X11: $X11_PKGS"
# 1ª tentativa: cascata (-Rns). Se a transação falhar, remove um a um sem cascata.
if ! chroot "$R" /usr/bin/pacman -Rns --noconfirm --disable-sandbox $GROUP_PKGS $X11_PKGS >/tmp/opencode/pshell-remove.log 2>&1; then
    warn "cascata falhou — removendo um a um (ver /tmp/opencode/pshell-remove.log)"
    for p in $GROUP_PKGS $X11_PKGS; do
        chroot "$R" /usr/bin/pacman -R --noconfirm --disable-sandbox "$p" >/dev/null 2>&1 || true
    done
fi
# 2ª etapa: órfãos (nada instalado depende deles — seguro remover)
ORPH=$(chroot "$R" /usr/bin/pacman -Qdtq 2>/dev/null | tr '\n' ' ')
if [ -n "$ORPH" ]; then
    echo "  órfãos ($(echo $ORPH | wc -w)): $(echo $ORPH | cut -c1-200)…"
    chroot "$R" /usr/bin/pacman -Rns --noconfirm --disable-sandbox $ORPH 2>&1 | tail -2 || true
fi
chroot "$R" /usr/bin/pacman -Q gnome-shell gdm 2>/dev/null | grep -q . && warn "GNOME ainda presente?!" || ok "GNOME/GDM removidos"
# 3ª etapa: A cascata (-Rns) leva embora pacotes de hardware de que o GNOME
# dependia (aconteceu: iio-sensor-proxy + protobuf-c/libssc/libical,
# bluez-obex, hicolor-icon-theme). Reinstala o que sumir.
KEEP="dbus iio-sensor-proxy bluez bluez-utils bluez-obex hicolor-icon-theme \
pipewire pipewire-alsa pipewire-pulse pipewire-audio wireplumber \
networkmanager wpa_supplicant mesa alsa-utils rtkit dnsmasq openssh sudo \
udisks2 e2fsprogs noto-fonts noto-fonts-emoji"
for p in $KEEP; do
    if ! chroot "$R" /usr/bin/pacman -Q "$p" >/dev/null 2>&1; then
        warn "$p foi embora na cascata — reinstalando…"
        chroot "$R" /usr/bin/pacman -S --needed --noconfirm --disable-sandbox "$p" >/dev/null 2>&1 \
            && ok "$p reinstalado" || warn "FALHOU reinstalar $p (mirror dessincronizado? ver observação do protobuf no README)"
    fi
done
ok "lista de proteção conferida"
# Poda: symlinks de unidade que apontam para pacote ausente (ex.: se o
# iio-sensor-proxy não reinstalar, o wants symlink fica dangling e o boot
# reclama "unit not found"). O pshell lê o acelerômetro direto do sysfs IIO,
# então a rotação dele NÃO depende desse pacote.
DANGLING=$(find "$R/etc/systemd/system" -xtype l 2>/dev/null)
if [ -n "$DANGLING" ]; then
    echo "$DANGLING" | while read -r l; do warn "symlink dangling removido: ${l#"$R"}"; done
    find "$R/etc/systemd/system" -xtype l -delete 2>/dev/null
fi
rm -rf "$R/etc/gdm" "$R/etc/systemd/system/display-manager.service"

#──────────────────────────────────────────────────────────────────────────
step "4/7 instalando pshellmaterial + arara (arquivos do DEB)"
#──────────────────────────────────────────────────────────────────────────
P="$STAGE/x-pshell"; A="$STAGE/x-arara"
# binários + script de sessão
install -Dm755 "$P/usr/bin/pshellmaterial"        "$R/usr/bin/pshellmaterial"
install -Dm755 "$P/usr/bin/pshellmaterial-session" "$R/usr/bin/pshellmaterial-session"
install -Dm755 "$A/usr/bin/ara"                    "$R/usr/bin/ara"
# share: wallpapers, wayland-session, ícones, apps, terminfo
cp -a "$P/usr/share/pshellmaterial"        "$R/usr/share/" 2>/dev/null
cp -a "$P/usr/share/wayland-sessions/."    "$R/usr/share/wayland-sessions/" 2>/dev/null || { mkdir -p "$R/usr/share/wayland-sessions"; cp -a "$P/usr/share/wayland-sessions/." "$R/usr/share/wayland-sessions/"; }
cp -a "$P/usr/share/icons/."               "$R/usr/share/icons/" 2>/dev/null || true
cp -a "$A/usr/share/applications/."        "$R/usr/share/applications/" 2>/dev/null || { mkdir -p "$R/usr/share/applications"; cp -a "$A/usr/share/applications/." "$R/usr/share/applications/"; }
cp -a "$A/usr/share/icons/."               "$R/usr/share/icons/" 2>/dev/null || true
cp -a "$A/usr/share/doc/."                 "$R/usr/share/doc/" 2>/dev/null || true
mkdir -p "$R/usr/share/terminfo" && cp -a "$A/usr/share/terminfo/." "$R/usr/share/terminfo/" 2>/dev/null || true
# licenças/créditos AGPL (vêm em share/doc no DEB)
mkdir -p "$R/usr/share/doc"
cp -a "$P/usr/share/doc/pshellmaterial" "$R/usr/share/doc/" 2>/dev/null || true
ok "binários + share + licenças instalados"

#──────────────────────────────────────────────────────────────────────────
step "5/7 PAM + udev + greetd + grupos"
#──────────────────────────────────────────────────────────────────────────
# PAM: Arch usa system-auth (auth + account)
printf '%s\n' \
'# /etc/pam.d/pshellmaterial: quem pode desbloquear a tela (pShellMaterial).' \
'auth     include  system-auth' \
'account  include  system-auth' > "$R/etc/pam.d/pshellmaterial"
chmod 644 "$R/etc/pam.d/pshellmaterial"
ok "PAM pshellmaterial (system-auth)"
# udev: backlight/lanterna p/ grupo video (vem no próprio DEB)
install -Dm644 "$P/usr/lib/udev/rules.d/90-pshellmaterial.rules" "$R/usr/lib/udev/rules.d/90-pshellmaterial.rules" \
    && ok "regra udev 90-pshellmaterial" || warn "regra udev não achada no DEB"
# greetd: alarm direto no boot (lock screen protege), greeter no login
mkdir -p "$R/etc/greetd"
cat > "$R/etc/greetd/config.toml" <<'EOF'
# /etc/greetd/config.toml — pShellMaterial no SM-T290 (gtowifi)
# Boot direto no shell como alarm (abre no lock screen; o PIN protege).
[terminal]
vt = 7

[initial_session]
command = "pshellmaterial-session"
user = "alarm"

# Depois de sair do shell: tela de login própria dele.
[default_session]
command = "pshellmaterial --greeter --state /var/lib/pshellmaterial-greeter"
user = "greeter"
EOF
chmod 644 "$R/etc/greetd/config.toml"
# diretório do greeter (dono: usuário greeter, criado pelo sysusers do greetd)
GREETER_UID=$(grep '^greeter:' "$R/etc/passwd" 2>/dev/null | cut -d: -f3)
[ -n "$GREETER_UID" ] || GREETER_UID=973   # fallback: sysusers padrão do greetd no Arch
mkdir -p "$R/var/lib/pshellmaterial-greeter"
chown "$GREETER_UID:$GREETER_UID" "$R/var/lib/pshellmaterial-greeter" 2>/dev/null || true
ok "greetd.toml (alarm/greeter) + dir greeter (uid $GREETER_UID)"
# grupos: video+input p/ alarm e greeter (shell dirige display/touch)
chroot "$R" /usr/sbin/usermod -aG video,input alarm 2>/dev/null || sed -i 's/^alarm:\([^:]*\):1000:\(.*\)$/alarm:\1:1000:\2,video,input/' "$R/etc/group"
chroot "$R" /usr/sbin/usermod -aG video,input greeter 2>/dev/null || sed -i "s/^greeter:\([^:]*\):\([0-9]*\):\(.*\)$/greeter:\1:\2:\3,video,input/" "$R/etc/group"
# confere nas linhas video/input (não nas linhas alarm/greeter!)
if grep '^video:' "$R/etc/group" | grep -q alarm && grep '^input:' "$R/etc/group" | grep -q greeter; then
    ok "grupos video/input (alarm + greeter)"
else
    warn "grupos video/input não conferiram — confira /etc/group"
fi

#──────────────────────────────────────────────────────────────────────────
step "6/7 systemd: greetd no lugar do display-manager"
#──────────────────────────────────────────────────────────────────────────
chroot "$R" /usr/bin/systemctl enable greetd.service 2>&1 | sed 's/^/  /' || true
ls "$R/etc/systemd/system/multi-user.target.wants/" | sed 's/^/    /'
chroot "$R" /usr/bin/pacman -Q gnome-shell 2>/dev/null | grep -q . && warn "gnome-shell ainda instalado" || ok "sem GNOME"
for d in dev proc sys; do
    mountpoint -q "$R/$d" 2>/dev/null && umount "$R/$d"
done

#──────────────────────────────────────────────────────────────────────────
step "7/7 imagem"
#──────────────────────────────────────────────────────────────────────────
if [ "$DO_IMAGE" = "1" ]; then
    sudo ROOTFS="$R" IMAGE="$BASE/arch-rootfs-pshell.img" bash "$BASE/scripts/build-image.sh" || { echo "ERRO no build da imagem"; exit 1; }
    img2simg "$BASE/arch-rootfs-pshell.img" "$BASE/arch-rootfs-pshell.sparse.img"
    xz -k -T0 -6 -c "$BASE/arch-rootfs-pshell.sparse.img" > "$BASE/releases/arch-rootfs-pshell.sparse.img.xz"
    ls -la "$BASE"/arch-rootfs-pshell*.img "$BASE/releases/"
    md5sum "$BASE/releases/arch-rootfs-pshell.sparse.img.xz"
else
    echo "  (--no-image: rootfs pronto em $R, imagem não gerada)"
fi
echo
echo "BUILD_PSHELL_DONE"
