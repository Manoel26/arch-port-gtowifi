# Release — Arch Linux ARM no Samsung Galaxy Tab A 8.0 (2019) Wi-Fi (SM-T290 / `gtowifi`)

**Data:** 27–28/12/2026 · **Kernel:** mainline 7.2.8 (`7.2.8-gtowifi-gbfc65082a364-dirty`)

Porte de Arch Linux ARM (GNOME ou pShellMaterial) para o SM-T290, sobre a
base do [void-on-gtowifi](https://github.com/Kerem4838/void-on-gtowifi).
Kernel com **os dois drivers de painel** (ILI9881C + JD9367 — o aparelho
existe com os dois; o stock `aboot` detecta por ID a cada boot), binder
Android habilitado e fixes de hardware herdados/portados da base Void.

## Assets desta release

| Arquivo | md5 | Para que serve |
|---|---|---|
| `lk2nd-msm8952.img` (322 KB, **raw**) | `44688c9867197a65dd35ee0f2f4668e7` | Partição **BOOT**: second stage loader [lk2nd 23.1](https://github.com/msm8916-mainline/lk2nd/releases/tag/23.1) (mesmo do void-on-gtowifi). Só para instalação limpa/recuperação: `fastboot flash boot lk2nd-msm8952.img`. Quem já bootiza Arch **não precisa** |
| `arch-boot-cache-ili9881c.img.xz` (21 MB) | `0ce918002ee96c713615e2d8561a1919` | Partição **CACHE**: kernel 7.2.8 (2 painéis + binder), DTB ILI9881C, extlinux com fallback JD9367 embutido |
| `arch-rootfs-gnome.sparse.img.xz` (921 MB) | `01dee40946315997bcd22bf82b5bd887` | Partição **USERDATA**: rootfs Arch + **GNOME 51** (Wayland) — **sem credenciais de Wi-Fi** (28/12) |
| `arch-rootfs-pshell.sparse.img.xz` (749 MB) | `185229102aaeb47504861d98bd82536a` | Partição **USERDATA**: rootfs Arch + **pShellMaterial** (shell Material 3 estilo Android, sem GNOME) — **sem credenciais de Wi-Fi** (28/12) |

> As duas imagens de rootfs são **sparse** (`fastboot flash userdata` exige
> sparse; a raw falha com "invalid sparse header"). Descompacte antes:
> `xz -dk arquivo.xz`.

## Instalação (lk2nd fastboot)

> **lk2nd (partição BOOT)** — só para **instalação limpa** (tablet sem
> lk2nd, ex.: voltando do firmware stock): `fastboot flash boot
> lk2nd-msm8952.img` (raw, sem descompactar). **Atenção:** substitui o
> aboot de estoque. Quem já tem lk2nd instalado (o tablet bootando Arch)
> **pula** esta etapa — o lk2nd do release é o mesmo 23.1 do
> void-on-gtowifi.

1. Entre no **lk2nd fastboot**: reinicie o tablet **segurando Vol−** até a
   tela branca com letras (ou desligue ~15 s e ligue segurando Vol−).
2. No PC, na pasta dos assets descompactados:

```bash
# kernel (CACHE) — só se for trocar (a variante ILI9881C já traz o
# fallback JD9367 no menu do extlinux)
fastboot flash cache arch-boot-cache-ili9881c.img

# rootfs (USERDATA) — escolha UMA das variantes:
fastboot flash userdata arch-rootfs-gnome.sparse.img    # GNOME
# ou
fastboot flash userdata arch-rootfs-pshell.sparse.img   # pShellMaterial

fastboot reboot
```

3. Primeiro boot: o sistema extrai o firmware Qualcomm (wcnss/adsp/venus/
   modem/persist) das partições de estoque **do próprio tablet** (nenhum
   blob proprietário é redistribuído aqui), redimensiona o rootfs para os
   23,4 GB e sobe a interface.

## Login / acesso

- **Usuário:** `alarm` / `alarm` (root: `alarm`) — auto-login no boot
- **WiFi:** nenhuma rede vem salva na imagem (privacidade) — conecte em
  Configurações → WiFi ou `nmcli device wifi connect <SSID> password <senha>`
- **pShellMaterial:** boot direto no shell (lock screen com PIN); terminal
  embutido: **arara**; saí da sessão → tela de login do greetd
- **GNOME:** GDM com auto-login; rotação automática via iio-sensor-proxy

### SSH via USB (sem Wi-Fi)

O tablet expõe um gadget Ethernet CDC-ECM
(`gtowifi-usb-gadget.service` — sobe no boot nas **duas variantes**):

1. Conecte o cabo USB entre o tablet e o PC
2. O PC recebe um IP `172.16.42.x` (dnsmasq do tablet serve DHCP; o tablet
   é **`172.16.42.1`**)
3. Entre por SSH:

```bash
ssh alarm@172.16.42.1
#   usuário: alarm    senha: alarm    (root: alarm / alarm)
```

Funciona **mesmo sem Wi-Fi** — é o caminho de resgate quando a rede não
sobe. Via Wi-Fi: `ssh alarm@<ip-do-tablet>`. **Troque as senhas**
(`passwd` e `sudo passwd root`) se o tablet sair do ambiente de teste.

## Rollback

- **Voltar ao Android/Void:** `fastboot flash userdata userdata.img`
  (imagem do release correspondente; sparse via `img2simg` se necessário)
- **Kernel JD9367 (unidades com esse painel):** menu do lk2nd → entrada de
  fallback, ou `kernel/boot-installer/install-kernel-fastboot.sh --revert`

## Correções incluídas (27/12/2026)

1. **Firstboot self-healing:** extração de firmware à prova de corrida com o
   udev + retry a cada boot (na imagem original, falhava silenciosa uma vez
   e WiFi/BT/áudio/sensores morriam para sempre)
2. **GPU/tela:** `FD_MESA_DEBUG=noubwc`, `GSK_RENDERER=cairo`,
   `MUTTER_DEBUG_DISABLE_DIRECT_SCANOUT=1` (profile.d + environment.d)
3. **NetworkManager:** `plugins=keyfile` + `rc-manager=file` + resolv.conf
   válido (DNS)
4. **bluetooth + iio-sensor-proxy** habilitados no boot
5. **Boot mais rápido:** NetworkManager-wait-online desabilitado
6. **alsa-utils + rtkit + restore do mixer** no boot
7. **Transferência de arquivos Bluetooth (OPP)** — `rfcomm.ko` compilado do
   mesmo kernel (CONFIG_BT_RFCOMM não existia → errno 93 nos sockets RFCOMM);
   `obexd-gtowifi.service` (system bus, auto-accept, grava em
   `/home/alarm/Downloads`) + política D-Bus para o usuário `alarm`;
   `DiscoverableTimeout=0`/`PairableTimeout=0` + serviço que mantém o
   adaptador visível (antes expirava em 180 s). Validado: foto de 2,6 MB do
   Redmi Note 13 recebida com `transfer_complete()`
8. **Memória/swap** — zram 1 GB (prio 100) + swapfile 2 GB (prio 5): sem
   isso o OOM matava o thumbnailer (e derrubava transfers) num tablet de
   2 GB. O firstboot v3 recria o swapfile com `dd` quando o `mke2fs -d`
   deixa "buracos" que o `swapon` recusa (auto-cura em todo flash novo)
9. **Câmeras** — pilha libcamera 0.7.2 (`cam`/`qcam`) + `libcamera-ipa` +
   YAMLs dos sensores (gc2375h/gc8034, do void-on-gtowifi, **com o
   algoritmo `Lut` removido** — não existe no 0.7.2 do Arch e impedia
   QUALQUER câmera de ser enumerada) + qt6-wayland + loupe +
   gst-plugin-libcamera + grupo `video`. **Frontal GC2375H funcional**
   (validada no tablet): qcam com viewfinder ~22 fps (debayer EGL na GPU)
   e captura JPEG via `libcamerasrc ! videoconvert ! jpegenc`. **Traseira
   GC8034**: probe falha (ENXIO no chip id apesar dos reguladores ligados)
   e o link pendurado impede a enumeração da frontal → desabilitada no DTB
   de release; bring-up documentado em `docs/camera-traseira-notas.md`.
   **Snapshot** (app GNOME): bloqueado — depende do Camera portal
   (`IsCameraPresent=false`; streaming V4L2→PipeWire incompatível com
   câmera gerenciada pelo libcamera)
10. **Botão Power = tela off/on** (não suspende): g-sd
    `power-button-action='nothing'` + logind `ignore` + **`gtowifi-powerd`**
    (toggle do backlight + `loginctl lock-session` ao apagar → wake abre na
    tela de bloqueio estilo Android). Tela de bloqueio/desktop fluidos:
    wallpaper gradiente de 177 B no bloqueio, notificações off, e o lag do
    desbloqueio eliminado (o wallpaper do desktop era uma foto de 66 MP).
    Tudo via `/etc/dconf/db/local.d/00-gtowifi` (dconf de sistema)

## Novidades 28/12/2026 (variante pShellMaterial)

1. **Rotação automática corrigida** — o pshell não achava o acelerômetro
   (interface *poll* do IIO não existe no `qcom-smgr-accel`); o `turn.rs`
   passou a ler `AccelerometerOrientation` do **iio-sensor-proxy via D-Bus**
   (com `ClaimAccelerometer`/`ReleaseAccelerometer`), mapeando
   `normal→0, bottom-up→2, left-up→3, right-up→1`. **Validado nos dois
   eixos no tablet.**
2. **Página Configurações → Bluetooth** (logo abaixo de Rede, estilo
   Android): chave liga/desliga, lista de **dispositivos pareados**
   (toque = conectar/desconectar, 🗑 = esquecer), **dispositivos
   disponíveis** com sinal (toque = parear) e "Pesquisar dispositivos".
   Serviço novo `src/services/bt.rs` (BlueZ via D-Bus + `bluetoothctl`),
   agente `NoInputNoOutput`, erros do BlueZ em português.
3. **Cartão SD no gerenciador de arquivos** — aparece na primeira tela ao
   lado de *This device* (ícone, espaço livre + barra, toque para abrir).
   O `udev` não pode montar sozinho (sandbox do `systemd-udevd` sem
   `CAP_SYS_ADMIN`), então a regra `98-gtowifi-automount.rules` pede ao
   **systemd** (`SYSTEMD_WANTS` → `gtowifi-automount@.service`), que monta
   em `/run/media/alarm/<rótulo>` (`uid=1000,umask=000`); na retirada,
   `gtowifi-desmontar@.service` desmonta e some com a pasta. No pshell,
   `cards()` procura em qualquer `/media/*` e `/run/media/*` e a primeira
   tela atualiza a cada segundo. **Testado:** add → monta, remove → some,
   add → monta de novo.
4. **Bluetooth: tablet não aparecia no celular** — o `/home/alarm/Downloads`
   sumiu do home e o `obexd` morria em restart-loop sem a pasta, tirando o
   **serviço OPP do SDP** (o celular não listava o aparelho). Unit à prova
   de falhas: `ExecStartPre=mkdir -p /home/alarm/Downloads`
   (`configs/systemd/obexd-gtowifi.service` + `configure-rootfs.sh`).
   **Validado:** UUID OPP 0x1105 de volta no SDP.
5. **Bluetooth: "Search for devices" não achava nada** — o scan usava
   `bluetoothctl --timeout 4`, curto demais (o inquiry Bluetooth leva até
   ~10,24 s). No pShellMaterial (`bt.rs`): `--timeout 12`. **Validado:**
   4 s → 0 achados; 12 s → achou o "Tronsmart Trip" que não aparecia.
6. **Envio de arquivo com Wi-Fi ligado falhava/lento** — contenção Wi-Fi/BT
   no chip combo WCN36xx (MARO em 2,4 GHz). A/B na foto de 2,6 MB: Wi-Fi
   ligado → falhas ou ~5 min; Wi-Fi desligado → 30 s. Com o power-save do
   Wi-Fi desabilitado e o **Wi-Fi do celular** desligado, passou a enviar
   em **29 s com o Wi-Fi do tablet ligado**. Receita documentada no README:
   desligue o Wi-Fi do celular para transferências grandes.
7. **Privacidade: nenhuma credencial de Wi-Fi nas imagens** — a conexão
   `MARO.nmconnection` (com a senha) saiu do `configs/`, das duas árvores de
   rootfs e de **dentro das imagens de release** (ambas reconstruídas em
   28/12; md5 novos nas tabelas acima). No primeiro boot: conectar em
   Configurações → WiFi ou `nmcli device wifi connect <SSID> password <senha>`.
   O aparelho de teste mantém a própria rede salva.
8. **File transfer pelo cabo USB (MTP)** — portado do Cheip OS
   (`cheip-usb`, `usb files on|off`) para o gadget `gtowifi`: nova página
   **Connected devices** no pshell (chave *File transfer*) e o script
   `gtowifi-mtp on|off|status`, que acrescenta a função `ffs.mtp` ao lado
   do `ecm.usb0` (FunctionFS + uMTP-Responder 1.8.1, compilado porque não
   está nos repos do ALARM) e devolve 172.16.42.1 na hora — **a rede pelo
   cabo continua funcionando**. expõe *Documents, Downloads, Pictures,
   Music, Movies* e o cartão SD; o estado (`/var/lib/gtowifi/mtp`) é
   reaplicado no boot. **Testado:** o PC montou o tablet via gvfs, leu a
   foto de 2,6 MB e gravou um arquivo; `off` removeu a função sem derrubar
   a rede. *(Não está nas imagens desta release — virá na próxima.)*

## Limitações conhecidas (variante pShellMaterial)

- **Transferência Bluetooth grande (OPP):** contenção Wi-Fi/BT no chip combo
  WCN36xx — com o Wi-Fi do **celular** ligado em 2,4 GHz o envio falha ou
  cai para ~9 KB/s. **Receita: desligue o Wi-Fi do celular** antes de enviar
  (o tablet pode ficar com Wi-Fi ligado; validado: 29 s para 2,6 MB).
  Detalhes na seção "Correções de Bluetooth" do README.
- O restante foi validado no dispositivo em 27–28/12/2026: boot no pshell
  via greetd, Wi-Fi conectado, BT hci0, GPU DRI, áudio ADSP, sensores IIO,
  firmware extraído no firstboot, resize do rootfs, **rotação automática
  (28/12)**, **página Bluetooth + busca de dispositivos (28/12)** e
  **cartão SD (28/12)**.
- **Câmera traseira** desabilitada no DTB de release (probe falha —
  bring-up em `docs/camera-traseira-notas.md`); a **frontal** funciona.
- **Snapshot** (app GNOME) bloqueado pelo portal da câmera (ver item 9
  acima).

## Créditos (resumo — completo em CREDITS.md do repositório)

- **Kerem ([Kerem4838](https://github.com/Kerem4838))** —
  [void-on-gtowifi](https://github.com/Kerem4838/void-on-gtowifi): **a base
  deste projeto** (kernel, fixes de hardware, firstboot, gadget USB, áudio)
- **Yaron Shahrabani ([yarons](https://github.com/yarons))** —
  [linux_msm89x7](https://github.com/yarons/linux_msm89x7): kernel mainline
  base + trabalho da placa gtowifi
- **apexsur** — [pShellMaterial](https://github.com/apexsur/pShellMaterial)
  (shell da variante sem GNOME, AGPL-3.0) + arara (terminal)
- **msm8916-mainline / msm89x7-mainline** — lk2nd e bring-up do SDM429
- **postmarketOS** — wiki do dispositivo e configs de referência
- **Arch Linux ARM** — sistema base; **Mesa/Freedreno** — GPU Adreno 5xx;
  **GNOME/Mutter**, **PipeWire/WirePlumber**, **NetworkManager**, **bluez**

## Aviso

Unlock de bootloader e flash de kernel/imagens customizadas têm riscos
(incluindo perda de dados e brick). Prossiga por sua conta e risco; os
autores não se responsabilizam por danos ao aparelho.
