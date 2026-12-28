#!/usr/bin/env python3
"""Converte RAW SRGGB10_CSI2P (MIPI packed 10-bit, Bayer RGGB) -> JPEG.
Uso: raw2jpg.py entrada.bin saida.jpg [largura altura]"""
import sys
import numpy as np
from PIL import Image

src, dst = sys.argv[1], sys.argv[2]
W, H = (int(sys.argv[3]), int(sys.argv[4])) if len(sys.argv) > 4 else (1600, 1200)

data = np.fromfile(src, dtype=np.uint8)
assert data.size == (W * H // 4) * 5, f"tamanho {data.size} != esperado {(W*H//4)*5}"

# MIPI CSI-2 packed 10-bit: 5 bytes -> 4 pixels (4x8bit + 1 byte com os bits 9:8)
g = data.reshape(H, W // 4, 5)
b4 = g[:, :, 4].astype(np.uint16)
raw = np.empty((H, W), np.float32)
raw[:, 0::4] = g[:, :, 0] | ((b4 & 0x3) << 8)
raw[:, 1::4] = g[:, :, 1] | (((b4 >> 2) & 0x3) << 8)
raw[:, 2::4] = g[:, :, 2] | (((b4 >> 4) & 0x3) << 8)
raw[:, 3::4] = g[:, :, 3] | (((b4 >> 6) & 0x3) << 8)
raw = np.clip(raw, 0, 1023) / 1023.0

# Demosaic bilinear (Bayer RGGB: R em (par,par), B em (impar,impar), G no resto)
pad = np.pad(raw, 1, mode="edge")
def sh(dr, dc):
    return pad[1 + dr:1 + dr + H, 1 + dc:1 + dc + W]

R = np.zeros((H, W), np.float32); G = np.zeros((H, W), np.float32); B = np.zeros((H, W), np.float32)
R[0::2, 0::2] = raw[0::2, 0::2]
G[0::2, 1::2] = raw[0::2, 1::2]
G[1::2, 0::2] = raw[1::2, 0::2]
B[1::2, 1::2] = raw[1::2, 1::2]
# R nos sites G (horizontal) e B (diagonal)
R[0::2, 1::2] = (sh(0, -1)[0::2, 1::2] + sh(0, 1)[0::2, 1::2]) / 2
R[1::2, 0::2] = (sh(-1, 0)[1::2, 0::2] + sh(1, 0)[1::2, 0::2]) / 2
R[1::2, 1::2] = (sh(-1, -1)[1::2, 1::2] + sh(-1, 1)[1::2, 1::2] + sh(1, -1)[1::2, 1::2] + sh(1, 1)[1::2, 1::2]) / 4
# G nos sites R e B (vizinhos de 4)
for rr, cc in ((slice(0, None, 2), slice(0, None, 2)), (slice(1, None, 2), slice(1, None, 2))):
    G[rr, cc] = (sh(0, -1)[rr, cc] + sh(0, 1)[rr, cc] + sh(-1, 0)[rr, cc] + sh(1, 0)[rr, cc]) / 4
# B nos sites G (vertical/horizontal) e R (diagonal)
B[0::2, 1::2] = (sh(-1, 0)[0::2, 1::2] + sh(1, 0)[0::2, 1::2]) / 2
B[1::2, 0::2] = (sh(0, -1)[1::2, 0::2] + sh(0, 1)[1::2, 0::2]) / 2
B[0::2, 0::2] = (sh(-1, -1)[0::2, 0::2] + sh(-1, 1)[0::2, 0::2] + sh(1, -1)[0::2, 0::2] + sh(1, 1)[0::2, 0::2]) / 4

# Gamma simples (a foto RAW sai escura sem AWB)
rgb = np.stack([R, G, B], axis=-1)
rgb = np.clip(rgb, 0, 1) ** (1 / 1.8)
img = Image.fromarray((rgb * 255).astype(np.uint8), "RGB")
img.save(dst, quality=92)
print(f"OK: {dst} ({W}x{H})")
