# Nghi Lễ Arcana

Game bài hiến tế 3D viết bằng Godot 4.8 (GDScript, Forward+). Một ván gồm hai trận nghi lễ bên bàn gỗ trong hang rễ cây.
Luật nằm trong `docs/SPEC.md`, định hướng nghệ thuật trong `docs/ART.md`.

## Cách chơi

- Mục tiêu: đưa máu Triệu Hồi Sư đối phương về 0 trước khi máu bạn (12) về 0. Địch có 10 máu.
- Mỗi lượt bạn rút thẻ, triệu hồi, rồi **Kết thúc lượt**. Sinh vật của bạn đánh lần lượt làn 1 đến 4, sau đó đến địch.
- Thẻ tốn N máu: chọn đúng N vật hiến tế (mọi sinh vật còn sống của bạn, kể cả vừa triệu hồi trong lượt này), rồi chọn làn trống hoặc làn vừa giải phóng.
- Dơi và Rắn Nọc Độc có dấu hiến tế: truyền một đặc tính bẩm sinh sang thẻ mới. Hút Máu + Nọc Độc có thể đột biến thành Huyết Độc;
  Sói mang Huyết Độc sẽ tiến hoá thành Sói Dịch.
- Điều khiển: nhấp thẻ để chọn, nhấp vật hiến tế để bật/tắt, nhấp làn để đặt. Nhấp sinh vật của bạn rồi nhấp làn kề trống để di chuyển.
  Chuột phải (không kéo) hoặc Esc để huỷ. Giữ chuột phải và kéo để nhìn quanh hang. Space = kết thúc lượt, hoặc tăng tốc khi đang diễn hoạt
  (nhấp chuột cũng tăng tốc). Rê chuột lên thẻ hoặc sinh vật để xem luật đầy đủ.

## Chạy game

- Bản đã xuất: `build/NghiLeArcana.exe` (đã nhúng pck, không cần cài gì).
- Từ mã nguồn: mở thư mục bằng Godot 4.8 và chạy, hoặc
  `Godot_v4.8-stable_win64.exe --path E:\TrueProject\Card`.
- Cổ thư (tiến trình khám phá) lưu ở `user://cothu.json`.

## Kiểm thử

- Luật lõi (409 kiểm tra): `tools/runtests.sh` (tương đương `godot --headless --path . -s tests/run_tests.gd`).
- Mô phỏng cân bằng: `godot --headless --path . -s tests/simulate.gd -- --seeds=300`.
- Tự chơi qua giao diện bằng sự kiện chuột/phím thật, chụp ảnh các thời điểm chính:
  `godot --path . --resolution 1920x1080 -- --autoplay --shots=<thư mục> --seed=3`
  (thoát 0 nếu đạt, 1 nếu hết giờ hoặc sai lệch; dùng tệp Cổ thư riêng `user://test_cothu_autoplay.json`).
  Tuỳ chọn: `--codex=<đường dẫn>`, `--no-hints`.

## Hiệu ứng thẻ (parallax + quái nhảy ra) và hậu kỳ

- Sân thử: mở `res://view/cardfx/card_fx_demo.tscn` (F6). Chuột nghiêng thẻ, Space / click để cast, R làm lại,
  1/2/3 đổi tốc độ. Chụp từng pha:
  `godot --path . --fixed-fps 60 --resolution 1600x900 res://view/cardfx/card_fx_demo.tscn -- --shots=<thư mục> --tilt=0.6,0.4`
- Mã: `view/cardfx/` (`ParallaxCard`, `CardSummonFx`, shader `card_parallax`, `fx_sprite`, `fx_ring`).
  Tranh tách lớp ở `assets/art/cardfx/<id>/` (frame, bg, mid, fg, depth + `window.json`, UV gốc trên-trái).
  Cắt nền đen quanh khung và ghi đường bao thẻ (`outline` trong window.json, bản gốc giữ ở `src/frame_opaque.png`): `python tools/cardfx/make_frame_cutout.py assets/art/cardfx/<id>`. Chạy trước bước normal map.
  Normal map + depth map khung (`frame_n.png`, `frame_h.png` 16-bit cho displacement; đặt import frame_h ở chế độ Lossless): `python tools/cardfx/make_frame_normal.py assets/art/cardfx/<id> [--strength 6]`. Độ nổi chỉnh bằng `displacement` / `height_ao` trên material.
- Hậu kỳ tự viết: `view/post/arcana_post.gd` (`ArcanaPost`, CompositorEffect compute): sóng xung kích méo hình,
  zoom blur, tách màu, vignette, hạt phim. Gắn vào `Camera3D.compositor`; gọi `tick(delta)` mỗi khung,
  `impact(uv)` / `pulse(uv)` cho xung. Chỉ chạy trên Forward+/Mobile; bản Web (Compatibility) tự bỏ qua.

## Xuất lại bản Windows

```
godot --headless --path . --export-release "Windows Desktop" build/NghiLeArcana.exe
```

Cần mẫu xuất 4.8 đã cài. Preset trong `export_presets.cfg` (nhúng pck, không console, loại docs/tools/tests khỏi gói,
chỉ giữ `tests/bots.gd` cho chế độ tự chơi).

## Quyết định luật khi làm bản mẫu

- Mọi sinh vật trên bàn đều đánh, kể cả vừa được triệu hồi (không có "choáng triệu hồi"); sinh vật vừa triệu hồi hoặc vừa sinh ra trong lượt cũng có thể hiến tế ngay.
- Làn đối diện trống thì đòn trúng thẳng Triệu Hồi Sư; sát thương thừa lên sinh vật bị mất.
- Kẻ địch vào theo hàng chờ; nếu làn còn bị chiếm thì chờ. Đợt kẻ địch được kịch bản hoá cho lượt đầu, sau đó rút từ bể.
- Di chuyển sang làn kề không kích hoạt lại hiệu ứng vào bàn. Mỗi lượt di chuyển tối đa một sinh vật.
- Đòn kết liễu vẫn kích hoạt Hút Máu và Lây Dịch.
- Nếu không chọn Rắn Nọc Độc làm phần thưởng, Rắn được cho mượn ở trận 2 để vẫn thấy đột biến (không ở lại bộ bài).
- Trăng Máu: từ vòng 12 người chơi mất 1 máu mỗi vòng, tránh ván kéo dài vô hạn.

## Cấu trúc

- `core/`: luật thuần (không dính giao diện), phát chuỗi sự kiện. `tests/`: kiểm thử và bot mô phỏng.
- `view/`: cảnh 3D, thẻ, sinh vật, hiệu ứng, HUD, chế độ tự chơi. `assets/`: phông (OFL), SFX tổng hợp bằng `tools/make_sfx.py`, nghệ thuật, mô hình.
