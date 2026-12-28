# Kernel do SM-T290 (`gtowifi`) — compilação e artefatos

Kernel mainline **7.2.8** (`7.2.8-gtowifi-gbfc65082a364-dirty`) usado pelo
Arch (e pelo Void) no tablet, via **lk2nd** + `extlinux.conf` na partição
`CACHE`.

## A correção do painel (por que este kernel existe)

O void-on-gtowifi original compilava **só o driver JD9367** e punha o
`compatible` do painel como `samsung,gtowifi-jd9367-txd`. O SM-T290 existe
com **dois painéis** (o `aboot` de estoque detecta por ID a cada boot); nas
unidades com painel **ILI9881C** isso dá **tela preta** a partir do handoff
do kernel (logo Samsung e texto do lk2nd aparecem; backlight e framebuffer
OK, mas o painel nunca sai do sleep).

Este kernel habilita **os dois drivers** e usa `compatible =
"samsung,gtowifi-ili9881c-ld"` no DTB. O `kernel.release` fica **idêntico**
ao do Void (`7.2.8-gtowifi-gbfc65082a364-dirty`) → os `/lib/modules` já
instalados no rootfs continuam válidos. Detalhes completos:
[`../docs/relatorio-tela-preta-SM-T290.md`](../docs/relatorio-tela-preta-SM-T290.md).

Issue relatada a montante:
[`../docs/issue-upstream-void-on-gtowifi.md`](../docs/issue-upstream-void-on-gtowifi.md).

## Recompile do zero

```bash
sudo apt-get install git build-essential gcc-aarch64-linux-gnu make flex bison libssl-dev bc
bash build-kernel.sh
```

A receita (em `build-kernel.sh`) é a do void-on-gtowifi
(`scripts/build-kernel.sh`, créditos a [Kerem4838](https://github.com/Kerem4838))
mais a correção ILI9881C:

1. base: [`yarons/linux_msm89x7`](https://github.com/yarons/linux_msm89x7),
   branch `gtowifi/android-7.2.8-r21` (commit `bfc65082a364`)
2. patches do void-on-gtowifi em `patches/` (0001 driver JD9367, 0002 dts
   ramoops/venus/compatible, 0003 PM QoS)
3. `configs/gtowifi_debian-ili9881c.config`: `ILI9881C_LD=y` + `JD9367_TXD=y`
4. dts: `compatible` volta para `samsung,gtowifi-ili9881c-ld`
5. `make msm8916_defconfig pmos.config gtowifi_debian.config` → `Image`,
   `qcom/sdm429-samsung-gtowifi.dtb`, `modules`, `modules_install`

## Artefatos prontos (flash sem compilar)

Kernel de release: **23/12/2026** (`cd139cef`) — o mesmo que boota o Arch no
tablet. Base 20/12 + **binder Android** (`CONFIG_ANDROID_BINDER_IPC=y`,
`BINDERFS`, `binder,hwbinder,vndbinder` — base p/ Waydroid) + ajuste de dts
(câmera `sensor@37` desabilitada). A config exata está em
`configs/full.config-7.2.8-cd139cef` (referência p/ reprodução).

| Arquivo | md5 | O que é |
|---|---|---|
| `Image` | `cd139cef6b4748b6eecf4a8797bf391b` | Kernel de release (2 painéis + binder) |
| `sdm429-samsung-gtowifi.dtb` | `95fcc501e088ce869bc3892e4b2605bd` | DTB release (`ili9881c-ld`, piso de brilho 6/255; traseira desabilitada — ver docs/camera-traseira-notas.md) |
| `boot-installer/arch-boot-cache-ili9881c.img` | `fa03162e40c564660ffe8265adac1a59` | Partição CACHE pronta (fallback JD9367 embutido) |
| `boot-installer/arch-boot-cache-jd9367.img` | `19158971437d75607abf9fe87988595b` | Partição CACHE variante JD9367 (original) |

> O kernel de 20/12 (só os 2 painéis, sem binder) foi substituído pelo de
> 23/12; `kernel.release` é idêntico nos dois
> (`7.2.8-gtowifi-gbfc65082a364-dirty`) → os módulos do rootfs valem para
> ambos.

## `rfcomm.ko` — transferência de arquivos Bluetooth (27/12/2026)

O kernel de release **não tinha `CONFIG_BT_RFCOMM`** → sockets RFCOMM eram
recusados com errno 93 e o bluetoothd não conseguia subir os perfis de
transferência (Object Push/FTP) → celular não enviava arquivos. O módulo foi
compilado da **mesma árvore** (`bfc65082a` + patches void-on-gtowifi) e
**mesma config** + `CONFIG_BT_RFCOMM=m`:

```bash
# na árvore já patcheada, com o .config do release + CONFIG_BT_RFCOMM=m:
make O=build/kout ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
    KBUILD_MODPOST_WARN=1 net/bluetooth/rfcomm/rfcomm.ko
```

(`KBUILD_MODPOST_WARN=1`: sem `Module.symvers` de build completo os símbolos
são resolvidos no carregamento contra o kernel em execução — vermagic
`7.2.8-gtowifi-gbfc65082a364-dirty SMP preempt mod_unload aarch64` idêntico ✓,
sem `CONFIG_MODULE_SIG`/`MOD_VERSIONS` no kernel → carrega direto.)

O `.ko` **não altera o `Image`** (RFCOMM é módulo): ele já está embutido nas
imagens rootfs (GNOME e pshell) em
`/usr/lib/modules/7.2.8-gtowifi-gbfc65082a364-dirty/kernel/net/bluetooth/rfcomm/rfcomm.ko`
(+ `depmod` + `rfcomm` em `/etc/modules-load.d/gtowifi.conf`). O kernel de
release em `Image`/`sdm429-samsung-gtowifi.dtb` continua valendo.

## Instalador via lk2nd fastboot (`boot-installer/`)

Grava a partição `CACHE` (kernel + dtbs + extlinux), sem tocar no `BOOT`
(lk2nd). Cada imagem é autocontida: traz o kernel do **outro** painel como
`LABEL fallback-...` no extlinux (reversão pelo menu do lk2nd, sem PC).

```bash
cd boot-installer
./install-kernel-fastboot.sh            # → kernel ILI9881C (tela liga)
./install-kernel-fastboot.sh --revert   # → kernel JD9367 (original)
./install-kernel-fastboot.sh --build-only  # só gera a imagem .img
```

Conteúdo: `void-boot-cache-ili9881c.img` / `void-boot-cache-jd9367.img`
(ext2 de 125784064 bytes = tamanho do `cache` original), `files-ili9881c/`,
`files-jd9367/`, `install-kernel-fastboot.sh`, `README.md` próprio.

Entrar no lk2nd fastboot: reinicie o tablet **segurando Vol−** até a tela
branca com letras (ou desligue ~15 s e ligue segurando Vol−).
