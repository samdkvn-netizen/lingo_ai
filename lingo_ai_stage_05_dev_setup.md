# LINGO AI — GIAI ĐOẠN 05: DEVELOPMENT SETUP

**Dự án:** LINGO AI (Android First, iOS Ready)  
**Giai đoạn:** 05 — Development Setup  
**Phiên bản:** 1.0  
**Trạng thái:** Sẵn sàng khởi tạo (`READY TO BUILD`)  
**Tài liệu đi kèm:** `lingo_ai_schema.sql` (Supabase / PostgreSQL)

---

## 5.1. Cấu trúc thư mục chuẩn (Monorepo)

```text
lingo-ai/
├── docs/                                # Tài liệu các giai đoạn (01, 02, 04, 05)
├── content/
│   └── vocab_en_a1_a2_beta_300.json     # Kho 300 từ kiểm duyệt 100% (Chặng 1 Beta)
├── supabase/
│   └── lingo_ai_schema.sql              # Schema DB + RLS + Seed 2 nhân vật 3D
├── backend/                             # API Stateless (FastAPI / Node.js)
│   ├── app/
│   │   ├── main.py                      # Điểm khởi chạy & CORS/Rate limit
│   │   ├── config.py                    # Biến môi trường & hạn mức Quota Free/Premium
│   │   ├── auth.py                      # Xác thực JWT từ Supabase
│   │   ├── services/
│   │   │   ├── quota_service.py         # Kiểm tra & cập nhật phút gọi AI
│   │   │   ├── ai_prompt_engine.py      # 4 lớp prompt tách rời (Safety/Mode/Level/Character)
│   │   │   ├── voice_pipeline.py        # Adapter STT → LLM → TTS (xóa RAM audio ngay)
│   │   │   └── privacy_sanitizer.py     # Chặn tuyệt đối transcript lọt vào DB
│   │   └── routers/
│   │       ├── call.py                  # POST /v1/call/turn, /v1/call/end
│   │       ├── quota.py                 # GET /v1/quota/status
│   │       └── account.py               # DELETE /v1/account
│   ├── tests/
│   └── .env.example
└── mobile/                              # Ứng dụng Flutter (Android trước, iOS sau)
    ├── android/                         # KHÔNG khai báo quyền CAMERA trong Manifest
    ├── assets/
    │   ├── models/                      # File động vật 3D GLB nhẹ (5–15 MB/con)
    │   ├── images/                      # Ảnh fallback 2D & icon
    │   └── audio/                       # Audio từ vựng tải sẵn cho gói Beta
    ├── lib/
    │   ├── core/                        # Theme (Light/Dark), Router, Constants, Env
    │   ├── data/
    │   │   ├── local/                   # SQLite/Drift (Vocab, SRS, Local Post-call Reports)
    │   │   └── remote/                  # Supabase Client & Backend API Client
    │   ├── features/
    │   │   ├── auth/                    # M1: Login/Signup + Xác nhận 18+ + Xóa tài khoản
    │   │   ├── onboarding/              # M2: 4–5 bước nhanh + Quiz 60s cục bộ
    │   │   ├── home/                    # M3: Home tối giản (CTA Gọi AI + Kế hoạch hôm nay)
    │   │   ├── vocabulary/              # M4: Library, Detail, Flashcard, Quiz, SRS
    │   │   ├── ai_call/                 # M5: 3D Animal Avatar, Push-to-Talk, Subtitles
    │   │   ├── progress/                # M6 & M7: Tiến độ, Streak, Post-call Report cục bộ
    │   │   └── subscription/            # M8: Quota View & Paywall (Billing ở Giai đoạn 11)
    │   └── main.dart
    └── test/
```

---

## 5.2. Cấu hình môi trường mẫu (`backend/.env.example`)

```env
# Supabase (Server-side only — KHÔNG đưa SERVICE_ROLE_KEY vào Flutter app)
SUPABASE_URL=https://YOUR_PROJECT.supabase.co
SUPABASE_SERVICE_ROLE_KEY=your_service_role_key
SUPABASE_JWT_SECRET=your_jwt_secret

# AI Providers (Adapter rời — dễ thay đổi sang gói free/rẻ nhất khi Beta)
STT_PROVIDER=groq_whisper
STT_API_KEY=your_stt_key
LLM_PROVIDER=gemini
LLM_API_KEY=your_llm_key
TTS_PROVIDER=edge_or_cloud_tts
TTS_API_KEY=your_tts_key

# Free Tier Guardrails (MVP Closed Beta)
FREE_DAILY_CALL_SECONDS=300
FREE_DAILY_CALL_MAX_COUNT=2
```

---

## 5.3. Quy tắc Git & Quy tắc bắt buộc cho AI Agent khi code

1. **Nhánh Git đơn giản:** `main` (ổn định) ← `dev` (tích hợp) ← `feat/<module>` (ví dụ: `feat/vocab-srs`, `feat/ai-call-ptt`).
2. **Rào chắn kiến trúc bất biến (AI Agent không được vi phạm):**
   - **KHÔNG** thêm quyền `android.permission.CAMERA` vào `AndroidManifest.xml`.
   - **KHÔNG** nhúng bất kỳ API Key AI nào vào thư mục `mobile/`.
   - **KHÔNG** tạo bảng/cột lưu `audio_url` người dùng hay `transcript` hội thoại trên PostgreSQL.
   - **KHÔNG** tự ý thêm tính năng ngoài PRD v1.0 (Leaderboard, Bonding 5 cấp, Barge-in, Phoneme scoring, Gói Pro).
   - **Mọi thay đổi nhỏ đều có kiểm thử:** Chạy test SRS trước khi ghép AI; ghi rõ file đã sửa và kết quả chạy thử.

---

## 5.4. 5 bước khởi động để vào Giai đoạn 06 (Core Development)

1. Tạo project miễn phí trên **Supabase**, mở SQL Editor và chạy toàn bộ file `lingo_ai_schema.sql`.
2. Khởi tạo project Flutter tại `mobile/`:
   ```bash
   flutter create mobile --org com.lingoai --platforms=android,ios
   ```
3. Kiểm tra `mobile/android/app/src/main/AndroidManifest.xml`: chỉ khai báo `INTERNET` và (ở Giai đoạn 08) `RECORD_AUDIO` — **tuyệt đối không có `CAMERA`**.
4. Bắt đầu triển khai **Giai đoạn 06 theo đúng thứ tự**: `6.1 Auth` → `6.2 Profile` → `6.3 Onboarding` → `6.4–6.8 Vocabulary / Flashcard / Quiz / SRS` → `6.9 Progress` → `6.10 Quota Check`.
5. Song song chuẩn bị file `content/vocab_en_a1_a2_beta_300.json` (300 từ A1–A2 kiểm duyệt 100%) để nạp vào bảng `vocab_master` và gói SQLite cục bộ.
