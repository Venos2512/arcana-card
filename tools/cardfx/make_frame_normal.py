"""Sinh normal map cho khung thẻ parallax từ frame.png (alpha 0 = ô tranh).

Chiều cao ghép từ:
  - phần vàng/kim loại (đỏ hơn xanh, sáng) nổi lên như chạm nổi,
  - chi tiết vẽ (high-pass độ sáng) khắc nông,
  - gờ quanh ô tranh và vát ở mép ngoài thẻ (theo khoảng cách).
Normal theo chuẩn OpenGL (Godot): xanh lá (G) hướng lên trên ảnh. Ô tranh để phẳng.

Dùng: python tools/cardfx/make_frame_normal.py assets/art/cardfx/raven [--strength 6] [--preview out.png]
Ghi ra <thư mục>/frame_n.png (normal) và frame_h.png (depth/height cho displacement, 16-bit)
"""
import argparse
import os

import cv2
import numpy as np
from PIL import Image


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def build_height(rgba: np.ndarray) -> np.ndarray:
    h, w = rgba.shape[:2]
    rgb = rgba[..., :3].astype(np.float32) / 255.0
    a = rgba[..., 3].astype(np.float32) / 255.0
    s = w / 1504.0                                   # các bán kính tính theo khung gốc 1504 px

    lum = rgb @ np.array([0.3, 0.59, 0.11], np.float32)
    # vàng: giống mặt nạ trong shader (r - b) * lum
    gold = np.clip((rgb[..., 0] - rgb[..., 2]) * 2.5, 0, 1) * np.clip(lum * 1.6, 0, 1)
    gold = cv2.GaussianBlur(gold, (0, 0), 2.2 * s)
    gold = smoothstep(0.08, 0.55, gold)              # khối vàng phẳng đỉnh, mép bo
    gold = cv2.GaussianBlur(gold, (0, 0), 1.6 * s)

    # chi tiết vẽ: high-pass độ sáng (vết khắc, vân đá, viền nét)
    l1 = cv2.GaussianBlur(lum, (0, 0), 1.0 * s)
    l2 = cv2.GaussianBlur(lum, (0, 0), 9.0 * s)
    detail = np.clip((l1 - l2) * 2.5, -1, 1)

    # gờ quanh ô tranh: khoảng cách từ ô tranh ra khung
    # phần trong suốt nối với mép ảnh = bên ngoài thẻ (sau make_frame_cutout.py); còn lại là ô tranh
    clear = (a < 0.5).astype(np.uint8)
    _, lab = cv2.connectedComponents(clear, connectivity=4)
    border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    outside = np.isin(lab, list(border)) & (clear > 0)
    window = (clear > 0) & ~outside
    d_win = cv2.distanceTransform((~window).astype(np.uint8), cv2.DIST_L2, 5)
    lip = smoothstep(0.0, 16.0 * s, d_win) - 0.35 * smoothstep(16.0 * s, 40.0 * s, d_win)
    # vát mép ngoài thẻ: theo đường bao thật (hoặc mép ảnh nếu khung chưa cắt nền)
    sil = np.pad((~outside).astype(np.uint8), 1)
    d_out = cv2.distanceTransform(sil, cv2.DIST_L2, 5)[1:-1, 1:-1]
    bevel = smoothstep(0.0, 22.0 * s, d_out)

    height = 0.55 * gold + 0.18 * detail + 0.35 * lip
    height = height * bevel + (bevel - 1.0) * 0.4
    height *= a                                      # ô tranh phẳng
    return cv2.GaussianBlur(height, (0, 0), 0.8 * s)


def to_normal(height: np.ndarray, strength: float, a: np.ndarray) -> np.ndarray:
    dx = cv2.Sobel(height, cv2.CV_32F, 1, 0, ksize=3) / 8.0
    dy = cv2.Sobel(height, cv2.CV_32F, 0, 1, ksize=3) / 8.0   # trục y ảnh hướng xuống
    n = np.dstack([-dx * strength, dy * strength, np.ones_like(height)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    flat = np.array([0.0, 0.0, 1.0], np.float32)
    w = (a > 0.5).astype(np.float32)[..., None]
    n = n * w + flat * (1.0 - w)
    return ((n * 0.5 + 0.5) * 255.0 + 0.5).clip(0, 255).astype(np.uint8)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--strength", type=float, default=6.0)
    ap.add_argument("--preview", default="")
    args = ap.parse_args()

    src = os.path.join(args.folder, "frame.png")
    rgba = np.array(Image.open(src).convert("RGBA"))
    a = rgba[..., 3].astype(np.float32) / 255.0
    height = build_height(rgba)
    normal = to_normal(height, args.strength * rgba.shape[1] / 1504.0, a)
    out = os.path.join(args.folder, "frame_n.png")
    Image.fromarray(normal, "RGB").save(out, optimize=True)
    print("wrote", out, normal.shape)

    # depth / height map cho displacement: chỉ phần nổi (>= 0), mép thẻ và ô tranh = 0,
    # làm mượt hơn để lưới đỉnh không bị gai. 16-bit để bậc thang không lộ khi đẩy lưới.
    hp = np.clip(height, 0.0, None) * smoothstep(0.0, 0.15, a)
    hp = cv2.GaussianBlur(hp, (0, 0), 2.5 * rgba.shape[1] / 1504.0)
    hp /= max(float(np.percentile(hp[a > 0.5], 99.5)), 1e-6)
    hp = np.clip(hp, 0.0, 1.0)
    out_h = os.path.join(args.folder, "frame_h.png")
    Image.fromarray((hp * 65535.0 + 0.5).astype(np.uint16)).save(out_h)
    print("wrote", out_h)

    if args.preview:
        # ánh sáng thử từ trên-trái để xem nhanh
        n = normal.astype(np.float32) / 127.5 - 1.0
        l = np.array([-0.5, 0.6, 0.62], np.float32)
        l /= np.linalg.norm(l)
        shade = np.clip(n @ l, 0, 1)
        rgb = rgba[..., :3].astype(np.float32) / 255.0
        lit = rgb * (0.35 + 0.9 * shade[..., None])
        both = np.concatenate([normal, (lit.clip(0, 1) * 255).astype(np.uint8)], axis=1)
        Image.fromarray(both).save(args.preview)
        print("preview", args.preview)


if __name__ == "__main__":
    main()
