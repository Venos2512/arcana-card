# Nghi Lễ Arcana: thiết kế roguelike (bản nháp để bàn)

Tài liệu này gom mọi quyết định đã chốt và danh mục thẻ/đặc tính đề xuất. Chưa triển khai.
Luật lưới hiện có (4 làn x 5 hàng, chỉ quân đứng đầu đánh, Yểm Trợ, Vết Máu, hiến tế phải kề ô) giữ nguyên.

---

## 1. Quyết định đã chốt

| Mục | Quyết định |
|---|---|
| Thể loại | Roguelike xây deck |
| Cấu trúc | 3 chặng, mỗi chặng 4-5 nút, cuối chặng là trùm |
| Nút bản đồ | Trận thường, Tinh anh, Lửa Trại, Chợ Đêm, Sự Kiện, Trùm |
| Máu Triệu Hồi Sư | Giữ qua các trận (đề xuất 20) |
| Rút bài | Đầu trận rút 4. Mỗi lượt chọn: rút 1 từ deck HOẶC lấy 1 Tín Đồ. Không giới hạn tay |
| Đột biến / tiến hoá | Giữ vĩnh viễn, kèm khế ước do người chơi tự chọn |
| Khế ước | Giá Máu / Giá Xác / Giá Nghi Lễ (điều kiện cố định, thiếu điều kiện thì +2 máu) |
| Gỡ khế ước | Miễn phí khi tới Lửa Trại |
| Đặc tính thừa hưởng | Chỉ giữ nếu con mang nó sống tới cuối trận; bị hiến tế = chết |
| Dấu (truyền đặc tính) | Dơi, Rắn có sẵn. Khắc Dấu ở Chợ Đêm hoặc thưởng Tinh anh |
| Nến | Tăng công cả hai phe |
| Thẻ phép | Có |
| Đặc tính địch | Chỉ Tinh anh và Trùm |

---

## 2. Khế ước (quy tắc chung)

Áp dụng khi nhận đột biến và khi tiến hoá. Cộng dồn qua từng bậc.

| Khế ước | Hiệu lực |
|---|---|
| **Giá Máu** | +1 máu triệu hồi (từ lần triệu hồi sau) |
| **Giá Xác** | -1 công và -1 máu (ngay lập tức; tối thiểu 0 công / 1 máu) |
| **Giá Nghi Lễ** | Giữ nguyên giá và chỉ số; khi triệu hồi phải thoả điều kiện của đột biến (mục 5). Không thoả: trả thêm 2 máu |

Giá triệu hồi tối đa 4 (ô hàng hậu chỉ có 4 chỗ hiến tế hợp lệ).
Tiến hoá giữa trận vẫn miễn phí; giá chỉ tính ở các lần triệu hồi sau.

---

## 3. Đặc tính (perk)

Mọi đặc tính bẩm sinh đều truyền được nếu thẻ nguồn có **Dấu**. Đột biến và đặc tính chỉ có qua tiến hoá thì không truyền.
Kề = trên/dưới/trái/phải.

### 3.1 Đang có

| id | Tên | Luật |
|---|---|---|
| hut_mau | Hút Máu | Đòn đánh gây sát thương: hồi 1 máu Triệu Hồi Sư |
| noc_doc | Nọc Độc | Đòn đánh gây Trúng Độc (2 lượt) |
| san_moi | Săn Mồi | +1 công khi đánh sinh vật đã bị thương |
| mai_cung | Mai Cứng | Chặn hoàn toàn đòn đầu tiên mỗi lần triệu hồi |
| sinh_soi | Sinh Sôi | Bị hiến tế: sinh Chuột Con 0/1 |
| to_choang | Tơ Choáng | Một lần: địch đối diện mất đòn đánh kế tiếp |
| vong_hon | Vong Hồn | Chết hoặc bị hiến: sinh 2 Hồn 1/1 Bay |
| lay_dich | Lây Dịch | (chỉ qua tiến hoá) Gây sát thương: địch ở hai làn kề cũng Trúng Độc |

### 3.2 Mới

| id | Tên | Luật | Nhóm deck |
|---|---|---|---|
| bay_dan | Bầy Đàn | +1 công cho mỗi đồng minh kề bên cũng có Bầy Đàn | Bầy |
| che_chan | Che Chắn | Đòn đánh nhắm vào đồng minh ở ô kề trái/phải chuyển sang nó | Pháo đài |
| hien_than | Hiến Thân | Bị hiến tế: cho 2 máu thay vì 1 | Hiến tế |
| chin_mang | Chín Mạng | Chết hoặc bị hiến: thẻ trở về tay, máu tối đa -1 vĩnh viễn trong trận; về 0 thì mất hẳn | Hiến tế |
| da_doc | Da Độc | Kẻ đánh trúng nó bị Trúng Độc | Độc |
| thieu_than | Thiêu Thân | Kề Nến được +2 công (thay vì +1 như mọi sinh vật) | Địa hình |
| dao_hang | Đào Hang | Di chuyển không tính lượt di chuyển; đi tới ô trống bất kỳ cùng làn | Địa hình |
| ben_re | Bén Rễ | Đầu lượt, nếu lượt trước không di chuyển: +1 máu tối đa (tối đa +3/trận) | Pháo đài |
| gac_re | Gạc Rễ | Yểm Trợ của nó cho đồng minh phía trước là +2 | Pháo đài |
| hap_thu | Hấp Thụ | Đồng minh kề bên bị hiến tế: +1 công đến hết trận | Hiến tế |
| no_xac | Nổ Xác | Chết trong giao tranh (không tính hiến): 1 sát thương lên mọi địch kề bên | Bầy |

### 3.3 Kiểu đánh (gắn với loài, không truyền, chỉ đổi qua tiến hoá)

Thẳng (mặc định) · **Bay** (đánh từ bất kỳ hàng nào) · **Xuyên** (trúng thêm kẻ ngay sau mục tiêu).

### 3.4 Trạng thái

Trúng Độc (đầu lượt mất 1 máu, 2 lượt, không cộng dồn) · Choáng (mất đòn kế tiếp).

---

## 4. Năm hướng xây deck

| Hướng | Lõi | Thẻ chính |
|---|---|---|
| **Độc** | Trúng Độc, Lây Dịch | Rắn, Cóc, Nhện, Lời Nguyền Ngắn |
| **Hiến tế** | Máu rẻ, vòng lặp hiến tế | Dê Tế, Mèo Đen, Chuột, Cú Mèo, Bàn Thờ |
| **Máu** | Hồi máu (máu giữ qua trận) | Dơi, Ma Lai, Máu Hiến, Vết Máu |
| **Pháo đài** | Chặn tuyến, Yểm Trợ | Rùa, Nai Rễ, Gấu Hang, Cột Đá, Rễ Cổ |
| **Bầy / Bay** | Nhiều quân rẻ, đánh từ sau | Kiến, Quạ, Thiêu Thân, Nến |

---

## 5. Đột biến

Mỗi đột biến: cặp đặc tính, bộ phận cơ thể (câu đố Cổ thư), hiệu ứng, điều kiện Giá Nghi Lễ, tiến hoá.

| Cặp | Đột biến (bộ phận) | Hiệu ứng | Giá Nghi Lễ | Tiến hoá |
|---|---|---|---|---|
| Hút Máu + Nọc Độc | **Huyết Độc** (nanh) | Đòn gây Trúng Độc; mỗi sát thương do độc hồi 1 máu | 1 vật hiến tế đang Trúng Độc | Sói → Sói Dịch |
| Tơ Choáng + Nọc Độc | **Tơ Độc** (tơ) | Tơ Choáng gây thêm Trúng Độc, nạp lại mỗi 3 lượt | Các vật hiến tế đứng cùng một hàng | Nhện → Nhện Chúa |
| Mai Cứng + Sinh Sôi | **Tổ Đá** (mai) | Mỗi lần Mai Cứng chặn đòn: sinh Chuột Con ở ô kề trống | 1 vật hiến tế là Chuột hoặc Chuột Con | Rùa → Rùa Tổ |
| Vong Hồn + Hút Máu | **Hồn Đói** (lông) | Hồn sinh ra mang Hút Máu | 1 vật hiến tế là Hồn | Quạ → Quạ Tang |
| Săn Mồi + Tơ Choáng | **Rình Rập** (mắt) | +2 công khi đánh địch đang Choáng hoặc Trúng Độc | Triệu hồi vào ô không có đồng minh kề bên | Sói → Sói Bóng |
| Bầy Đàn + Sinh Sôi | **Mẫu Bầy** (bụng) | Chuột Con sinh ra mang Bầy Đàn | 1 vật hiến tế có Bầy Đàn | Chuột → Chuột Chúa |
| Thiêu Thân + Vong Hồn | **Hồn Lửa** (tro) | Chết: để lại Nến ở ô của nó | Hiến tế kề Nến | (không có) |

Nhiều cặp khớp cùng lúc: người chơi chọn 1 hoặc không chọn. Một loài có thể có nhiều hướng tiến hoá (Sói); hướng theo đột biến đang mang.

---

## 6. Tiến hoá

Tiến hoá xảy ra đầu lượt người chơi kế tiếp sau khi đạt mốc. Hồi đầy máu. Đột biến và các ô đặc tính khác giữ nguyên.

| Gốc + đột biến | Dạng mới | Chỉ số | Kiểu | Đặc tính bẩm sinh mới | Mốc |
|---|---|---|---|---|---|
| Sói + Huyết Độc | **Sói Dịch** | 4/5 | Xuyên | Lây Dịch (thay Săn Mồi) | Độc của nó gây sát thương lần đầu |
| Sói + Rình Rập | **Sói Bóng** | 4/3 | Bay | Săn Mồi | Hạ 2 địch |
| Nhện + Tơ Độc | **Nhện Chúa** | 3/5 | Thẳng | Vào bàn: sinh 2 Nhện Con 1/1 ở ô kề trống | Choáng 2 địch |
| Rùa + Tổ Đá | **Rùa Tổ** | 1/5 | Thẳng | Mai Cứng hồi lại mỗi lượt | Mai Cứng chặn 2 đòn |
| Quạ + Hồn Đói | **Quạ Tang** | 2/3 | Bay | Chết: sinh 3 Hồn | Hồn của nó hồi máu 2 lần |
| Chuột + Mẫu Bầy | **Chuột Chúa** | 2/3 | Thẳng | Đầu lượt: sinh Chuột Con ở ô kề trống | Sống qua 3 lượt |

---

## 7. Sinh vật người chơi

Độ hiếm: **T** thường (thưởng trận thường), **H** hiếm (Tinh anh, Chợ Đêm), **C** cổ (thưởng Trùm).
Mới = chưa có trong code.

| id | Tên | Giá | Công/Máu | Kiểu | Bẩm sinh | Dấu | Hiếm | Ghi chú |
|---|---|---|---|---|---|---|---|---|
| tin_do | Tín Đồ | 0 | 0/1 | Thẳng | – | | – | Miễn phí, không nằm trong deck |
| chuot | Chuột | 0 | 1/1 | Thẳng | Sinh Sôi | | T | |
| rua | Rùa | 0 | 0/3 | Thẳng | Mai Cứng | | T | |
| kien | Kiến | 0 | 1/1 | Thẳng | Bầy Đàn | | T | Mới |
| thieu_than | Thiêu Thân | 0 | 1/1 | Bay | Thiêu Thân | | T | Mới |
| giun_re | Giun Rễ | 0 | 0/2 | Thẳng | Đào Hang | | T | Mới |
| doi | Dơi | 1 | 1/2 | Bay | Hút Máu | ✓ | T | |
| ran | Rắn Nọc Độc | 1 | 1/2 | Xuyên | Nọc Độc | ✓ | T | |
| qua | Quạ | 1 | 1/2 | Bay | Vong Hồn | | T | |
| soi | Sói | 1 | 3/3 | Thẳng | Săn Mồi | | T | |
| coc | Cóc | 1 | 1/3 | Thẳng | Da Độc | | T | Mới |
| nhen | Nhện | 2 | 2/4 | Thẳng | Tơ Choáng | | H | |
| de_te | Dê Tế | 0 | 0/2 | Thẳng | Hiến Thân | | H | Mới |
| meo_den | Mèo Đen | 1 | 2/3 | Thẳng | Chín Mạng | | H | Mới |
| nai_re | Nai Rễ | 2 | 2/4 | Thẳng | Gạc Rễ, Bén Rễ | | H | Mới |
| cu_meo | Cú Mèo | ♥4 | 2/2 | Bay | Hấp Thụ | | H | Mới · Huyết Giá |
| gau_hang | Gấu Hang | 3 | 4/6 | Thẳng | Che Chắn | | C | Mới |
| ma_lai | Ma Lai | ♥6 | 3/3 | Bay | Hút Máu, Nổ Xác | | C | Mới · Huyết Giá |
| thuong_luong | Thuồng Luồng | 3 | 4/6 | Xuyên | Mai Cứng | | C | Mới |

**Huyết Giá** (♥N): không hiến tế, trả N máu Triệu Hồi Sư (phải còn lại ít nhất 1). Tỷ giá 1 máu hiến tế ≈ 2 máu Triệu Hồi Sư.
Thẻ Huyết Giá hiện có: Cú Mèo ♥4, Ma Lai ♥6, phép Máu Hiến.

**Token** (không nằm trong deck): Chuột Con 0/1 · Hồn 1/1 Bay (gộp Hồn Quạ và hồn từ Huyệt Mộ) · Nhện Con 1/1.

**Deck khởi đầu (8 thẻ):** Chuột ×2, Rùa, Dơi, Sói, Quạ, Thiêu Thân, Thắp Nến.

---

## 8. Thẻ phép

Trả máu bằng hiến tế như sinh vật. Phép có ô mục tiêu: vật hiến tế phải ở ô mục tiêu hoặc kề nó.
Phép không mục tiêu: hiến con nào cũng được. Phép không có đặc tính, không làm vật hiến tế.
Ô tạo bằng phép: Nến vĩnh viễn, các ô khác có hạn.

| id | Tên | Giá | Mục tiêu | Hiệu ứng | Hiếm |
|---|---|---|---|---|---|
| thap_nen | Thắp Nến | 0 | Ô trống | Đặt Nến (vĩnh viễn) | T |
| mau_hien | Máu Hiến | 0 | Ô của bạn | Triệu Hồi Sư mất 2 máu, đặt Vết Máu | T |
| loi_nguyen | Lời Nguyền Ngắn | 1 | Địch | Trúng Độc | T |
| thay_xac | Thay Xác | 1 | 2 đồng minh | Đổi chỗ, không tính lượt di chuyển | T |
| rai_muoi | Rải Muối | 1 | Ô hàng giữa | Đất Thánh 3 lượt | H |
| dao_huyet | Đào Huyệt | 1 | Ô trống | Huyệt Mộ 3 lượt | H |
| dung_cot | Dựng Cột | 1 | Ô trống | Cột Đá 2 lượt | H |
| khac_tam | Khắc Tạm | 1 | Đồng minh | Có Dấu đến hết lượt | H |
| noi_mach | Nối Mạch | 2 | 2 ô trống | Cặp Mạch Rễ 3 lượt | C |
| tieng_chuong | Tiếng Chuông | 2 | – | Choáng mọi địch ở hàng giữa | C |

---

## 9. Ô nghi lễ (địa hình)

| Ô | Luật |
|---|---|
| Nến | Sinh vật kề +1 công (cả hai phe). Sinh vật đứng lên ô: nến tắt |
| Bàn Thờ | Vật hiến tế đứng trên ô cho 2 máu |
| Đất Thánh | (hàng giữa) Địch không vào được |
| Cột Đá | Không ai đứng được; chặn mọi đòn đánh đi qua (kể cả Bay) |
| Huyệt Mộ | Sinh vật chết ở đây (không tính hiến) để lại 1 Hồn cho phe nó |
| Bóng Tối | Không bị chọn làm mục tiêu, đòn đi xuyên qua; nhưng nó cũng không đánh được |
| Mạch Rễ | Cặp ô coi như kề nhau (hiến tế, Yểm Trợ, di chuyển); địch đứng lên một đầu là cắt mạch |
| Bụi Gai | Bước vào: mất 1 máu |
| Gò Cao | Đánh như Bay, mất Yểm Trợ, nhận +1 sát thương |
| Nước Dâng | Báo trước; mỗi 3 lượt một hàng ngập: mất 1 máu mỗi lượt khi đứng đó |
| Rễ Mọc | Báo trước; mỗi 2 lượt mọc một Cột Đá mới |

| Chặng | Chủ đề | Bộ ô |
|---|---|---|
| 1. Nhà Nguyện | Dạy luật | Nến, Bàn Thờ, Đất Thánh, Cột Đá |
| 2. Hầm Mộ | Ẩn nấp, liên kết | Huyệt Mộ, Bóng Tối, Mạch Rễ, Bụi Gai |
| 3. Rễ Sâu | Bàn biến đổi | Gò Cao, Nước Dâng, Rễ Mọc + ô các chặng trước |

Để sau: Hố Sâu, Màn Sương, Gương Nước, Băng Trơn, Vũng Lầy, Rễ Cổ.

---

## 10. Kẻ địch

Địch thường: chỉ số và kiểu đánh, không đặc tính. Tinh anh và Trùm có đặc tính hoặc kỹ năng báo trước.

| Chặng | Địch thường | Tinh anh | Trùm (máu) |
|---|---|---|---|
| 1 | Nô Lệ Xương 1/2 · Chó Săn Mục 2/2 · Nữ Tu Câm 2/3 · Kẻ Gác Mộ 1/5 | **Thầy Tế Sáp** 3/5: đầu lượt địch thắp Nến ở ô trống kề nó | **Kẻ Giữ Nến** (18): mỗi 3 lượt, mọi Nến gây 1 sát thương lên sinh vật của bạn kề nó |
| 2 | Nô Lệ Xương · Kẻ Gác Mộ · Thây Ma 2/4 · Dơi Mộ 1/2 Bay | **Mẹ Giòi** 1/6: đầu lượt sinh Giòi 1/1 phía sau nó | **Giám Mục Dịch** (20): mỗi 3 lượt, một hàng (báo trước) bị Trúng Độc |
| 3 | Thây Ma · Bóng Rễ 3/2 Xuyên · Người Gỗ 2/5 · Dơi Mộ | **Thú Rễ** 4/6: Che Chắn | **Kẻ Gác Rễ** (24): mỗi 2 lượt mọc Cột Đá; dưới nửa máu đẩy cả hàng tiền của bạn lùi 1 hàng (bị chặn thì mất 1 máu) |

---

## 11. Kinh tế

| Mục | Giá trị |
|---|---|
| Máu Triệu Hồi Sư | 20 |
| Máu Triệu Hồi Sư địch | Thường 14 · Tinh anh 16 · Trùm như bảng trên |
| Đồng Cổ | Thường 3-5 · Tinh anh 8 · Trùm 15 |
| Thưởng thẻ | Thường: chọn 1/3 (T). Tinh anh: 1/3 (H) + Dấu. Trùm: 1/3 (C) |
| Chợ Đêm | Thẻ 5-8 · Khắc Dấu 6 · Xoá thẻ 5 (+2 mỗi lần) |
| Lửa Trại | Chọn 1: hồi 30% máu / nâng 1 thẻ. Gỡ khế ước miễn phí |
| Trăng Máu | Từ vòng 12 mỗi trận |

---

## 12. Tiến độ triển khai

- [x] **GĐ1 – Luật trận mới**: 4 ô nghi lễ chặng 1 (sinh 2-3 ô mỗi trận theo seed), Huyết Giá, máu hiến tế theo giá trị
  (Bàn Thờ, Hiến Thân cho 2; không được hiến thừa), 11 đặc tính mới, 11 sinh vật mới. Prototype: 6 thẻ mới ngẫu nhiên vào bộ bài,
  phần thưởng gồm cả thẻ mới. Test: `tests/test_phase1.gd`; chạy trong Xogot bằng `tests/run_tests_scene.tscn`.
- [x] **GĐ2 – Đột biến + Khế ước**: 7 đột biến (`Defs.MUTATIONS`), nhiều cặp khớp thì chọn; khế ước theo quy tắc chung
  (Giá Máu +1 giá, Giá Xác -1/-1, Giá Nghi Lễ điều kiện cố định, thiếu thì +2); 6 tiến hoá đếm mốc (`Defs.EVO`),
  tiến hoá xong hỏi khế ước. Rùa Tổ: mốc đổi thành chặn 1 đòn (Mai Cứng chỉ có một lần).
- [x] **GĐ3 – Vòng roguelike** (`RunState.start_rogue`): 3 chặng x 6 tầng (tầng 5 luôn Lửa Trại/Chợ Đêm, tầng 6 trùm),
  máu giữ qua trận, đầu trận rút 4, mỗi lượt chọn Rút bài hoặc Lấy Tín Đồ, đặc tính thừa hưởng chỉ giữ khi sống sót,
  Lửa Trại (hồi 30% / nâng +1/+1 / gỡ khế ước miễn phí), Chợ Đêm (mua, Khắc Dấu, xoá), 3 Sự Kiện, thưởng theo độ hiếm.
- [x] **GĐ4 – Thẻ phép + địch**: 10 phép (chồng bỏ, trộn lại); phép đặt ô cần vật hiến tế kề ô mục tiêu,
  phép nhắm sinh vật thì hiến ở đâu cũng được. Ô chặng 2-3 (Huyệt Mộ, Bóng Tối, Mạch Rễ, Bụi Gai, Gò Cao,
  Nước Dâng, Rễ Mọc), 4 địch thường mới, 3 tinh anh, 3 trùm có kỹ năng báo trước. Test: `tests/test_phase2.gd`.

### Đánh giá thiết kế → sửa (sau GĐ4)

| Vấn đề | Sửa |
|---|---|
| Gỡ khế ước miễn phí ở Lửa Trại (tầng 5 luôn có) làm khế ước vô nghĩa | Gỡ khế ước là việc của lượt, thay cho nghỉ / rèn thẻ |
| Bay đánh Triệu Hồi Sư từ hậu trận, bỏ qua lối chơi vị trí | Bay ngoài hàng giữa chỉ gây 1 vào Triệu Hồi Sư (`FLY_SUMMONER_CAP`) |
| Đòn đánh với cả làn, hàng ngang vô nghĩa | Tầm đánh tối đa 2 hàng (`RANGE`) |
| Cất con quý vào Bóng Tối để giữ đặc tính | Đứng trong Bóng Tối lúc hết trận không tính là sống sót |
| (mô phỏng) Hết bài lượt 6-7, sinh vật chết không quay lại | Bài quay vòng: thẻ sinh vật chết/bị hiến vào chồng bỏ (giữ đột biến, khế ước, Dấu) |
| (mô phỏng) Địch quân vô hạn lấp kín sân | Quân dự bị: thường 8, tinh anh 9, trùm 12. Hết quân + sạch bàn = thắng |
| (mô phỏng) Máu hao 3-5/trận trên 20, không qua nổi 3 chặng | Máu 30, thắng trận +3, hạ trùm hồi đầy |
| (mô phỏng) Tinh anh chặng 1 và trùm chặng 2 quá khó | Thầy Tế Sáp 2/5; Giám Mục Dịch 18 máu; Kẻ Gác Rễ 22 |

Mô phỏng: `tests/sim_rogue_scene.tscn` (bot tham lam, `runs` chỉnh trong Inspector; `trace_seed` > 0 để in diễn biến một trận).

Chưa có: tranh cho thẻ mới (đang hiện số La Mã), cân bằng số liệu, Arcana Lớn, bản 3D (`view/`) chưa dùng luật mới.

## 13. Câu hỏi còn mở

1. Khế ước dùng quy tắc chung (mục 2) thay cho bảng giá riêng từng thẻ đã bàn trước đó?
2. "Nâng 1 thẻ" ở Lửa Trại cụ thể làm gì (+1/+1? giảm giá?)
3. Có thêm Arcana Lớn (cổ vật bẻ luật) không?
4. Chín Mạng + Hiến Thân/Bàn Thờ cho vòng lặp máu (bị giới hạn bởi máu tối đa). Chấp nhận hay chặn?
