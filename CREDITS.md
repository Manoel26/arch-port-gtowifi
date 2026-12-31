# Créditos & Acknowledgments

Este projeto (**Arch Linux ARM + hyprphone no Samsung Galaxy Tab A 8.0 2019
Wi-Fi, SM-T290 / `gtowifi`**) é um porte da base criada pelo
**void-on-gtowifi**: o mesmo kernel mainline 7.2.8, os mesmos fixes de
hardware (extração de firmware no firstboot, gadget USB, UCM2 de áudio,
touch, configs de módulos) — adaptados de `runit`/Void para
`systemd`/Arch Linux ARM.

## Base do projeto

- **Kerem ([`Kerem4838`](https://github.com/Kerem4838))** — autor do
  [`void-on-gtowifi`](https://github.com/Kerem4838/void-on-gtowifi) (e do
  [`debian-on-gtowifi`](https://github.com/Kerem4838/debian-on-gtowifi)):
  **a base deste projeto**. Port do Void OS para o gtowifi, integração do
  driver de painel `jd9367_wxga_video_txd`, receita de compilação do kernel,
  fixes de userspace/hardware (firstboot firmware, USB gadget, áudio UCM2,
  sensores, suspend), teste em hardware e releases.
- **Yaron Shahrabani ([`yarons`](https://github.com/yarons))** —
  [`linux_msm89x7`](https://github.com/yarons/linux_msm89x7)
  (`gtowifi/android-7.2.8-r21`, commit `bfc65082a364`): kernel mainline
  base, `sdm429-samsung-gtowifi.dts`, MDP5, DSI PHY 12nm, painel ILI9881C,
  wcn36xx, áudio ADSP + aw87319, câmeras, `s2idle`/`RPM vmin`.
- **[`msm8916-mainline`](https://github.com/msm8916-mainline) &
  [`msm89x7-mainline`](https://github.com/msm89x7-mainline)** —
  [`lk2nd`](https://github.com/msm8916-mainline/lk2nd) (second stage
  loader/fastboot que viabiliza kernels mainline no aparelho) e o
  bring-up mainline do SoC Qualcomm MSM89x7/SDM429.
- **postmarketOS Community** —
  [wiki do samsung-gtowifi](https://wiki.postmarketos.org/wiki/Samsung_Galaxy_Tab_A_8.0_2019_(samsung-gtowifi))
  e referência de mobile Linux mainline (configs de kernel do device
  `samsung-gtowifi` usados também no trabalho do cheip-os).
- **Arch Linux ARM** — sistema base (rootfs aarch64, pacman, systemd).

## Componentes

- **Mesa / Freedreno** — driver open-source da Adreno 504/506 (`a5xx`/FD505),
  OpenGL ES 3.1 / OpenGL 3.1 (fixes `FD_MESA_DEBUG=noubwc` e afins vieram
  da base Void).
- **hyprphone** ([`TupaMem/hyprphone`](https://github.com/TupaMem/hyprphone)) —
  shell atual (substituiu o GNOME e o pShellMaterial): **Hyprland** +
  **quickshell** com gaveta de apps, dock, lock screen, quick settings,
  Settings e gestos de toque em Rust (`touch-shell`); a config adaptada para
  o gtowifi está em `configs/hyprphone/`. Rotação automática nativa via
  `iio-sensor-proxy` (`meta-orientation-manager`).
- **PipeWire / WirePlumber / ALSA UCM2** — áudio (QDSP6 ADSP + aw87319 +
  perfil UCM2 `Samsung/gtowifi`, portado da base Void).
- **NetworkManager / wpa_supplicant / bluez / iio-sensor-proxy** — rede,
  Wi-Fi (wcn36xx), Bluetooth (btqcomsmd) e sensores (qcom_smgr).
- **uMTP-Responder** ([`viveris/uMTP-Responder`](https://github.com/viveris/uMTP-Responder),
  tag `umtprd-1.8.1`, **GPLv3**) — o daemon MTP do *File transfer* pelo cabo
  USB. Não está nos repositórios do Arch Linux ARM, então
  [`scripts/build-umtprd.sh`](scripts/build-umtprd.sh) o compila (cross ou
  nativo); a licença vai instalada em
  `/usr/share/licenses/umtprd/LICENSE`.
- **Cheip OS** — o mecanismo do *File transfer* (`system/cheip-usb`,
  `usb files on|off`: FunctionFS + umtprd ao lado do CDC-ECM no mesmo
  gadget) foi a referência portada para o gadget `gtowifi`
  (`configs/sbin/gtowifi-mtp`).
- **Void Linux Project & runit** — ecossistema da base original
  (configs/overlay portados para systemd).
- **Heimdall** (Benjamin Dobell / Henrik Grimler) — flash em Download Mode
  (recuperação).
- **Samsung** — o aparelho (SM-T290) e seus partitions de estoque de onde o
  firmware Qualcomm legítimo (wcnss/adsp/venus/modem/persist) é extraído
  **no próprio tablet** no firstboot — nenhum blob proprietário é
  redistribuído neste repositório.

## Sobre o firmware

O firmware Wi-Fi (WCN3660B) e afins **não são redistribuíveis**: o
`gtowifi-firstboot.sh` deste projeto os extrai das partições de estoque
(`apnhlos`, `modem`, `persist`) do próprio tablet no primeiro boot,
herdando o mecanismo do void-on-gtowifi.

## Autor deste porte

- **Manoel** ([`manoel.fernandes73@gmail.com`](mailto:manoel.fernandes73@gmail.com))
  — porte para Arch Linux ARM (rootfs, GNOME, systemd, fixes de 27/12/2026:
  firstboot self-healing, GPU/ambiente, NetworkManager/DNS, serviços),
  correção do painel ILI9881C no kernel e documentação.
