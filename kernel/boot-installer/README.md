# fastboot-kernel-install — SM-T290 (`gtowifi`)

Instala o kernel do Void-on-gtowifi **via lk2nd fastboot** (partição `CACHE`),
com suporte aos **dois painéis** deste tablet:

| Variante | Painel | Quando usar |
|---|---|---|
| `files-ili9881c/` (**padrão**) | ILI9881C | Deixa a **tela funcionando** (unidades com painel ILI9881C) |
| `files-jd9367/` (`--revert`) | JD9367 | Volta ao kernel original (unidades JD9367 / estado original) |

> Por que dois? O Void-on-gtowifi original só compila o driver JD9367
> (`CONFIG_DRM_PANEL_SAMSUNG_GTOWIFI_JD9367_TXD=y`), mas o SM-T290 existe
> com painéis ILI9881C também (o `aboot` de estoque detecta o painel por ID
> a cada boot). Neste PC o kernel foi reconstruído com **os dois drivers**,
> então a troca é só uma questão de DTB.

## Uso

```bash
cd fastboot-kernel-install

#1) Gera a imagem (e verifica md5 + e2fsck) sem flashar:
./install-kernel-fastboot.sh --build-only

# 2) Instala no tablet:
./install-kernel-fastboot.sh            # → kernel ILI9881C (tela liga)
./install-kernel-fastboot.sh --revert   # → kernel JD9367 (original)
```

### Passo a passo do flash

1. Entre no **lk2nd fastboot**: reinicie o tablet e **segure Vol− (volume
   pra baixo)** durante o boot até aparecer o texto do lk2nd fastboot
   (tela branca com letras). Também vale: desligar segurando o botão de
   ligar ~15 s e ligar segurando Vol−.
2. Rode o script no PC com o tablet conectado por USB.
3. O script espera o dispositivo (até 120 s), faz
   `fastboot flash cache void-boot-cache-<variante>.img` e `fastboot reboot`.
4. Ao reiniciar: com a variante ILI9881C a **tela liga** e sobe o GDM/GNOME.

## O que a imagem contém

```
/<variante>/
├── Image                          kernel do painel escolhido
├── Image.<outro>-bak              kernel do OUTRO painel (fallback)
├── dtbs/sdm429-samsung-gtowifi.dtb(+ .<outro>-bak)
├── extlinux/extlinux.conf         DEFAULT void + LABEL de fallback
└── md5sums.txt                    verificado antes de cada build
```

Imagem final: ext2 de **125784064 bytes** (mesmo tamanho do filesystem
original da partição `cache`), criada com `mke2fs -d` (sem precisar de root)
e conferida com `e2fsck -fn` + extração/comparação de md5 do `/Image`.

## Segurança / rollback

- A partição `BOOT` (lk2nd) **não é tocada** — se o flash falhar no meio,
  refaça com heimdall (ver README do void-on-gtowifi).
- Cada imagem é **autocontida**: já traz o kernel do outro painel como
  `LABEL fallback-...` no extlinux → dá para reverter **sem PC e sem SSH**,
  escolhendo a entrada no menu do lk2nd.
- Com o tablet funcionando, o rollback também é só:
  `./install-kernel-fastboot.sh --revert`.

## Requisitos

- PC Linux com `fastboot` (`sudo apt-get install fastboot`) e `e2fsprogs`
  (`mke2fs`, `debugfs`, `e2fsck`) — todos já presentes neste PC.
- USB conectado ao tablet.

## Arquivos de origem (também em `../kernel-ili9881c/`)

| md5 | arquivo |
|---|---|
| `0a6efe2da03572135f2e24f249f04048` | `Image` novo (ILI9881C + JD9367) |
| `a106350ae057b04f956d93cc53132a38` | `dtb` novo (`compatible = samsung,gtowifi-ili9881c-ld`) |
| `ff847ce441f783cea6179266aa1471d9` | `Image` original (só JD9367) |
| `241ee6c9a33ea1f4d4fba9372269c992` | `dtb` original (`compatible = samsung,gtowifi-jd9367-txd`) |
