# LINGO AI — Danh sách Asset nhân vật 2D (MVP v1.0)

Đặt ảnh vào: `mobile/assets/images/characters/`
Tên file **chính xác tuyệt đối** — widget tự tải theo tên, không cần sửa code.

## Quy ước kỹ thuật (bắt buộc cho mọi file)

- Định dạng: **PNG**, nền trong suốt 100% (không đổ nền/chụp màn hình)
- Kích thước: **1024 × 1024 px** (canvas vuông, nhân vật đứng giữa, chiếm ~70% canvas)
- Góc nhìn: **half-body (ngực trở lên), nhìn thẳng, ánh sáng dịu từ trên-trái**
- Phong cách: hoạt hình 2D flat/soft-shading, đường nét sạch, thân thiện người lớn 18–60+
- Palette gợi ý: Milo kem/trắng + xanh mint; Rex xám slate + cam vàng

## File cần tạo — MILO (Thỏ, hiền lành — gói Free)

| #   | Tên file                 | Trạng thái         | Mô tả                                                                             |
| --- | ------------------------ | ------------------ | --------------------------------------------------------------------------------- |
| 1   | `milo_idle.png`          | idle               | Đứng thả lỏng, mắt tròn, mỉm cười nhẹ                                             |
| 2   | `milo_listening.png`     | listening          | Mắt mở to hơn, tai dựng, miệng chữ "o" nhỏ chú tâm                                |
| 3   | `milo_thinking.png`      | thinking           | Mắt liếm lên/nhíu nhẹ, tai hơi cụp một bên                                        |
| 4   | `milo_happy.png`         | happy              | Mắt cong hình trăng khuyết, cười to, có má hồng                                   |
| 5   | `milo_playful_tease.png` | playful_tease      | Nháy mắt 1 bên, smirk nhẹ nhàng duyên dáng                                        |
| 6   | `milo_confused.png`      | confused           | Nhíu mày, miệng cong sóng, tai cụp cả hai                                         |
| 7   | `milo_mouth_open.png`    | speaking (overlay) | Giống idle nhưng **miệng mở oval** — dùng overlay mouth để lip-sync theo âm lượng |
| 8   | `milo_mouth_closed.png`  | speaking (overlay) | Miệng đóng — ghép với `mouth_open` cho hiệu ứng nói                               |

## File cần tạo — REX (Sói/Cáo xám, ngầu nghiêm khắc — Premium)

| #   | Tên file                | Trạng thái         | Mô tả                                                     |
| --- | ----------------------- | ------------------ | --------------------------------------------------------- |
| 1   | `rex_idle.png`          | idle               | Tự tin, ánh mắt sắc nhưng không hung, đầu hơi ngửa nhẹ    |
| 2   | `rex_listening.png`     | listening          | Tai chỉa thẳng, mắt nheo nhẹ tập trung                    |
| 3   | `rex_thinking.png`      | thinking           | Nhíu mày, nhìn lên, một tai gập                           |
| 4   | `rex_happy.png`         | happy              | Khen bất ngờ: mắt mở to, cười rộng, tai dựng              |
| 5   | `rex_playful_tease.png` | playful_tease      | Cà khịa duyên dáng: nheo mắt, smirk, gãi đầu bằng bàn tay |
| 6   | `rex_confused.png`      | confused           | Mày nhăn, tai xuống, miệng méo khó hiểu                   |
| 7   | `rex_mouth_open.png`    | speaking (overlay) | Miệng mở oval (mõm sói)                                   |
| 8   | `rex_mouth_closed.png`  | speaking (overlay) | Miệng đóng                                                |

Tổng: **16 file PNG** (8 × 2 nhân vật). Trong khi chưa có asset, widget
`Avatar2DWidget` hiển thị vector placeholder trực tiếp — app vẫn chạy đầy đủ.
