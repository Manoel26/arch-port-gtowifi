# Driver Vulkan Doraji (Turnip, Adreno 5xx / GPU_ID=505)

## O que é

Driver Vulkan open-source para GPUs Qualcomm Adreno 5xx (fork de Mesa
mantido pelo Pantech-device-mainline-project, mantenedor hiru).
Compilado localmente no tablet gtowifi (kernel 7.2.8, gcc 16.1.1,
Mesa 26.2.3) a partir de
https://github.com/Manoel26/android_external_mesa (branch `lineage-24.0`).

## O que instala

- `usr/lib/libvulkan_freedreno.so` — ICD Vulkan (82 MB, artifact de build)
- `usr/share/vulkan/icd.d/freedreno_icd.aarch64.json` — manifesto do ICD

## Como obter o .so

O `libvulkan_freedreno.so` não é versionado aqui (artifact de build local,
82 MB). Gere no tablet:

```
cd ~/mesa-doraji                      # fork android_external_mesa, lineage-24.0
ninja -C builddir -j4
sudo install -m755 builddir/src/freedreno/vulkan/libvulkan_freedreno.so /usr/lib/
sudo install -m644 builddir/src/freedreno/vulkan/freedreno_icd.aarch64.json /usr/share/vulkan/icd.d/
```

## Notas

- Teste no tablet: `vulkaninfo --summary` lista `Turnip Adreno (TM) 505`
  (Vulkan 1.4.354, Mesa 26.2.3) e `vkcube` renderiza sem crash.
- GNOME Shell continua em OpenGL ES (Mesa freedreno GL); o driver Vulkan
  atende aplicativos Vulkan (jogos, vkcube, etc.) sem afetar o desktop.
