# Porte de Arch Linux ARM — Samsung Galaxy Tab A 8.0 2019 (SM-T290 / gtowifi)

**STATUS: ✅ FUNCIONANDO** — flashado e verificado no dispositivo em 20/12/2026;
interface atual: **hyprphone** (shell Hyprland + quickshell; GNOME e
pShellMaterial abandonadas).
**UPDATE 31/12/2026 (hyprphone):** pShell abandonado, shell **hyprphone**
implementado e file transfer integrado ao Settings; gaveta vê apps flatpak
(Chrome), limpeza de pacotes e rootfs 13 GB → 7,2 GB — ver
[Atualizações 31/12](#atualizações-31122026-hyprphone). Imagem:
`arch-rootfs-hyprphone.sparse.img.xz` (release `v2026.12.31-hyprphone`).
**UPDATE 27/12/2026:** fixes de hardware (Wi-Fi, Bluetooth, rotação, GPU, áudio) —
ver [Correções 27/12](#correções-27122026). Imagem reconstruída:
`arch-rootfs.sparse.img` md5 `b9b1fb0dc7362c2bc0083a306f687813`.
**UPDATE 28/12/2026 (pShellMaterial — abandonado):** rotação automática validada, nova
página **Bluetooth** nas Configurações, **cartão SD** no gerenciador de
arquivos e **correções de Bluetooth** (tablet não aparecia / busca de
dispositivos / envio com Wi-Fi) — ver
[Atualizações 28/12](#atualizações-28122026-variante-pshellmaterial).
Imagem pshell reconstruída: md5 `185229102aaeb47504861d98bd82536a`.

> **Base do projeto:** [void-on-gtowifi](https://github.com/Kerem4838/void-on-gtowifi)
> de **Kerem ([`Kerem4838`](https://github.com/Kerem4838))** — kernel, fixes de
> hardware e receita de build. Créditos completos em [CREDITS.md](CREDITS.md).

## Estrutura do projeto

```
arch-port/
├── README.md            ← este arquivo
├── CREDITS.md           ← créditos (void-on-gtowifi/Kerem4838 = base)
├── .gitignore           ← exclui imagens grandes + rootfs/ do git
├── arch-rootfs.img            imagem ext4 raw hyprphone (9,3 GB — não flashar)
├── arch-rootfs-hyprphone.sparse.img   **imagem hyprphone para flash** (sparse)
├── releases/                  assets compactados p/ a aba Releases do GitHub
├── rootfs/                    árvore Arch hyprphone (trabalho/ajustes; fora do git)
├── rootfs-pshell/             árvore pShellMaterial (abandonada; fora do git)
├── configs/                   fstab + cartão SD (bin/ udev/ systemd/), +
│                              hyprphone/ (shell quickshell, Hyprland,
│                              .bash_profile e launcher do Settings),
│                              instalados pelo
│                              configure-rootfs.sh
├── scripts/
│   ├── configure-rootfs.sh    configs + swap + WiFi + units (histórico 20/12)
│   ├── pacman-install.sh      GNOME via chroot/qemu (histórico 20/12)
│   ├── post-install.sh        sudo, serviços, conflitos (histórico 20/12)
│   ├── fix-hardware.sh        **fixes 27/12** (idempotente) + rebuild
│   ├── build-pshell.sh        **rootfs pShellMaterial** (sem GNOME) + imagem
│   ├── build-image.sh         gera + verifica a imagem ext4 (ROOTFS/IMAGE)
│   ├── flash-arch.sh          flash via lk2nd fastboot
│   └── verify-device.sh       verificação ao vivo no tablet (5 itens)
├── kernel/
│   ├── README.md              a correção do painel + como compilar
│   ├── build-kernel.sh        **compilação do kernel do zero** (self-contained)
│   ├── Image                  kernel compilado (md5 0a6efe2d…)
│   ├── sdm429-samsung-gtowifi.dtb
│   ├── configs/               gtowifi_debian-ili9881c.config (2 painéis =y)
│   ├── patches/               patches do void-on-gtowifi (0001–0003 + driver JD9367)
│   ├── md5sums.txt
│   └── boot-installer/        kit de flash do kernel via lk2nd fastboot
│                              (install-kernel-fastboot.sh + imagens cache)
└── docs/
    ├── relatorio-tela-preta-SM-T290.md   diagnóstico/correção da tela preta
    ├── issue-upstream-void-on-gtowifi.md issue para o repo upstream
    └── logs/                            logs de build/instalação
```

## Correções 27/12/2026

Auditoria do rootfs Arch contra o rootfs Void funcional (mesmo kernel
7.2.8-gtowifi): módulos (574), firmware (251 arquivos), `modules.builtin` e
configs de hardware eram **idênticos** → os bugs estavam todos no userspace.
Corrigidos por [`scripts/fix-hardware.sh`](scripts/fix-hardware.sh) (idempotente):

| # | Bug | Causa | Correção |
|---|---|---|---|
| 1 | **Wi-Fi, Bluetooth, áudio e sensores (rotação) mortos** | `gtowifi-firstboot` rodava **uma única vez** (ConditionPathExists) e podia disparar antes do udev criar `/dev/disk/by-partlabel` → extração do firmware Qualcomm (wcnss/adsp/venus/modem/persist) falhava silenciosa e nunca mais tentava. Sem firmware: `wcn36xx`, `btqcomsmd`, ADSP e `qcom_smgr` não sobem — para sempre. O Void (runit) re-verificava a cada boot | `gtowifi-firstboot.sh` v2: espera udev (`by-partlabel` + `udevadm settle`) e re-executa a extração **todo boot** até o firmware existir (self-healing); unit sem condition + `Wants/After=systemd-udevd` |
| 2 | **GPU (renderização)** | Faltava o fix de ambiente do Void (`profile.d/99-gtowifi-gnome.sh`): `FD_MESA_DEBUG=noubwc` (freedreno sem UBWC), `GSK_RENDERER=cairo` (GTK4 GL quebrado na Adreno 5xx), `MUTTER_DEBUG_DISABLE_DIRECT_SCANOUT=1` (MDP5 sem direct scanout). No Arch (systemd) a sessão GNOME do GDM só recebe `environment.d` de forma confiável | Copiado para `profile.d` **e** criado `/etc/environment.d/99-gtowifi-gnome.conf` |
| 3 | **DNS / rede MARO** | `/etc/resolv.conf` era stub do systemd-resolved (`127.0.0.53`, desabilitado no device) e o `NetworkManager.conf` só tinha comentários (sem `plugins=keyfile`/`rc-manager`) | NM: `plugins=keyfile` + `dns=default` + `rc-manager=file`; resolv.conf com fallback 1.1.1.1/9.9.9.9 (NM sobrescreve com o DNS do DHCP) |
| 4 | **bluetooth / iio-sensor-proxy só sob demanda** | bluetooth.service só via ativação D-Bus `org.bluez`; iio-sensor-proxy só via gatilho udev `SYSTEMD_WANTS` (dependia dos sensores existirem) | Symlinks em `multi-user.target.wants` ( sobem no boot; Mutter 51 tem rotação nativa via SensorProxy, `orientation-lock=false` por padrão) |
| 5 | **Boot lento sem Wi-Fi** | `NetworkManager-wait-online` segurava ~45 s | Desabilitado (Void não tinha) |
| 6 | **Login manual no GDM** | Void entrava direto no desktop | `AutomaticLogin=alarm` no `custom.conf` |
| 7 | **Mixer/realtime de áudio** | Void tinha `alsactl restore` no boot + realtime p/ pipewire (2 GB de RAM) | Instalados `alsa-utils` + `rtkit` (chroot); novo `gtowifi-alsa-restore.service` (tenta até a sound card aparecer) |

**Verificação no device:** [`scripts/verify-device.sh`](scripts/verify-device.sh) — roda dentro
do tablet e confere os 5 itens (firmware extraído, wcn36xx/hci0/iio/DRI/card
ALSA, serviços, env da sessão):

```bash
scp scripts/verify-device.sh alarm@172.16.42.1:/tmp/
ssh alarm@172.16.42.1 'sh /tmp/verify-device.sh'
```

**Imagens (28/12/2026):**

| Arquivo | md5 | Observação |
|---|---|---|
| `arch-rootfs.img` | `3c2de1cc92d3cbf49ebc1eff048da333` | raw 6,9 GB (não flashar direto) |
| `arch-rootfs.sparse.img` | `b9b1fb0dc7362c2bc0083a306f687813` | **flashar esta** (sparse, 3,0 GB em disco) |

## Bluetooth: receber arquivos do celular (corrigido 27/12/2026)

Validado no dispositivo: foto do Redmi Note 13 (2,6 MB) recebida por
**Compartilhar → Bluetooth** e salva em `/home/alarm/Downloads` com
`transfer_complete()` do obexd. A cadeia de correções:

1. **`rfcomm.ko`** — o kernel de release não tinha `CONFIG_BT_RFCOMM`
   (sockets RFCOMM recusados, errno 93 → perfis OPP/FTP não subiam).
   Módulo compilado da mesma árvore+config (ver [`kernel/README.md`](kernel/README.md)),
   embutido nas imagens rootfs + `modules-load.d`. **O `Image` não mudou.**
2. **`obexd-gtowifi.service`** — obexd com `-s` (system bus) como usuário
   `alarm`, `--auto-accept`, gravações em `/home/alarm/Downloads` + política
   D-Bus (`/etc/dbus-1/system.d/obex-gtowifi.conf`) permitindo `alarm` dono
   de `org.bluez.obex` (a policy original do bluez só deixa root).
3. **Descobrir/parear permanentes** — `DiscoverableTimeout=0` +
   `PairableTimeout=0` no `main.conf` + `gtowifi-bt-discoverable.service`
   (`After=bluetooth.service`) — antes a visibilidade expirava em 180 s e o
   celular "não enxergava" o tablet.
4. **zram + swapfile** — o OOM do thumbnailer (glycin/Nautilus) matava o
   fluxo em tablets de 2 GB: zram 1 GB (prio 100) + swapfile 2 GB (prio 5,
   recriado com `dd` no firstboot v3 — o `mke2fs -d` furava o arquivo).
5. **Churn de áudio** — o bluetoothd reconectava A2DP/HFP em devices
   *trusted* e derrubava o OPP no meio. **Se um envio falhar: desconecte o
   áudio do tablet no celular ou `bluetoothctl trust off <MAC-do-celular>`.**

Uso: emparelhe uma vez (Configurações → Bluetooth); depois, no celular:
Compartilhar → **Bluetooth** (não usar Nearby Share/Mi Share — proprietários)
→ `gtowifi` → o arquivo cai em `/home/alarm/Downloads` (auto-accept).

## Botão Power + tela de bloqueio (27/12/2026)

- **Power = tela off/on instantânea** (não suspende mais): o culpado do
  suspend era o g-sd (`power-button-action='suspend'` — GNOME 51 trata o
  botão por conta própria mesmo com `HandlePowerKey=ignore` no logind).
  Correção em três camadas: logind `ignore` + g-sd `'nothing'` (via dconf
  de sistema `/etc/dconf/db/local.d/00-gtowifi`) + **`gtowifi-powerd`**
  (daemon estático próprio: toggle do backlight no KEY_POWER e, ao apagar,
  `loginctl lock-session` → **o próximo wake abre na tela de bloqueio
  estilo Android** (relógio + deslizar/senha)). Long-press continua
  poweroff (logind). Sem suspend → sem "demora pra voltar" nem "não volta
  de primeira".
- **Tela de bloqueio/desktop fluidos**: wallpaper do bloqueio = gradiente
  de 177 bytes (o padrão `adwaita-timed.xml` nem existia no GNOME slim);
  notificações no bloqueio off; e o lag do desbloqueio era o **wallpaper
  de 66 MP** do desktop (foto da câmera em 5760x11520 → trocado pela
  original 1600x1200). Animações globais mantidas LIGADAS.
- GL accelerator confirmada: `FD505` (freedreno) — nada de llvmpipe.

## Câmeras (27/12/2026 — estado final validado no tablet)

- **Frontal (GalaxyCore GC2375H, 1600x1200)** — ✅ **FUNCIONA**:
  - kernel probe OK; libcamera 0.7.2 enumera (`cam -l`)
  - **qcam**: viewfinder ao vivo a ~22 fps com debayer **EGL na GPU** (FD505)
  - **Captura JPEG via GStreamer** (validada — JPEGs reais de 1536x864):
    ```bash
    gst-launch-1.0 libcamerasrc ! video/x-raw ! videoconvert ! jpegenc \
        ! multifilesink location=$HOME/Pictures/foto-%03d.jpg
    ```
  - `cam` CLI: captura RAW SRGGB10 (`scripts/raw2jpg.py` converte)
  - **Yaml corrigido**: removido o algoritmo `Lut` do `gc2375h.yaml` — não
    existe no libcamera 0.7.2 do Arch (Void usa 0.8.0); com ele o ISP de
    software não iniciava e **nenhuma** câmera era enumerada
- **Traseira (GC8034 + lente GT9772)** — ❌ **não probe**: ENXIO na leitura
  do chip id mesmo com os reguladores ligados (AVDD 2,91 V no dmesg).
  Desabilitada no DTB de release (enquanto quebrada, o link pendurado no
  grafo V4L2 impede até a enumeração da FRONTAL). Bring-up documentado em
  [`docs/camera-traseira-notas.md`](docs/camera-traseira-notas.md).
- **Snapshot (app de câmera do GNOME)** — ❌ **bloqueado por plataforma**:
  depende do Camera portal; `IsCameraPresent` (property do portal 1.22.2)
  vale `false` — o portal monitora V4L2 "comum" e o camss é gerenciado pelo
  libcamera; o streaming V4L2→PipeWire do portal não funciona com câmera
  libcamera. Alternativas funcionais: **qcam** + a linha de comando acima.

Pilha instalada (nas duas variantes): `libcamera` + `libcamera-tools`
(`cam`, `qcam`) + `libcamera-ipa` + YAMLs do Void (gc2375h corrigido) +
`qt6-wayland` (qcam) + `loupe` + `gst-plugin-libcamera` (variante GNOME) +
usuário `alarm` no grupo `video`.

Uso:

```bash
cam -l                                          # lista câmeras
sudo cam -c 1 --capture=1 --file=/tmp/foto.jpg  # captura (SAI RAW Bayer!)
qcam                                            # viewfinder ao vivo (Qt/Wayland)
python3 scripts/raw2jpg.py foto.jpg saida.jpg   # RAW SRGGB10 -> JPEG (no PC)
```

> O pipeline "simple" do libcamera não faz debayer: a captura sai RAW
> (SRGGB10_CSI2P 10-bit MIPI-packed). O `raw2jpg.py` (descompactação MIPI +
> demosaic bilinear + gamma) converte para JPEG visualizável.

## Atualizações 28/12/2026 (variante pShellMaterial)

### Página de Configurações → Bluetooth

Nova página **Bluetooth** no shell (logo abaixo de Rede), estilo Android:
chave liga/desliga no topo, **dispositivos pareados** (toque =
conectar/desconectar, 🗑 = esquecer) e **dispositivos disponíveis** (toque =
parear, com o sinal de cada um) + "Pesquisar dispositivos". Feita em cima
do BlueZ via D-Bus (`src/services/bt.rs` do pShellMaterial): descoberta com
`bluetoothctl scan`, pareamento com agente `NoInputNoOutput` (o único que
funciona sem tela/teclado) e erros do BlueZ traduzidos ("o dispositivo
recusou o pareamento", "fora de alcance"). Um aparelho que recusa o
pareamento do lado dele (ex.: o alto-falante IDW25, `Remote User Terminated
Connection`) aparece com a mensagem em vez de travar a interface.

### Cartão SD no gerenciador de arquivos

O cartão aparece na **primeira tela do Arquivos**, ao lado de *This device*,
com as mesmas características (ícone `sd_card`, espaço livre + barra, toque
para abrir). O tablet não tinha automount — e não era só falta de
configuração: o `udisks2` sozinho não monta nada, e o **`udev` não pode
montar** (o sandbox do `systemd-udevd` não tem `CAP_SYS_ADMIN` → `mount:
permission denied`). A receita, em três peças:

1. **`98-gtowifi-automount.rules`** — o udev vê a partição com sistema de
   arquivos aparecer (microSD `mmcblk1*` ou USB; o disco do sistema
   `mmcblk0` fica de fora, o filtro é dentro do script) e **pede ao
   systemd**: `TAG+="systemd"`, `SYSTEMD_WANTS=gtowifi-automount@%k.service`
   (no remove: `systemctl start --no-block gtowifi-desmontar@%k.service`).
2. **`gtowifi-automount@.service`** roda o `gtowifi-automount` como root:
   monta em `/run/media/alarm/<rótulo>` com `uid=1000,gid=1000,umask=000`
   (arquivos do `alarm`, como no Android), só para `vfat/exfat/f2fs/ext*`.
3. Ao **retirar**, o `gtowifi-desmontar` desmonta e remove a pasta — o
   cartão some do Arquivos junto com ele.

No pShellMaterial, `cards()` do `storage.rs` agora procura os cartões em
**qualquer** `/media/*` e `/run/media/*` (não só na pasta do usuário) e a
primeira tela do Arquivos **atualiza a cada segundo** — cartão colocado ou
retirado com o Arquivos aberto aparece (ou some) sozinho.

Arquivos: `configs/udev/98-gtowifi-automount.rules`,
`configs/bin/gtowifi-{automount,desmontar}`,
`configs/systemd/gtowifi-{automount,desmontar}@.service` — instalados nas
duas variantes pelo [`scripts/configure-rootfs.sh`](scripts/configure-rootfs.sh).

**Testado no tablet:** add → monta em `/run/media/alarm/MXT-USB` (dono
`alarm`, 777 no vfat), remove → desmonta e some, add → monta de novo.

### Correções de Bluetooth (28/12/2026 — tarde)

Três problemas distintos, diagnosticados e corrigidos no tablet:

1. **"O tablet não aparece no celular para enviar arquivo"** — o `/home/alarm/Downloads`
   tinha sumido do home; sem a pasta o `obexd` morre no boot
   (`Unable to setup root folder`) em restart-loop até `start-limit-hit`, e
   **sem obexd o serviço OPP (0x1105) sai do SDP** — o celular nem lista o
   aparelho. Correção à prova de falhas na unit:
   `ExecStartPre=/usr/bin/mkdir -p /home/alarm/Downloads` (em
   `configs/systemd/obexd-gtowifi.service`, nas duas árvores e no
   `configure-rootfs.sh`). **Validado:** UUID OPP de volta, arquivo recebido.

2. **"Search for devices não acha nada"** — o botão usava
   `bluetoothctl --timeout 4 scan on`; a varredura Bluetooth (GIAC inquiry
   salta por 79 canais) só responde após até **~10,24 s**, então em 4 s
   nenhum dispositivo novo era ouvido. No pShellMaterial (`bt.rs`):
   `--timeout 4` → **`--timeout 12`**. **Validado no tablet:** 4 s → 0
   achados; 12 s → `NEW Device F4:4E:FD:93:17:48 "Tronsmart Trip"` (o fone
   que não aparecia). A página mostra "Looking for devices…" durante os 12 s.

3. **Envio lento/falhando com Wi-Fi ligado** — contenção Wi-Fi/BT no chip
   combo WCN36xx (MESMA antena; MARO em 2,4 GHz can. 6, mesma banda do
   Bluetooth). **Teste A/B com a foto de 2,6 MB:**
   | Wi-Fi do tablet | Resultado |
   |---|---|
   | ligado (3×) | 2 falhas após o 1º bloco + 1 sucesso em ~5 min (~9 KB/s) |
   | **desligado** | **30 s** (~88 KB/s), limpo |
   Com Wi-Fi ligado + power-save do Wi-Fi desabilitado o envio passou a
   funcionar em **29 s** — o gatilho das falhas restantes estava no
   **celular** (Redmi com Wi-Fi ligado em 2,4 GHz transmitindo junto).
   **Receita: para enviar arquivo grande, desligue o Wi-Fi do CELULAR** (o
   tablet pode ficar com Wi-Fi ligado). Escaneamentos não eram o problema:
   nenhum `RequestScan`/bgscan ativo nas janelas de falha.

### File transfer — arquivos pelo cabo USB (MTP, 28/12/2026)

Nova página **Connected devices** em Configurações (logo abaixo de
Bluetooth), com a chave **File transfer**: ligada, o tablet aparece no
gerenciador de arquivos do computador pelo cabo (MTP), como no Android —
navegar e copiar para/vim de *Documents, Downloads, Pictures, Music, Movies*
e do cartão SD — a lista de pastas é feita ao ligar, então um cartão
colocado depois só aparece desligando e ligando a chave de novo. **A rede
pelo mesmo cabo continua
funcionando** (SSH em 172.16.42.1): o gadget é desamarrado só no instante de
acrescentar/retirar a função e o IP volta na hora.

Portado do **Cheip OS** (`system/cheip-usb`, `usb files on|off`) para o
gadget `gtowifi`, em quatro peças:

1. **`configs/sbin/gtowifi-mtp`** (`on|off|status`) — monta o *functionfs*
   em `/dev/ffs-mtp`, escreve `/etc/umtprd/umtprd.conf` (as pastas do
   `alarm` + o SD montado, `no_inotify 0x1`, buffers de 16 KB — o inotify
   com a home inteira e buffers de 1 MB travou o Cheip OS), sobe o `umtprd`,
   espera os endpoints existirem, desamarra o UDC, liga a função `ffs.mtp`
   ao lado do `ecm.usb0` em `configs/c.1/`, reamarra e devolve
   172.16.42.1/24. Se o bind falhar, desfaz tudo e mantém só a rede. O
   estado fica em `/var/lib/gtowifi/mtp`; o `gtowifi-usb-gadget.sh` o
   reaplica no boot (ligou, continua ligado).
2. **`configs/bin/umtprd`** — uMTP-Responder 1.8.1, que não está nos
   repositórios do Arch Linux ARM: `scripts/build-umtprd.sh` compila (cross
   `aarch64-linux-gnu-gcc` ou `--native` no próprio tablet).
3. **`configs/sudoers/gtowifi-mtp`** — um único comando sem senha
   (`alarm ALL=(root) NOPASSWD: /usr/local/sbin/gtowifi-mtp`), só para a
   chave do shell; todo o resto continua sendo root.
4. **pShellMaterial** — `src/services/mtp.rs` (estado pelo marcador, que o
   usuário lê sem sudo; a chave roda `sudo -n gtowifi-mtp on|off`) e a
   página no `src/launcher/settings.rs` + `src/native/prefs.rs`.

**Testado no tablet (28/12):** `gtowifi-mtp on` → o PC (Ubuntu 26.04)
enumerou `1d6b:0104` com a interface *Imaging* (classe 6) junto do ECM e o
gvfs montou `Samsung_SM-T290_Void_Linux_USB_Ethernet_gtowifi-void`;
`gio list` mostrou as cinco pastas + `SD MXT-USB`; leu a foto de 2,6 MB e
gravou um arquivo em `Downloads` (dono `alarm`, conteúdo certo).
`gtowifi-mtp off` → função saiu, `umtprd` morto, marcador removido, rede
intacta. Log em `/var/log/gtowifi-mtp.log`.

> Não está nas imagens da release `v2026.12.28` (que já tinham sido
> publicadas); vem na próxima. No tablet de teste está instalado.

## Atualizações 31/12/2026 (hyprphone)

- **pShell abandonado** — a interface passa a ser o **hyprphone** (Hyprland +
  quickshell): gaveta de apps, dock, lock screen, quick settings, recents e
  Settings com páginas. A config vive em `configs/hyprphone/` (nandoroid +
  `.config/hypr` + `.bash_profile` + launcher do Settings) e é instalada pelo
  `configure-rootfs.sh`.
- **File transfer integrado ao hyprphone** — tile nos Quick Settings e página
  **USB & file transfer** no Settings (`FileTransferStatus` → script
  `gtowifi-file-transfer` → backend `gtowifi-mtp` + `umtprd`). O app GNOME
  File Transferitor foi removido (o backend permanece).
- **Ícone do Settings na gaveta** — `hyprphone-settings.desktop` + ícone
  customizado, abre o Settings direto (igual ao Android).
- **Apps flatpak na gaveta** — `XDG_DATA_DIRS` exportado no `.bash_profile`
  com os exports do flatpak: o Chrome aparece e **novos flatpaks entram na
  gaveta sem reiniciar o shell** (o quickshell monitora a pasta).
- **Correções do shell** — página USB (imports, `SettingSection`,
  `SwitchRow`), menu de long-press dos ícones (Hide/Pin/App info),
  `FileTransferStatus` reescrito com `FileView`, refiltro da gaveta ao mudar
  `hidden-apps.json`.
- **Limpeza do Arch** — 119 pacotes removidos (toolchains gcc/clang/rust/go,
  Waydroid, fontes CJK, extras GNOME/KDE, caches): 675 → 556 pacotes;
  rootfs 13 GB → **7,2 GB** (imagem ~16 GB → **9,3 GB**).
- **Imagem:** `arch-rootfs-hyprphone.sparse.img.xz` na release
  `v2026.12.31-hyprphone`.

## Resultado final (verificado via SSH 172.16.42.1)

- **Login:** `alarm` / `alarm` (root: `alarm`)
- **Kernel:** `7.2.8-gtowifi-gbfc65082a364-dirty` (build próprio, painel ILI9881C)
- **Painel:** `CONFIG_DRM_PANEL_SAMSUNG_GTOWIFI_ILI9881C_LD=y` + `JD9367_TXD=y` (built-in)
- **GNOME Shell 51.2** + GDM + Wayland
- **Swap 2 GB** ativo (`/swapfile`)
- **Disco:** 23 GB (resize2fs no firstboot)
- **WiFi:** nenhuma rede vem salva na imagem (privacidade — conecte em
  Configurações → WiFi); **SSH:** `alarm@172.16.42.1` (via USB gadget,
  funciona sem WiFi)
- **USB gadget:** 172.16.42.1/24 + dnsmasq (caminho de SSH sem WiFi)
- **Firmware qcom:** extraído no firstboot (89 arquivos)

### Acesso SSH via USB (sem Wi-Fi)

O `gtowifi-usb-gadget.service` (nas **duas variantes**, sobe no boot) expõe
um gadget Ethernet CDC-ECM: tablet em **`172.16.42.1/24`** + dnsmasq DHCP
para o PC (`172.16.42.x`):

```bash
# 1. cabo USB tablet ↔ PC
# 2. o PC ganha IP 172.16.42.x automaticamente
ssh alarm@172.16.42.1
#    usuário: alarm   senha: alarm   (root: alarm / alarm)
```

Caminho de resgate quando o Wi-Fi não sobe. Via Wi-Fi: `ssh
alarm@<ip-do-tablet>`. **Troque as senhas** (`passwd` / `sudo passwd
root`) em uso sério.

## Compilação do kernel

O kernel (`7.2.8-gtowifi-gbfc65082a364-dirty`, com **os dois drivers de
painel** ILI9881C + JD9367) está pronto em [`kernel/Image`](kernel/Image) +
[`kernel/sdm429-samsung-gtowifi.dtb`](kernel/sdm429-samsung-gtowifi.dtb) e a
compilação do zero é reproduzível com
[`kernel/build-kernel.sh`](kernel/build-kernel.sh) (receita do
void-on-gtowifi + correção ILI9881C). Detalhes, md5s e o instalador via
fastboot da partição CACHE: [`kernel/README.md`](kernel/README.md).

Para flashar o kernel (partição CACHE, independente do rootfs):

```bash
cd kernel/boot-installer
./install-kernel-fastboot.sh            # ILI9881C (tela liga)
```

## Créditos

**A base deste projeto é o [void-on-gtowifi](https://github.com/Kerem4838/void-on-gtowifi),
de Kerem ([`Kerem4838`](https://github.com/Kerem4838))** — o port do Void OS
para o gtowifi (kernel, fixes de hardware, firstboot de firmware, gadget
USB, áudio UCM2). Este porte o leva para o Arch Linux ARM + systemd e
corrige o painel ILI9881C. Lista completa em [CREDITS.md](CREDITS.md).

## Release no GitHub (assets)

As imagens **não** ficam na árvore do git (`.gitignore`): elas vão para a
aba **Releases**. Em `releases/` (geradas localmente):

| Asset | md5 | Conteúdo |
|---|---|---|
| `lk2nd-msm8952.img` (raw) | `44688c9867197a65dd35ee0f2f4668e7` | Second stage loader [lk2nd 23.1](https://github.com/msm8916-mainline/lk2nd/releases/tag/23.1) → partição BOOT (instalação limpa/recuperação) |
| `arch-boot-cache-ili9881c.img.xz` | `0ce918002ee96c713615e2d8561a1919` | Kernel de release (cd139cef, 2 painéis + binder) — partição CACHE |
| `arch-rootfs-gnome.sparse.img.xz` | `01dee40946315997bcd22bf82b5bd887` | Rootfs **GNOME** (28/12/2026, com todos os fixes; **sem credenciais de Wi-Fi**) |
| `arch-rootfs-pshell.sparse.img.xz` | `185229102aaeb47504861d98bd82536a` | Rootfs **pShellMaterial** (sem GNOME, 749 MB; **sem credenciais de Wi-Fi**) — ver abaixo |

> **Privacidade (28/12):** nenhuma imagem vem com rede Wi-Fi salva —
> `MARO.nmconnection` (com senha) foi removido do repo, das árvores e de
> dentro das imagens. Conecte em Configurações → WiFi no primeiro boot.

Flash (tablet em lk2nd fastboot, Vol− no boot):

```bash
xz -dk arch-boot-cache-ili9881c.img.xz   # só se for trocar o kernel
fastboot flash cache arch-boot-cache-ili9881c.img
xz -dk arch-rootfs-gnome.sparse.img.xz   # (ou a variante pshell)
fastboot flash userdata arch-rootfs-gnome.sparse.img
fastboot reboot
```

## Variante pShellMaterial (sem GNOME)

[`scripts/build-pshell.sh`](scripts/build-pshell.sh) gera um segundo
rootfs com o **[pShellMaterial](https://github.com/apexsur/pShellMaterial)**
(shell Material 3 estilo Android, Rust, ele mesmo é o servidor Wayland —
feito para "small, slow devices", AGPL-3.0) como interface, **sem GNOME**:

- binário do shell: DEB arm64 do release v26.12.6 (**estático** aarch64 →
  roda direto no Arch ARM; Arch ARM não tem pacote pronto upstream)
- terminal: **arara** 26.12.7 (glibc, só libc/libgcc)
- login: **greetd** (boot direto como `alarm`, lock screen com PIN; usuário
  `greeter` na tela de login) — no lugar do GDM
- mantém todos os fixes de hardware (firstboot, USB gadget, áudio UCM2,
  NetworkManager, bluetooth, sensores)
- uso: `cp -a rootfs rootfs-pshell && sudo bash scripts/build-pshell.sh`

**Validado no tablet em 27/12/2026** (flash + boot + SSH): pshellmaterial
rodando via greetd, Wi-Fi wcn36xx **conectado**, Bluetooth hci0, GPU
`/dev/dri/card1+renderD128`, áudio card `samsung-gtowifi`, 4 devices IIO
(qcom_smgr), firmware extraído no firstboot, rootfs redimensionado (23 GB).

**Binário customizado (27–28/12/2026):** o `/usr/bin/pshellmaterial` da
árvore pshell é build próprio de **pShellMaterial HEAD (26.12.7-dev,
`9369933`) + patches gtowifi** (branch `gtowifi-rotation-dbus` em
`/mnt/projetos/pShellMaterial`, commits `724dfec` (rotação via D-Bus),
`35d8c9f` (página Bluetooth + cartão SD) e `e77e269` (busca de
dispositivos com scan de 12 s)):

- **rotação:** quando não existe acelerômetro *poll* no sysfs (caso do
  qcom-smgr), o `watch()` lê `AccelerometerOrientation` do
  **iio-sensor-proxy via D-Bus** (mesma fonte dos bridges iio-hyprland),
  mapeando `normal→0, bottom-up→2, left-up→3,
  right-up→1` — **calibração confirmada no device em 28/12: os dois eixos
  giram corretamente**. O `ClaimAccelerometer`/`ReleaseAccelerometer` é
  requisitado/liberado junto (sem isso o SensorProxy fica "preso" para os
  outros).
- **busca Bluetooth:** `bt.rs` usa `bluetoothctl --timeout 12 scan on` (o
  GIAC inquiry leva até ~10,24 s; com 4 s nenhum dispositivo novo era
  ouvido — validado no tablet).

Build: `packaging/build.sh arm64` (musl estático, rustup). A árvore
pshell também ganhou `iio-sensor-proxy` (+libssc/protobuf, mirror
reencaixou) com symlink de enable. Nesta mesma build entraram as páginas de
**Bluetooth** e o **cartão SD** no Arquivos (ver [Atualizações
28/12](#atualizações-28122026-variante-pshellmaterial)).

### Duas observações da validação

1. **Rotação automática no pshell era limitação upstream e foi contornada:**
   o `src/screen/turn.rs` original do pshell procura `in_accel_x_raw`
   (interface *poll* do IIO), mas o acelerômetro do gtowifi
   (`qcom-smgr-accel`) expõe só a interface *buffer*
   (`scan_elements/in_accel_x_en`…). O patch acima resolve lendo o
   iio-sensor-proxy via D-Bus — **vale reportar em
   <https://github.com/apexsur/pShellMaterial/issues>** (o fix beneficiaria
   qualquer dispositivo com sensor via SensorProxy). Na variante GNOME a
   rotação sempre funcionou (Mutter consome o iio-sensor-proxy).
2. **`iio-sensor-proxy` reinstalado na variante pshell** (27/12, noite): a
   remoção em cascata do GNOME o levou (era dependência do grupo gnome) e a
   reinstalação ficou bloqueada por um 404 transitório do mirror Arch ARM
   (`protobuf-37.0-1`); quando o mirror reencaixou, `pacman -S
   iio-sensor-proxy` entrou com symlink de enable — **é ele que alimenta a
   rotação do pshell e do GNOME**. `bluez-obex` e `hicolor-icon-theme`
   (também atingidos pela cascata) já tinham sido reinstalados.

## Reflash / ajustes

```bash
# lk2nd fastboot: segure VOL− no boot até a tela branca com letras
cd /mnt/projetos/arch-port
fastboot flash userdata arch-rootfs.sparse.img   # (sparse! raw falha)
fastboot reboot
```

## Ajustes importantes descobertos no caminho

1. **Pacman 7 + Landlock:** kernel sem `CONFIG_SECURITY_LANDLOCK` (e qemu-user
   não repassa os syscalls) → `DisableSandbox` no `pacman.conf`
2. **`/etc/mtab → /proc/1/mounts`:** dentro do chroot, `/proc/self/mounts` não
   tem a raiz `/` → libalpm não acha o mountpoint do cachedir
3. **ALARM:** `webkit2gtk` (4.0) exige `libsoup` inexistente → `IgnorePkg` +
   lista explícita do grupo gnome (sem gnome-books/gnome-boxes)
4. **GNOME mínimo:** apps como epiphany/maps/weather/software removidos
   (rootfs 9,5 → 5,3 GB) — só o essencial, como o Void
5. **Swap com `dd`, não `fallocate`:** a cópia via `mke2fs -d` gera holes e o
   `swapon` recusa ("ele parece ter buracos") → recriar com
   `dd if=/dev/zero of=/swapfile bs=1M count=2048 && mkswap && swapon`
6. **Imagem raw falha no fastboot** ("invalid sparse header") → converter com
   `img2simg arch-rootfs.img arch-rootfs.sparse.img`
7. **`onboard-autostart.desktop`** conflita com o pacote `onboard` → remover o
   do overlay antes de instalar

## Rollback para Void

O `userdata.img` do release `gtowifi-void-gnome-odin.tar.xz` restaura o Void:
`fastboot flash userdata userdata.img` (sparse via `img2simg` se necessário).
