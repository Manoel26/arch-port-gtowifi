# Relatório — Correção de Tela Preta no Samsung Galaxy Tab A 8.0 (2019)

**Dispositivo:** Samsung Galaxy Tab A 8.0 (2019) Wi-Fi — modelo **SM-T290**, codinome `gtowifi`
**SoC:** Qualcomm Snapdragon 429 (SDM429)
**Sistema:** Void Linux (aarch64, runit) + GNOME, kernel mainline **Linux 7.2.8-gtowifi** via **lk2nd** + `extlinux.conf`
**Data da correção:** 20 de dezembro de 2026
**Status:** ✅ **CORRIGIDO — tela, GDM e GNOME funcionando**

---

## 1. Resumo executivo

O tablet iniciava normalmente (logo Samsung e texto do lk2nd apareciam), mas a **tela ficava
preta a partir do momento em que o kernel mainline assumia o controle** — em todas as DEs
testadas (GNOME, KDE, XFCE, LXQt).

**Causa raiz:** o projeto `void-on-gtowifi` trocava o *device tree* do painel de
`samsung,gtowifi-ili9881c-ld` (padrão do kernel base) para `samsung,gtowifi-jd9367-txd` e
compilava **apenas o driver JD9367**. O painel físico deste aparelho é **ILI9881C** — o
firmware de estoque da Samsung detecta o painel por ID a cada boot, por isso o logo e o
lk2nd sempre apareciam. Com o driver errado, a sequência de inicialização JD9367 era
ignorada pelo painel, que permanecia em sleep → tela preta permanente.

**Correção:** reconstrução cross-compile do kernel com **ambos os drivers** habilitados
(`ILI9881C_LD=y` + `JD9367_TXD=y`) e DTB apontando para `samsung,gtowifi-ili9881c-ld`.
Após o deploy, o driver `panel-samsung-gtowifi-ili9881c-ld` ficou vinculado ao painel e o
display + GNOME passaram a funcionar.

---

## 2. Sintoma detalhado

| Etapa do boot | Comportamento |
|---|---|
| Boot do firmware (aboot) | ✅ Logo Samsung visível |
| lk2nd (second stage loader) | ✅ Texto branco visível |
| Handoff para o kernel mainline | ❌ Tela fica **preta** e permanece preta |
| Qualquer DE (GNOME/KDE/XFCE/LXQt) | ❌ Tela preta — DEs subiam (SSH respondia), mas nada na tela |

Observações importantes durante o diagnóstico:
- O SSH funcionava normalmente durante a tela preta → o sistema estava operacional.
- O **backlight funcionava** (alterações de brilho eram visíveis ao olho nu ao alternar).
- O **framebuffer estava correto** (conteúdo confirmado por leitura de `/dev/fb0`).
- Estado DRM "perfeito" no software: conector `connected`, CRTC ativo em 800x1280@60,
  clocks DSI rodando, `dpms=On`.
- dmesg **sem nenhum erro** de painel/DSI.

---

## 3. Diagnóstico (o que foi testado)

| # | Teste | Resultado |
|---|---|---|
| 1 | Backlight (piscar brilho) | ✅ Funciona — hardware de backlight OK |
| 2 | Escrita + leitura de framebuffer (`/dev/fb0`) | ✅ Conteúdo correto — software de desenho OK |
| 3 | `modetest` (libdrm-test-progs) | ✅ CRTC/conector/clocks OK — descarta falha de software |
| 4 | Status do conector DRM | `connected` + `enabled` |
| 5 | Análise do boot (logo + lk2nd visíveis) | ✅ Hardware de display e DSI OK — só a **init do painel** falha |
| 6 | Leitura da partição `aboot` (p16) | Tabela de painéis do firmware de estoque (ver §4) |
| 7 | Leitura da partição `dtbo` (p27) | Contém **ambos** os nodes de painel (ILI9881C e JD9367) |
| 8 | Análise do repositório void-on-gtowifi | Patch 0002 troca o `compatible` e o config habilita **só** o JD9367 |

Conclusão: **hardware e userspace estavam corretos; o driver de painel errado era a única
causa.** (Teste de unbind/bind do driver mipi-dsi foi tentado uma vez e travou o
userspace — não repetir; diagnóstico concluído sem ele.)

---

## 4. Evidências da causa raiz

### 4.1 Tabela de painéis no firmware de estoque (`aboot`, partição p16)

```
ILI9881C_WXGA_VIDEO_LD_PANEL
ILI9881C_WXGA_VIDEO_JH_LD_PANEL
JD9367_WXGA_VIDEO_TXD_PANEL
JD9366_TXD_WXGA_VIDEO_PANEL
FT8201_TRULY_WXGA_VIDEO_PANEL
...
```

O `aboot` detecta o ID do painel via DSI **a cada boot** — por isso o logo sempre
aparecia, independentemente do sistema instalado.

### 4.2 Partição `dtbo` (p27) de estoque

Contém **os dois** nodes:
- `qcom,mdss_dsi_ili9881c_wxga_video_ld`
- node do JD9367

### 4.3 O bug no projeto void-on-gtowifi

1. `kernel/patches/0002-arm64-dts-qcom-sdm429-samsung-gtowifi-jd9367-ramoops-venus.patch`
   substitui:
   ```dts
   - compatible = "samsung,gtowifi-ili9881c-ld";
   + compatible = "samsung,gtowifi-jd9367-txd";
   ```
2. `kernel/configs/gtowifi_debian.config` contém:
   ```
   CONFIG_DRM_PANEL_SAMSUNG_GTOWIFI_JD9367_TXD=y
   CONFIG_DRM_PANEL_SAMSUNG_GTOWIFI_ILI9881C_LD  → is not set  (não compilado!)
   ```

Ou seja: **o driver do painel real do aparelho nem existia no kernel instalado.**

### 4.4 Confirmado pelo usuário

No boot aparecem **logo Samsung + texto lk2nd (branco)** e só fica preto quando o kernel
mainline assume → periféricos DSI funcionam; apenas a inicialização do painel está errada.

---

## 5. Correção aplicada

### 5.1 Reconstrução do kernel (cross-compile no PC)

- Kernel base clonado (`yarons/android-7.2.8-r21`, HEAD `bfc65082a364` — mesmo do tablet)
  + patches 0001–0003 do void-on-gtowifi aplicados.
- `arch/arm64/configs/gtowifi_debian.config` alterado para:
  ```
  CONFIG_DRM_PANEL_SAMSUNG_GTOWIFI_ILI9881C_LD=y
  CONFIG_DRM_PANEL_SAMSUNG_GTOWIFI_JD9367_TXD=y   (mantido)
  ```
- Device tree (`sdm429-samsung-gtowifi.dts`) alterado de volta para:
  ```dts
  compatible = "samsung,gtowifi-ili9881c-ld";
  ```
- Build: `make O=../kout ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j12 Image qcom/sdm429-samsung-gtowifi.dtb`

**Resultado do build:**

| Verificação | Valor |
|---|---|
| `kernel.release` (novo) | `7.2.8-gtowifi-gbfc65082a364-dirty` |
| `kernel.release` (tablet) | `7.2.8-gtowifi-gbfc65082a364-dirty` ✅ idêntico |
| Driver ILI9881C no `Image` | ✅ presente |
| Driver JD9367 no `Image` | ✅ presente |
| `compatible` no DTB | `samsung,gtowifi-ili9881c-ld` ✅ |

> O `kernel.release` idêntico garante que os módulos já instalados no tablet
> (Venus codecs, sensores `qcom_smgr`, etc.) continuem válidos — sem necessidade de
> `modules_install`.

### 5.2 Requisitos do driver ILI9881C conferidos

O driver `panel-samsung-gtowifi-ili9881c-ld.c` precisa apenas de:
- GPIO `reset` → já presente no node (`reset-gpios = <&tlmm 60 GPIO_ACTIVE_LOW>`)
- `backlight` → já presente (`backlight = <&backlight>`)

O node do DTB é **idêntico** ao do JD9367 — só o `compatible` muda. Nada extra a ajustar.

### 5.3 Deploy no tablet (com segurança)

```
md5 local (Image)  = 0a6efe2da03572135f2e24f249f04048  → confere no tablet ✅
md5 local (dtb)    = a106350ae057b04f956d93cc53132a38  → confere no tablet ✅
```

**Backups criados (rollback imediato):**

| Arquivo no tablet | md5 | Conteúdo |
|---|---|---|
| `/boot/Image.jd9367-bak` | `ff847ce441f783cea6179266aa1471d9` | Kernel antigo (só JD9367) |
| `/boot/dtbs/sdm429-samsung-gtowifi.dtb.jd9367-bak` | `241ee6c9a33ea1f4d4fba9372269c992` | DTB antigo (jd9367-txd) |

**Entrada de recuperação** adicionada ao `/boot/extlinux/extlinux.conf`:

```
LABEL fallback-jd9367
    MENU LABEL Kernel anterior (JD9367) - recuperacao
    LINUX /Image.jd9367-bak
    FDT /dtbs/sdm429-samsung-gtowifi.dtb.jd9367-bak
    APPEND root=/dev/mmcblk0p69 rootfstype=ext4 rw rootwait console=tty0 loglevel=4 clk_ignore_unused pd_ignore_unused
```

(`DEFAULT void` mantido — o kernel novo é o padrão de boot.)

---

## 6. Resultado

Após o reboot com o kernel novo:

1. ✅ **Tela ligou** — o painel ILI9881C inicializou corretamente.
2. ✅ Driver vinculado confirmado via SSH:
   ```
   /sys/bus/mipi-dsi/devices/1a94000.dsi.0/driver
     → panel-samsung-gtowifi-ili9881c-ld
   ```
3. ✅ Conector DRM `connected`/`enabled`, backlight ativo.
4. ✅ GDM/GNOME funcionando na tela (tela de login e desktop operacionais).
5. ✅ SSH, WiFi, áudio permanecendo funcionando.

**Diagnóstico final:** o painel deste SM-T290 é **ILI9881C**, não JD9367. O Void-on-gtowifi
original só funciona em unidades com painel JD9367.

---

## 7. Como reverter (se necessário)

Nenhuma recompilação é necessária. Duas opções:

**Opção A — pelo menu do lk2nd** (sem PC, sem SSH):
ao entrar no lk2nd (segurar Vol− no boot), escolher a entrada
`Kernel anterior (JD9367) - recuperacao`.

**Opção B — editando o extlinux** (com SSH ou terminal):

```bash
sudo sed -i 's/^DEFAULT void$/DEFAULT fallback-jd9367/' /boot/extlinux/extlinux.conf
sudo reboot
```

Para voltar ao kernel novo: `sudo sed -i 's/^DEFAULT fallback-jd9367$/DEFAULT void/' /boot/extlinux/extlinux.conf`.

---

## 8. Restaurações feitas ao final do serviço

- `/etc/elogind/logind.conf` restaurado do backup (`.bak-displayfix`) →
  `HandlePowerKey=suspend` (botão de energia volta a comportamento original).
- GDM religado (`sv start gdm`).
- Arquivos temporários de diagnóstico removidos do tablet.

---

## 9. Artefatos gerados (no PC)

| Local | Conteúdo |
|---|---|
| `Projeto Padrão/kernel-ili9881c/Image` | Kernel novo (ILI9881C + JD9367) |
| `Projeto Padrão/kernel-ili9881c/sdm429-samsung-gtowifi.dtb` | DTB novo |
| `Projeto Padrão/kernel-ili9881c/install.sh` | Script de instalação com backups |
| `Projeto Padrão/fastboot-kernel-install/` | Instalador via lk2nd fastboot (variantes ILI9881C/JD9367, imagens `.img` prontas + README) |
| `Projeto Padrão/issue_body.md` | Texto da issue para o repositório upstream |
| `Projeto Padrão/issue_url.txt` | Link pré-preenchido do GitHub para abrir a issue |

**Flash via lk2nd fastboot** (alternativa ao deploy por SSH — método oficial do projeto):

```bash
cd fastboot-kernel-install
./install-kernel-fastboot.sh            # instala variante ILI9881C (tela liga)
./install-kernel-fastboot.sh --revert   # volta para JD9367 (original)
```

---

## 10. Recomendações / trabalho pendente

1. **Issue upstream** — abrir no `Kerem4838/void-on-gtowifi` relatando que unidades com
   painel ILI9881C ficam com tela preta, sugerindo habilitar **ambos** os drivers e
   selecionar o painel via DTB (texto pronto em `issue_body.md`).
2. **Deteção automática ideal** — o kernel poderia detectar o ID do painel da mesma forma
   que o `aboot` faz e escolher o driver corretamente a cada boot.
3. **Cuidado com o unbind/bind do driver mipi-dsi** — travou o userspace uma vez
   (sshd congelou, precisou de reboot forçado). Evitar.
4. O log de teste de suspensão (`sudo dmesg | grep -i "PM: suspend"`) confirma que o
   suspend funcionava; a suspensão acidental durante o diagnóstico veio de
   `HandlePowerKey=suspend` (restaurado ao final).

---

*Relatório gerado em 20/12/2026 durante a sessão de diagnóstico e correção via SSH.*
