# Câmera traseira (GC8034) — notas de bring-up (27/12/2026)

## Estado

A câmera **traseira (GalaxyCore GC8034, i2c 0x37 no cci i2c-bus@0) não
probe**: o driver lê o chip id e falha.

```
[ 8.528] gc2375h 3-0017: supply dvdd not found, using dummy regulator   (frontal: OK)
[ 8.540] gc8034 2-0037: Error reading reg 0x00f0: -6
[ 8.549] gc8034 2-0037: error -ENXIO: failed to read the chip id
```

Enquanto o sensor não registra, o link async do grafo V4L2 fica pendurado e
o libcamera **não enumera nenhuma câmera** (`No sensor found for /dev/media0`
— a frontal some junto). Por isso o DTB de release voltou para a variante
**câmera traseira desabilitada** (md5 `95fcc501e088ce869bc3892e4b2605bd`),
que mantém a frontal funcionando + o piso de brilho 6/255.

O DTB com a traseira reativada está preservado em
`/tmp/opencode/gt-cam-new.dtb` (md5 `b0dd2fcf05eb67a4f5905c213ac5a41a`) —
criado descompilando o DTB de release, reativando `camera-sensor@37` e
restaurando o `port@0` do camss (endpoint phandle 0x61 ↔ 0x57,
data-lanes 0-3, clock-lanes 4, iguais ao DTB de 20/12).

## O que já foi verificado (NÃO é falta de energia)

- O nó DTS (`sdm429-samsung-gtowifi.dts`, linhas ~388-420) está completo:
  `avdd-supply = <&pm8953_l22>`, `dovdd = <&pm8953_l6>`, `dvdd = <&pm8953_l3>`,
  `vaf = <&pm8953_l17>`, `reset-gpios = <&tlmm 36>`, `powerdown-gpios =
  <&tlmm 20>`, MCLK0 24 MHz, pinctrl `cam_rear_default` +
  `camss_mclk0_default`, port → `csiphy0_ep` (data-lanes 1-4,
  link-freq 336/168 MHz).
- **Os reguladores existem e ligam**: `l22: Bringing 0uV into
  2912500-2912500uV` (AVDD 2,91 V) no dmesg, e o gc8034 **não** teve aviso
  de "supply not found" (a frontal teve um para dvdd e mesmo assim funciona).
- Módulos carregam: `gc8034` (i2c device criado), `gt9772` (lente/VCM),
  `qcom_camss`, `v4l2_cci`; `/dev/video0-7` + `/dev/media0` existem.
- O i2c da frontal (adapter 3, cci i2c-bus@1) funciona; a traseira é
  adapter 2 (cci i2c-bus@0).

## Hipóteses para o próximo round (em ordem)

1. **MCLK0 ausente na probe**: o sensor precisa do relógio de 24 MHz para
   responder I2C. Conferir se `GCC_CAMSS_MCLK0_CLK` habilita de verdade
   (`/sys/kernel/debug/clk/clk_summary | grep -i mclk0`, pinctrl do MCLK).
2. **Polaridade/sequência de `powerdown-gpios`** (tlmm 20, ACTIVE_LOW): se
   o driver deixar o sensor em power-down, o I2C não responde. Testar
   forçando o GPIO pelo sysfs/debugfs e re-probar
   (`echo 2-0037 > /sys/bus/i2c/drivers/gc8034/unbind` + `bind`).
3. **Comparar com o DTB vendor**: o `dtbo` de estoque (partição p27) tem o
   nó da câmera traseira que funciona no Android — extrair
   (`dd if=/dev/disk/by-partlabel/dtbo ...` + `dtc -I dtb -O dts`) e
   comparar reguladores/GPIOs/clocks com o DTS mainline.
4. **Controlador cci i2c-bus@0**: testar o bus com outro dispositivo
   (i2cdetect? — não instalado; ou um slave dummy) — a frontal usa o bus@1.
5. **Hardware**: esta unidade pode ter a traseira defeituosa/desconectada
   (a frontal funciona; a traseira nunca foi verificada em nenhum SO deste
   aparelho — no CheipOS a frontal foi o que o usuário conseguiu).

## Como reativar (quando corrigir)

```bash
# no dtb de release atual (95fcc501):
dtc -I dtb -O dts -o /tmp/cam.dts sdm429-samsung-gtowifi.dtb
# reativar camera-sensor@37 (remover status="disabled") e restaurar o
# port@0 do camss (ver gt-cam-new.dtb em /tmp/opencode como referência)
dtc -I dts -O dtb -o sdm429-samsung-gtowifi.dtb /tmp/cam.dts
# atualizar kernel/boot-installer/files-ili9881c/dtbs/ + md5sums.txt +
# rebuild do cache (install-kernel-fastboot.sh --build-only) + flash
```
