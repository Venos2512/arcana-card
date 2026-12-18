"""Cắt nền đen bên ngoài khung thẻ (frame.png) thành trong suốt và ghi đường viền thẻ vào window.json.

Ảnh khung từ Gemini/MJ thường có nền đen đặc quanh viền trang trí. Script loang (flood fill)
từ mép ảnh qua các điểm gần đen để tìm phần bên ngoài thẻ, đặt alpha = 0, làm mềm mép,
rồi lấy đường bao (outline) của thẻ để ParallaxCard dựng cạnh dày và mặt sau đúng hình.

Ô tranh (alpha 0 sẵn, nằm kín trong khung) không bị ảnh hưởng.
Bản gốc được giữ ở <thư mục>/src/frame_opaque.png (thư mục src có .gdignore).

Dùng: python tools/cardfx/make_frame_cutout.py assets/art/cardfx/raven [--thr 22] [--eps 1.5]
"""
import argparse
import json
import os
import shutil

import cv2
import numpy as np
from PIL import Image


def exterior_mask(rgba: np.ndarray, thr: int) -> np.ndarray:
    """1 = bên ngoài thẻ (nối với mép ảnh qua điểm tối hoặc trong suốt)."""
    h, w = rgba.shape[:2]
    dark = (rgba[..., :3].max(axis=2) < thr) | (rgba[..., 3] < 8)
    seed = dark.astype(np.uint8)
    n, lab = cv2.connectedComponents(seed, connectivity=4)
    border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    ext = np.isin(lab, list(border)) & dark
    # lấp lỗ nhỏ / răng cưa trong phần ngoài
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5))
    ext = cv2.morphologyEx(ext.astype(np.uint8), cv2.MORPH_OPEN, k)
    return ext.astype(bool)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--thr", type=int, default=22, help="ngưỡng 'gần đen' (max RGB)")
    ap.add_argument("--eps", type=float, default=1.5, help="độ giản lược đường bao (px)")
    args = ap.parse_args()

    path = os.path.join(args.folder, "frame.png")
    src_dir = os.path.join(args.folder, "src")
    os.makedirs(src_dir, exist_ok=True)
    open(os.path.join(src_dir, ".gdignore"), "a").close()
    orig = os.path.join(src_dir, "frame_opaque.png")
    if not os.path.exists(orig):
        shutil.copy2(path, orig)

    rgba = np.array(Image.open(orig).convert("RGBA"))
    h, w = rgba.shape[:2]
    ext = exterior_mask(rgba, args.thr)

    # mép mềm: ăn vào 1 px để bỏ viền đen, rồi làm mờ nhẹ
    keep = (~ext).astype(np.uint8)
    keep = cv2.erode(keep, np.ones((3, 3), np.uint8))
    soft = cv2.GaussianBlur(keep.astype(np.float32), (0, 0), 0.8)
    alpha = rgba[..., 3].astype(np.float32) / 255.0
    win = (rgba[..., 3] < 8) & ~ext                       # ô tranh giữ alpha 0
    out_a = np.where(win, alpha, soft)
    out = rgba.copy()
    out[..., 3] = (out_a * 255 + 0.5).clip(0, 255).astype(np.uint8)
    Image.fromarray(out).save(path)

    # đường bao thẻ (ô tranh tính là bên trong)
    sil = (soft > 0.5).astype(np.uint8)
    cs, _ = cv2.findContours(sil, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    c = max(cs, key=cv2.contourArea)
    c = cv2.approxPolyDP(c, args.eps, True)[:, 0, :].astype(np.float64)
    outline = [[round(x / w, 5), round(y / h, 5)] for x, y in c]

    jp = os.path.join(args.folder, "window.json")
    js = json.load(open(jp, encoding="utf-8")) if os.path.exists(jp) else {}
    js["outline"] = outline
    with open(jp, "w", encoding="utf-8") as f:
        json.dump(js, f, separators=(",", ":"))
    print(f"exterior {ext.mean() * 100:.1f}%, outline {len(outline)} pts")


if __name__ == "__main__":
    main()
