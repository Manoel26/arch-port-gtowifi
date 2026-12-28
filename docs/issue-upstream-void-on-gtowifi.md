# Black screen on ILI9881C panel units (SM-T290): kernel config only enables the JD9367 panel driver

### Describe the bug

On SM-T290 (`gtowifi`) units whose display panel is the **ILI9881C**
(`qcom,mdss_dsi_ili9881c_wxga_video_ld`), the screen stays completely black
under Void, while the Samsung boot logo and the lk2nd text render fine — both
are drawn by `aboot`, which detects the panel ID over DSI at every boot.

Observations on an affected unit:

- Backlight works (brightness changes are clearly visible when toggled)
- Framebuffer content is correct (verified by read-back of `/dev/fb0`)
- DRM state looks perfect: connector `connected`, CRTC active at
  800x1280@60, DSI byte/pixel clocks running, `dpms=On`
- dmesg shows no panel/DSI errors — the JD9367 init sequence is simply
  ignored by the panel, which never leaves its sleep state

### Affected units

Units with the ILI9881C panel. The stock `aboot` partition contains the
panel selection table:

```
ILI9881C_WXGA_VIDEO_LD_PANEL
ILI9881C_WXGA_VIDEO_JH_LD_PANEL
JD9367_WXGA_VIDEO_TXD_PANEL
JD9366_TXD_WXGA_VIDEO_PANEL
FT8201_TRULY_WXGA_VIDEO_PANEL
...
```

and the stock `dtbo` ships **both** `qcom,mdss_dsi_ili9881c_wxga_video_ld`
and the JD9367 node. The upstream base used by this project
(`yarons/linux_msm89x7`, `sdm429-samsung-gtowifi.dts`) uses
`samsung,gtowifi-ili9881c-ld`.

### Root cause

1. `kernel/patches/0002-arm64-dts-qcom-sdm429-samsung-gtowifi-jd9367-ramoops-venus.patch`
   replaces `compatible = "samsung,gtowifi-ili9881c-ld"` with
   `compatible = "samsung,gtowifi-jd9367-txd"`.
2. `kernel/configs/gtowifi_debian.config` sets:

```
CONFIG_DRM_PANEL_SAMSUNG_GTOWIFI_JD9367_TXD=y
```

   while `CONFIG_DRM_PANEL_SAMSUNG_GTOWIFI_ILI9881C_LD` stays at its default
   (`is not set`), so the ILI9881C driver is not even compiled in.

On an ILI9881C unit the JD9367 init sequence is sent to a panel that ignores
it → black screen from kernel handoff onwards.

### How to reproduce

Flash any release image on an SM-T290 with the ILI9881C panel → boot →
black screen after the lk2nd text. (JD9367 units work as expected.)

### Suggested fix

Enable **both** panel drivers in the config:

```
CONFIG_DRM_PANEL_SAMSUNG_GTOWIFI_ILI9881C_LD=y
CONFIG_DRM_PANEL_SAMSUNG_GTOWIFI_JD9367_TXD=y
```

Both drivers are already in the tree
(`drivers/gpu/drm/panel/msm89x7-generated/panel-samsung-gtowifi-ili9881c-ld.c`
exists in the base kernel), and the panel node is otherwise identical for
both (`reset-gpios = <&tlmm 60 GPIO_ACTIVE_LOW>`, `backlight = <&backlight>`,
pinctrl `panel_default`). The panel could then be selected via the DTB
`compatible`, ideally automatically (detect the panel ID the same way
`aboot` does), or by shipping per-panel DTBs / a first-boot detection.

### What worked for me

Rebuilt from this repo with the config above and
`compatible = "samsung,gtowifi-ili9881c-ld"` in
`arch/arm64/boot/dts/qcom/sdm429-samsung-gtowifi.dts` → display, GDM and
GNOME now work on the affected unit.

Notes:

- `kernel.release` stays identical (`7.2.8-gtowifi-gbfc65082a364-dirty`),
  so the existing `/lib/modules` keep working (venus, sensors, ...)
- Safe rollback used: backups at `/boot/Image.jd9367-bak` and
  `/boot/dtbs/sdm429-samsung-gtowifi.dtb.jd9367-bak` plus a
  `fallback-jd9367` LABEL in `/boot/extlinux/extlinux.conf`
