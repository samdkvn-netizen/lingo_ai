# LINGO AI — TÀI LIỆU GIAI ĐOẠN 04: TECHNICAL ARCHITECTURE

**Dự án:** LINGO AI  
**Giai đoạn:** 04 — Technical Architecture  
**Phiên bản:** 1.0  
**Trạng thái:** Chờ Người sáng lập phê duyệt (`PENDING APPROVAL`)  
**Ngày tạo:** 17/12/2026  
**Căn cứ:** `Stage 01 (APPROVED)` & `Stage 02 PRD v1.0 (APPROVED)`  
**Mục tiêu kỹ thuật trọng tâm:** Android trước (sẵn sàng iOS), chạy mượt trên Android tầm trung (RAM 4GB+), bảo vệ tuyệt đối `Vocabulary-Only Memory`, **chi phí vận hành Closed Beta ≈ 0 đồng/tháng**.

---

## 4.1. Kiến trúc tổng thể (System Architecture)

Áp dụng mô hình **Hybrid Local-First + Lightweight API Backend** để đảm bảo: (1) học từ vựng chạy 100% cục bộ gần như 0 đồng và không phụ thuộc mạng; (2) mọi tác vụ AI Voice đều đi qua Backend trung gian để **bảo vệ API key, kiểm soát Quota chặt chẽ và cưỡng chế xóa âm thanh/transcript ngay lập tức**.

```text
[ANDROID APP (Flutter)]
 ├── UI & Navigation (5 Tabs: Home, Learn, AI, Progress, Profile)
 ├── Local Storage (SQLite / Drift)
 │    ├── Kho từ vựng A1–A2 (300 → 1.000 từ) + Audio tải sẵn
 │    ├── Trạng thái học & lịch ôn SRS (Offline-ready)
 │    └── Post-call Report chi tiết (chỉ lưu máy 7–30 ngày, tự dọn)
 └── 3D Avatar Engine (Animal GLB + Lip-sync + 2D Fallback)
          │
          │ HTTPS (REST API + Audio Multipart ngắn)
          ▼
[API BACKEND (Stateless — Node.js/FastAPI)]
 ├── Auth & Session Verifier (kiểm tra JWT)
 ├── Quota Guard (chặn gọi AI khi hết phút/lượt Free)
 ├── AI Orchestrator (Prompt Engine tách rời + Safety Guardrail)
 ├── Voice Pipeline (Xử lý tạm trên RAM → STT → LLM → TTS → XÓA NGAY AUDIO)
 └── Privacy Sanitizer (Tước sạch transcript trước khi lưu metrics)
          │
          ├──────────────────────────┬──────────────────────────┐
          ▼                          ▼                          ▼
[PostgreSQL / Supabase]    [AI Services Layer]        [Object Storage]
 • Users & Profile          • STT (Speech-to-Text)     • File mô hình 3D nhẹ
 • Vocab Master & SRS Sync  • LLM (Tutor/Companion)    • File audio từ vựng chuẩn
 • Aggregated Metrics       • TTS (Text-to-Speech)
 • Subscription & Quota
 *(KHÔNG CÓ bảng transcript)*
```

---

## 4.2. Đánh giá & Lựa chọn Frontend Stack (Mobile)

| Tiêu chí | **Flutter (Dart)** *(Khuyên dùng)* | React Native (JS/TS) | Native Kotlin (Android) |
| :--- | :--- | :--- | :--- |
| **Android trước, iOS sẵn sàng** | Rất tốt (1 codebase xuất cả Android & iOS) | Rất tốt | Kém (sau này phải viết lại iOS bằng Swift) |
| **Hiệu năng UI & Android tầm trung** | Rất mượt (render trực tiếp Skia/Impeller) | Tốt (cần tối ưu cầu nối với native khi chạy 3D) | Tốt nhất |
| **Tích hợp 3D / Avatar nhẹ** | Hỗ trợ tốt qua `flutter_3d_controller` / Filament / Unity nhúng nhẹ | Phải qua cầu nối WebView hoặc native phức tạp | Tốt |
| **Tốc độ phát triển MVP** | Rất nhanh | Nhanh | Trung bình |
| **Chi phí bản quyền** | **0 đồng** (Mã nguồn mở) | **0 đồng** | **0 đồng** |

**Đề xuất chốt:** **Flutter (Dart)** — tối ưu nhất cho tiêu chí *Android trước, iOS sau*, mượt trên Android tầm trung và chi phí bằng 0.

---

## 4.3. Lựa chọn Backend Stack

**Đề xuất chốt:** **Supabase (PostgreSQL + Auth) kết hợp Backend API nhẹ (FastAPI bằng Python *hoặc* Node.js/TypeScript)** — chạy trên nền tảng hỗ trợ gói miễn phí (như Render / Railway / Cloud Run / Cloudflare Workers tùy ngân sách).
- **Lý do chọn:**
  - Tách biệt rõ: **Supabase** lo Auth, Database, Row-Level Security (RLS) miễn phí ở giai đoạn Closed Beta.
  - **Backend API nhẹ** chỉ làm 3 việc: kiểm tra Quota, gọi pipeline AI Voice (STT/LLM/TTS) an toàn không lộ key, và xóa sạch âm thanh/transcript trước khi trả về.
  - Kiến trúc `Stateless` nên sau này người dùng tăng lên chỉ cần nâng gói máy chủ, không phải sửa code ứng dụng.

---

## 4.4. Lựa chọn Database Stack (Tách 2 tầng)

| Tầng dữ liệu | Công nghệ đề xuất | Mục đích & Lý do |
| :--- | :--- | :--- |
| **Local DB (trên máy Android)** | **SQLite (qua thư viện `Drift` trong Flutter)** | Lưu kho từ vựng A1–A2 (300 → 1.000 từ), audio metadata, lịch SRS và **`Post-call Report` chi tiết (tự xóa sau 7–30 ngày)**. Chi phí server = **0 đồng**. |
| **Cloud DB (trên máy chủ)** | **PostgreSQL (Supabase Free Tier)** | Đồng bộ tài khoản, hồ sơ, ngôn ngữ, tiến độ học, trạng thái gói `Free/Premium`, Quota, và nhãn lỗi học thuật phi cá nhân. |

---

## 4.5. Thiết kế Database Schema (ERD rút gọn — Bảo đảm `Vocabulary-Only Memory`)

### A. Các bảng trên Server (PostgreSQL) — *Tuyệt đối KHÔNG có bảng lưu tin nhắn/transcript*
1. **`users`**
   - `id (UUID, PK)`, `email`, `display_name`, `is_adult_verified (bool, >=18)`, `ui_language (default 'vi')`, `learning_language (default 'en')`, `cefr_level ('A1'|'A2')`, `daily_word_goal (5|10|15|20)`, `selected_character_id`, `streak_count`, `xp_total`, `created_at`
2. **`learning_goals`**
   - `id`, `user_id (FK)`, `goal_code` (`daily_comm`, `career`, `travel`, `study`, `comprehensive`)
3. **`characters`**
   - `id (UUID, PK)`, `code`, `name`, `species`, `default_personality` (`gentle` | `strict`), `tier_required` (`free` | `premium`), `model_asset_url`, `preview_image_url`, `voice_profile_json`
4. **`vocab_master`** *(Kho kiểm duyệt tay 100%, thiết kế sẵn đa ngôn ngữ)*
   - `id (UUID, PK)`, `language_code ('en')`, `topic`, `word`, `phonetic_ipa`, `part_of_speech`, `meaning_vi`, `example_sentence`, `example_translation_vi`, `audio_url`, `cefr_level`, `day_index`, `is_verified (bool)`
5. **`user_vocab_progress`** *(Chỉ lưu trạng thái học từ vựng được phép lưu)*
   - `id`, `user_id (FK)`, `vocab_id (FK nullable)`, `custom_word_json (nullable — cho từ AI gợi ý đã bấm SAVE)`, `status` (`new`|`learning`|`review_due`|`mastered`), `ease_factor`, `interval_days`, `next_review_at`, `recall_score`, `listening_score`, `speaking_ok (bool)`, `updated_at`
6. **`learning_metrics_logs`** *(Chỉ lưu chỉ số & nhãn lỗi học thuật phi cá nhân)*
   - `id`, `user_id (FK)`, `session_type` (`vocab`|`call_learning`|`call_companion`), `duration_seconds`, `words_used_count`, `error_tags (JSON array: e.g. ["missing_final_s", "past_tense"])`, `created_at`
   - *Ràng buộc:* Không có cột `audio_url`, không có cột `transcript`, không lưu `error_tags` cho `call_companion`.
7. **`subscriptions_and_quota`**
   - `user_id (PK, FK)`, `plan_tier` (`free`|`premium`), `status` (`active`|`expired`|`canceled`), `play_purchase_token (encrypted)`, `daily_call_seconds_used`, `daily_call_count`, `monthly_call_seconds_used`, `last_reset_date`, `expires_at`

### B. Bảng chỉ tồn tại cục bộ trên Điện thoại (SQLite / Drift)
- **`local_post_call_reports`**: `id`, `character_id`, `duration_seconds`, `suggestions_json` (gợi ý sửa câu/từ phát âm lệch để người dùng xem lại), `saved_words_json`, `expires_at` (`created_at + 7..30 days`). Tự động xóa khi quá hạn hoặc khi người dùng bấm nút **Xóa báo cáo**.

---

## 4.6. Đặc tả API cốt lõi (REST Specification)

| Method & Endpoint | Chức năng | Ghi chú bảo mật & Privacy |
| :--- | :--- | :--- |
| `POST /v1/auth/sync-profile` | Đồng bộ hồ sơ sau Onboarding (`18+`, mục tiêu, tốc độ từ, nhân vật) | Bắt buộc JWT |
| `GET /v1/vocab/pack?level=A1&ver=1` | Tải gói từ vựng kiểm duyệt về lưu cục bộ trên máy | Có version cache để tiết kiệm băng thông |
| `POST /v1/vocab/progress/sync` | Đồng bộ lô kết quả Flashcard / Quiz / SRS (Conflict Resolution: giữ bản `updated_at` mới nhất) | Chỉ đồng bộ dữ liệu từ vựng |
| `POST /v1/vocab/saved-suggestions` | Lưu từ vựng mới sau khi người dùng bấm `[SAVE]` | Chặn tự động lưu nếu chưa có xác nhận |
| `GET /v1/quota/status` | Kiểm tra gói (`Free`/`Premium`) và số phút/lượt gọi AI còn lại hôm nay | Gọi trước khi vào màn hình Video Call |
| `POST /v1/call/turn` | Gửi 1 lượt âm thanh Push-to-Talk + cấu hình (`mode`, `character`, `correction_level`, `recent_vocab_ids`) → Nhận text phụ đề, audio AI, cảm xúc 3D, từ phát âm lệch & thẻ gợi ý từ | **Xóa âm thanh gốc ngay trên RAM sau khi xử lý xong** |
| `POST /v1/call/end` | Chốt thời lượng gọi (cập nhật Quota) và lưu `learning_metrics_logs` (nếu là `Learning Mode`) | **Không nhận/không lưu transcript gốc** |
| `DELETE /v1/account` | Xóa vĩnh viễn toàn bộ tài khoản và dữ liệu người dùng trên Server | Bắt buộc theo Google Play Policy |

---

## 4.7. Kiến trúc AI (Decoupled Prompt System)

Tách hoàn toàn **4 lớp chỉ dẫn độc lập** để dễ chỉnh sửa và kiểm thử mà không làm hỏng hành vi:

1. **Core Safety Layer (Khóa cứng — ưu tiên cao nhất):** Cấm tuyệt đối từ tục tĩu/xúc phạm/miệt thị; từ chối/chuyển hướng nhẹ nhàng chủ đề 18+, bạo lực/tự hại, chính trị nhạy cảm, tư vấn y tế/tài chính/pháp lý.
2. **Mode Layer:**
   - `Learning Mode`: Ưu tiên tiếng Việt ngắn gọn giải thích cho A1–A2; lồng ghép tự nhiên **1–2 từ từ danh sách `recent_vocab_ids`**; chấm độ dễ hiểu phát âm & chỉ rõ từ lệch; xuất cấu trúc JSON kèm `error_tags` và `suggested_vocab`.
   - `Companion Mode`: Trò chuyện tự nhiên/giải trí, không tự biến cuộc trò chuyện thành bài kiểm tra.
3. **Correction Intensity Layer:** `Gentle` (chỉ nhắc lỗi cản trở hiểu) | `Normal` | `Strict` (nhắc kỹ hơn nhưng vẫn thân thiện).
4. **Character Personality Layer (Động vật 3D):**
   - `Nhân vật 1 (Dễ thương / Hiền lành)`: Kiên nhẫn, ấm áp, khen nhiệt tình, động viên khi sai.
   - `Nhân vật 2 (Hung dữ-Ngầu / Nghiêm khắc)`: Thẳng tính, dí dỏm, cà khịa nhẹ nhàng có duyên khi nói sai (giữ ranh giới không xúc phạm), khen bất ngờ khi nói đúng.

---

## 4.8. Thiết kế Voice Pipeline (Push-to-Talk — MVP v1.0)

```text
[Người dùng nhả nút Push-to-Talk]
   │  (Audio nén nhỏ OPUS/AAC, tối đa ~15–20 giây/lượt)
   ▼
[1. Speech-to-Text (STT)] → Văn bản người học nói + điểm tin cậy (confidence)
   │   ├── Nếu quá ồn / confidence thấp → Bỏ qua LLM, trả luôn câu "Mình nghe chưa rõ..." + biểu cảm Confused
   │   └── Ngay khi có văn bản → HỦY NGAY bộ đệm âm thanh gốc trên RAM
   ▼
[2. LLM Orchestrator] → Sinh phản hồi JSON gồm:
   │   • reply_en (câu nói tiếng Anh ngắn A1–A2)
   │   • reply_vi (bản dịch/giải thích tiếng Việt)
   │   • emotion (idle/happy/laugh/playful_tease/confused)
   │   • mispronounced_words (từ lệch + IPA mẫu)
   │   • suggested_vocab (0–1 từ hữu ích)
   │   • error_tags (nhãn lỗi học thuật phi cá nhân)
   ▼
[3. Text-to-Speech (TTS)] → Sinh âm thanh giọng nhân vật (chỉnh tốc độ 0.75x / 1.0x / 1.25x ngay phía client hoặc server)
   ▼
[Trả về Android App] → Phát âm thanh + Cử động miệng 3D + Hiện phụ đề đúng chế độ
```
*Mục tiêu độ trễ:* **≤ 3–4 giây/lượt** (nhờ audio ngắn, model LLM nhẹ và phát âm thanh dạng nén nhanh).

---

## 4.9. Thiết kế Hệ thống Nhân vật Động vật 3D (`Avatar Architecture`)

- **Định dạng tối ưu cho Android tầm trung:** Mô hình **GLB/glTF nén gọn** (low-poly phong cách hoạt hình sắc nét, mỗi nhân vật khoảng **5–15 MB**, tải 1 lần lưu sẵn trong máy để không tốn băng thông mạng).
- **Cơ chế hoạt ảnh & Đồng bộ khẩu hình (MVP v1.0):**
  - Tách sẵn các animation clip: `idle`, `listening`, `thinking`, `speaking`, `happy_praise`, `playful_tease`, `confused`.
  - Đồng bộ khẩu hình (**Volume-based Lip-sync** cho v1.0): điều khiển độ mở hàm/miệng của nhân vật trực tiếp theo **biên độ âm lượng (RMS amplitude)** của file audio TTS phát ra ngay trên điện thoại → chạy cực nhẹ, không tốn CPU/GPU và không phát sinh chi phí API ngoài. *(Có thể nâng cấp sang Viseme Lip-sync chi tiết hơn ở v1.1+).*
- **Cơ chế dự phòng (2D Fallback):** Nếu thiết bị Android quá yếu hoặc tải 3D lỗi, tự động hiển thị hình ảnh 2D động của nhân vật động vật để cuộc gọi không bao giờ bị gián đoạn.

---

## 4.10. Bảo mật & Quyền riêng tư (`Security & Privacy Architecture`)

- **Không khai báo quyền `CAMERA`** trong `AndroidManifest.xml` (đảm bảo tuyệt đối lời hứa Video Call 1 chiều không camera).
- Chỉ xin quyền **`RECORD_AUDIO`** khi người dùng bấm vào màn hình gọi AI lần đầu.
- Toàn bộ kết nối dùng **HTTPS/TLS**; khóa API AI (STT/LLM/TTS) chỉ lưu trên biến môi trường của Backend, **tuyệt đối không nhúng vào file APK**.
- Áp dụng **Rate Limit & Quota Check** phía server trước khi gọi AI để chặn spam/lạm dụng gói Free.
- Áp dụng **Row-Level Security (RLS)** trên PostgreSQL để người dùng này không thể truy cập dữ liệu của người dùng khác.
- Có API và luồng giao diện **Xóa tài khoản & toàn bộ dữ liệu** tuân thủ Google Play Data Safety & Nghị định 13/2023/NĐ-CP.

---

## 4.11. Chiến lược Triển khai & Dự toán Chi phí (Closed Beta vs. Public v1.0)

| Hạng mục | Chặng 1: Closed Beta (20–50 người) | Chặng 2: Public Release v1.0 (Google Play) |
| :--- | :--- | :--- |
| **Tài khoản Google Play** | Chưa bắt buộc (cài file APK nội bộ / test track) | ~25 USD (đóng **1 lần duy nhất**) |
| **Database & Auth (Supabase)** | Free Tier (**0 đồng/tháng**) | Free Tier → nâng cấp khi vượt hạn mức người dùng |
| **Backend API Hosting** | Free Tier (Render/Cloudflare/Oracle...) (**0 đồng/tháng**) | Gói cơ bản nhỏ trả từ doanh thu `Premium` |
| **Kho từ vựng & Flashcard/Quiz/SRS** | Chạy cục bộ SQLite (**0 đồng**) | Chạy cục bộ SQLite (**0 đồng**) |
| **3D Avatar Render & Lip-sync** | Chạy cục bộ trên máy Android (**0 đồng**) | Chạy cục bộ trên máy Android (**0 đồng**) |
| **AI Voice (STT + LLM + TTS)** | Dùng gói miễn phí/tín dụng thử nghiệm (ví dụ Gemini API / Groq Whisper free tier / TTS chi phí cực thấp) + khóa chặt Quota Free **3–5 phút/ngày** → **gần 0 đồng/tháng** | Trả theo lượng gọi thực tế; **giá gói `Premium` luôn định giá cao hơn chi phí AI tối đa của 1 user + phí Google Play (~15–30%)** |

*(Lưu ý: Nhà cung cấp STT/LLM/TTS cụ thể được giữ dạng Adapter rời trong Backend để bạn dễ đổi sang bên rẻ nhất/nhanh nhất khi chạy Giai đoạn 07 mà không phải sửa app Android.)*

---

## Sẵn sàng chuyển sang Giai đoạn 05 (Setup) & 06 (Core Development)!
- [x] **Giai đoạn 01 — Product Discovery:** `APPROVED`
- [x] **Giai đoạn 02 — Product Requirements (PRD):** `APPROVED`
- [ ] **Giai đoạn 03 — UX/UI Design:** Làm song song theo từng màn hình (theo lựa chọn Hướng 2)
- [x] **Giai đoạn 04 — Technical Architecture:** Đã hoàn thành bản thiết kế v1.0 (`PENDING APPROVAL`)
- [ ] **Giai đoạn 05 — Development Setup:** Sẵn sàng khởi tạo project **Flutter + Supabase + Backend API** ngay sau khi bạn duyệt tài liệu này!
