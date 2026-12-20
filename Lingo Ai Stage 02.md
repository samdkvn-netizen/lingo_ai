LINGO AI — TÀI LIỆU GIAI ĐOẠN 02: PRODUCT REQUIREMENTS DOCUMENT (PRD)Dự án: LINGO AIGiai đoạn: 02 — Product RequirementsPhiên bản: 1.0Trạng thái: Chờ Người sáng lập phê duyệt (PENDING APPROVAL)Ngày tạo: 17/12/2026Đầu vào căn cứ: LINGO_AI_STAGE_01_PRODUCT_DISCOVERY.md (v1.0 — APPROVED)Phạm vi tài liệu: Đặc tả đầy đủ yêu cầu MVP v1.0 trên Android (để triển khai UX/UI ở Giai đoạn 03 và Kiến trúc kỹ thuật ở Giai đoạn 04 mà không phải tự suy diễn).Nguyên tắc: Không đề cập mã nguồn, không khóa cứng nhà cung cấp công nghệ cụ thể.2.1. Tổng quan PRD (Product Requirements Overview)Mục tiêu phát hành MVP v1.0Giúp người trưởng thành mất gốc tiếng Anh (A1–A2, 18–60+ tuổi) hoàn thành trọn vẹn chu trình học thực chất đầu tiên (Học từ mới → Luyện Flashcard/Quiz → Ôn SRS → Gọi AI 3D dùng từ vừa học → Nhận phản hồi) trong phiên đầu tiên mà không gặp rào cản tâm lý.Vận hành được cả 2 chặng: Closed Beta (20–50 người, chi phí gần 0 đồng) và Public Release v1.0 trên Google Play (mô hình tự nuôi chi phí Free + Premium).Bảo đảm tuyệt đối cam kết quyền riêng tư: không xin quyền camera, không lưu âm thanh gốc mặc định, không lưu dài hạn hội thoại thường/tâm sự (Vocabulary-Only Memory).Ngoài phạm vi MVP v1.0 (Explicit Non-Goals)Các tính năng sau không nằm trong phạm vi phát triển MVP v1.0 (tránh tự suy diễn thêm khi thiết kế hoặc lập trình):Hội thoại Real-time ngắt lời tự động (Barge-in).Chấm phát âm chi tiết theo từng âm vị (Phoneme-level scoring).Giáo trình Ngữ pháp, Đọc, Viết chuyên sâu & Comprehensive Assessment 15–20 phút.Tùy biến trang phục/phụ kiện hoặc tự tạo nhân vật 3D riêng.Bảng xếp hạng (Leaderboard), Thử thách tuần (Weekly Challenges), hệ thống gắn kết 5 cấp độ đầy đủ (Bonding).Gói thành viên Pro, Chế độ Học sinh/Trẻ em dưới 18 tuổi, ứng dụng iOS, đa ngôn ngữ học khác ngoài tiếng Anh.Danh mục 5 tab điều hướng chính (MVP v1.0)TabTên hiển thị (VI)Chức năng trong MVP v1.01Trang chủ (Home)Nút Gọi AI 3D nổi bật + Kế hoạch hôm nay (Ôn SRS / Học từ mới) + Streak cơ bản2Học tập (Learn)Thư viện từ vựng theo chủ đề/ngày, Flashcard, Quiz, Ôn tập SRS3Gọi AI (AI)Chọn nhân vật 3D (2 con vật), chọn chế độ (Learning / Companion), vào màn hình AI Video Call 1 chiều4Tiến độ (Progress)Chỉ số học tập cơ bản, lịch sử lỗi học thuật, Post-call Report lưu cục bộ 7–30 ngày5Hồ sơ (Profile)Tài khoản, tốc độ học, cài đặt phụ đề/giọng nói/thông báo, Gói Free/Premium, Xóa dữ liệu & tài khoản2.2. Phân rã đặc tả từng Module (Module Specification)Toàn bộ MVP v1.0 được phân rã thành 8 Module chức năng độc lập, gắn trực tiếp với mã phân hệ SYS-01 → SYS-22.Module M1 — Authentication & User Profile (SYS-01, SYS-02, SYS-22)AUTH & PROFILE MODULE
├── 1. Authentication
│   ├── Đăng ký / Đăng nhập nhanh (Email hoặc tài khoản liên kết)
│   ├── Đăng xuất
│   └── Quản lý phiên đăng nhập
├── 2. User Profile
│   ├── Tên hiển thị & nhóm tuổi (xác nhận 18+)
│   ├── Ngôn ngữ giao diện (MVP: Tiếng Việt; sẵn sàng mở rộng)
│   ├── Ngôn ngữ học (MVP: Tiếng Anh; sẵn sàng mở rộng)
│   ├── Mục tiêu học tập (chọn 1 hoặc nhiều)
│   └── Tốc độ học hằng ngày (5 / 10 / 15–20 từ/ngày)
└── 3. Privacy & Account Deletion
    ├── Xem chính sách quyền riêng tư & quy tắc Vocabulary-Only Memory
    ├── Xóa toàn bộ báo cáo Post-call cục bộ trên máy
    └── Yêu cầu xóa vĩnh viễn tài khoản & toàn bộ dữ liệu trên server
Module M2 — Onboarding & Quick Placement (SYS-03, SYS-04)ONBOARDING MODULE (4–5 bước nhanh)
├── 1. Welcome & Value Intro (1 màn hình ngắn, nêu rõ "Không dùng camera")
├── 2. Quick Sign-In / Sign-Up (xác nhận người dùng ≥ 18 tuổi)
├── 3. Goal & Pace Setup
│   ├── Chọn mục tiêu (Giao tiếp hằng ngày / Công việc / Du lịch / Học tập / Toàn diện)
│   └── Chọn tốc độ từ mới/ngày (5 từ — Nhẹ / 10 từ — Vừa / 15–20 từ — Nhanh)
├── 4. AI Character Selection
│   ├── Nhân vật 1: Động vật dễ thương — Tính cách Hiền lành, kiên nhẫn
│   └── Nhân vật 2: Động vật hung dữ/ngầu — Tính cách Nghiêm khắc, cà khịa hài hước (Khóa ở gói Free nếu chưa mở)
└── 5. Level Placement (0 đồng cục bộ, không áp lực nói)
    ├── Lựa chọn A: Bài chạm chọn nghe/từ vựng 60 giây (3–5 câu, xếp A1 hoặc A2)
    └── Lựa chọn B: Bỏ qua ("Mình mất gốc, bắt đầu từ A1 ngay")
Ghi chú: Đánh giá nói (Quick Assessment bằng giọng nói) được đặt thành thẻ tùy chọn trên Trang chủ sau khi người dùng đã vào app.Module M3 — Learning Home Dashboard (SYS-05, SYS-15, SYS-17)HOME DASHBOARD MODULE (Bố cục tối giản ưu tiên nửa trên cho 18–60+)
├── 1. Top Header
│   ├── Lời chào ngắn + Trình độ ước tính (A1/A2)
│   └── Streak ngày học liên tiếp (tinh gọn, không gây áp lực)
├── 2. Primary Hero Card (Nửa trên màn hình)
│   ├── Ảnh/Avatar nhân vật động vật 3D đang chọn
│   └── Nút CTA nổi bật: "Gọi AI luyện nói ngay" (hiển thị hạn mức còn lại hôm nay với gói Free)
├── 3. Today's Learning Plan (Nửa trên màn hình)
│   ├── Thẻ 1: Ôn từ đến hạn (SRS) — hiển thị số từ cần ôn
│   └── Thẻ 2: Học từ mới hôm nay — theo tốc độ đã chọn (5 / 10 / 15–20 từ)
└── 4. Secondary Cards (Nửa dưới, có thể cuộn)
    ├── Đánh giá nói ngắn 3–5 phút (chỉ hiện nếu chưa làm)
    └── Trạng thái gói thành viên (Free / Premium)
Module M4 — Vocabulary Engine (SYS-06, SYS-18, SYS-20)VOCABULARY MODULE
├── 1. Vocabulary Library
│   ├── Kho kiểm duyệt tay 100%: 300 từ (Beta) → 600–1.000 từ (Public)
│   ├── Phân loại theo Chủ đề (Daily Life, Family, Travel, Restaurant, Shopping, Work...)
│   ├── Phân loại theo Lộ trình từng ngày
│   ├── Tab "Từ AI gợi ý đã lưu" (từ các cuộc gọi AI)
│   ├── Tìm kiếm (tiếng Anh hoặc nghĩa tiếng Việt)
│   └── Lọc theo trạng thái (Chưa học / Đang học / Cần ôn / Đã nhớ)
├── 2. Vocabulary Detail
│   ├── Từ tiếng Anh & Loại từ (Part of Speech)
│   ├── Phiên âm IPA
│   ├── Audio phát âm chuẩn (nút nghe bình thường & nghe chậm)
│   ├── Nghĩa tiếng Việt
│   ├── Câu ví dụ thực tế + bản dịch tiếng Việt
│   └── Trạng thái học chi tiết (Nhận biết nghĩa / Ghi nhớ chủ động / Nghe / Đã dùng khi nói)
├── 3. Flashcards
│   ├── Mặt trước: Từ tiếng Anh + IPA + nút nghe audio
│   ├── Mặt sau: Nghĩa tiếng Việt + câu ví dụ + bản dịch
│   ├── Nút đánh giá mức độ nhớ (Quên / Khó / Nhớ tốt)
│   └── Hỗ trợ học cục bộ khi mất mạng (với kho từ đã tải sẵn)
├── 4. Quiz
│   ├── Trắc nghiệm chọn nghĩa (Anh → Việt & Việt → Anh)
│   ├── Nghe phát âm và chọn từ đúng
│   ├── Gõ lại từ đơn giản (tùy chọn bổ trợ)
│   └── Màn hình kết quả: số câu đúng, danh sách từ sai cần ôn lại, cộng XP cơ bản
└── 5. Spaced Repetition (SRS)
    ├── Lưu kết quả từng lần học/ôn tập (không đánh dấu "Thành thạo" chỉ vì đã nhìn thấy từ)
    ├── Tính lịch ôn tập tiếp theo thích ứng theo từng từ
    ├── Phân loại: New / Learning / Review Due / Mastered
    └── Đẩy danh sách từ đến hạn lên Trang chủ mỗi ngày
Module M5 — AI Avatar Call & Conversation (SYS-08, SYS-09, SYS-10, SYS-11, SYS-12)AI VIDEO CALL MODULE (1 chiều, KHÔNG mở camera người học)
├── 1. Pre-Call Setup
│   ├── Chọn nhân vật động vật 3D (1 trong 2 nhân vật MVP)
│   ├── Chọn chế độ:
│   │   ├── Learning Mode (hội thoại có mục tiêu học, lồng ghép từ vừa học, sửa lỗi)
│   │   └── Companion Mode (trò chuyện giải trí tự do, không tự biến thành bài học)
│   ├── Với Learning Mode: chọn kiểu (Free Chat / AI Initiated / Chủ đề / Roleplay đơn giản)
│   ├── Điều chỉnh mức sửa lỗi (Gentle / Normal / Strict) — tách riêng khỏi tính cách nhân vật
│   └── Điều chỉnh cấp độ tính cách/hài hước (Gentle / Funny / Strict / Savage — cấm tuyệt đối xúc phạm/tục tĩu)
├── 2. 3D Avatar Display
│   ├── Hiển thị mặt & thân động vật 3D
│   ├── Các trạng thái hoạt ảnh MVP: Idle, Listening, Thinking, Speaking, Happy/Praise, Confused, Playful Tease
│   └── Đồng bộ khẩu hình miệng với âm thanh phát ra của nhân vật
├── 3. Voice Interaction & Controls
│   ├── Nút Micro Push-to-Talk (Nhấn giữ hoặc chạm bật/tắt để nói — rõ ràng, dễ bấm cho tuổi 18–60+)
│   ├── Nút Nghe lại câu vừa nói (Repeat)
│   ├── Nút Chỉnh tốc độ nói (0.75x / 1.0x / 1.25x)
│   ├── Nút Phụ đề 4 chế độ (Tiếng Anh / Tiếng Việt / Song ngữ / Tắt)
│   └── Nút Kết thúc cuộc gọi (End Call)
├── 4. AI Teacher & Speech Assessment (Learning Mode)
│   ├── Tích hợp tự nhiên từ vựng mới học / từ cần ôn vào câu hỏi hội thoại
│   ├── Chấm phát âm theo độ dễ hiểu: chỉ rõ từ nói lệch làm khó nghe + đọc mẫu chậm kèm IPA
│   ├── Khi phát âm đúng: nhân vật khen nhiệt tình; khi sai: phản hồi/cà khịa hài hước theo mức đã chọn
│   ├── Giải thích ưu tiên tiếng Việt ngắn gọn, dễ hiểu cho A1–A2
│   └── Khi không nghe rõ: yêu cầu người học nói lại, tuyệt đối không đoán bừa
└── 5. Safety Guardrails (Companion Mode & Learning Mode)
    └── Tự động từ chối/chuyển hướng nhẹ nhàng chủ đề 18+, bạo lực/tự hại, chính trị nhạy cảm, tư vấn y tế/tài chính/pháp lý
Module M6 — AI Memory & Post-call Report (SYS-13, SYS-14)MEMORY & POST-CALL MODULE
├── 1. Vocabulary-Only Memory
│   ├── Chỉ lưu: từ vựng, nghĩa, phát âm, trạng thái học, kết quả ôn tập
│   ├── Phát hiện từ hữu ích trong hội thoại → hiện thẻ đề xuất [SAVE] / [SKIP]
│   └── Chỉ đưa vào kho cá nhân khi người dùng bấm [SAVE]
├── 2. Privacy Enforcement Engine
│   ├── Xóa bản ghi âm gốc ngay sau khi xử lý xong mỗi lượt nói
│   ├── Companion Mode: xóa toàn bộ nội dung trò chuyện ngay khi đóng cuộc gọi (server & thiết bị)
│   └── Learning Mode: xóa transcript hội thoại ngay khi đóng cuộc gọi; không xây hồ sơ riêng tư
└── 3. Post-call Report (chỉ Learning Mode)
    ├── Lưu trên Server: chỉ số tổng hợp (thời lượng nói, số từ dùng đúng) + nhãn lỗi học thuật phi cá nhân
    └── Lưu cục bộ trên thiết bị (7–30 ngày, tự dọn hoặc xóa tay): chi tiết gợi ý sửa câu, từ phát âm lệch, từ vựng đã dùng tốt
Module M7 — Learning Progress & Light Engagement (SYS-14, SYS-15, SYS-17)PROGRESS & ENGAGEMENT MODULE (Tinh gọn MVP v1.0)
├── 1. Vocabulary Progress: Tổng từ đã học / đã nhớ / cần ôn hôm nay
├── 2. Speaking Progress: Tổng thời lượng luyện nói, số cuộc gọi hoàn thành, các nhóm lỗi hay mắc
├── 3. Light Gamification: Streak ngày học (không trừ gắn kết khi nghỉ học), XP cơ bản từ hoạt động thật
└── 4. Basic Notification: Nhắc giờ học hằng ngày (có bật/tắt, chọn giờ, thiết lập khung giờ yên lặng)
Module M8 — Subscription, Quota & Admin Monitoring (SYS-19, SYS-21)SUBSCRIPTION & QUOTA MODULE
├── 1. Quota Manager (dùng ngay từ Closed Beta)
│   ├── Gói Free (khung tạm): Từ vựng cơ bản miễn phí + 1 nhân vật mặc định + 3–5 phút (1–2 lượt gọi)/ngày
│   ├── Tự động kiểm tra hạn mức trước khi bắt đầu cuộc gọi & cảnh báo nhẹ khi sắp hết phút
│   └── Chặn gọi vượt hạn mức để tránh phát sinh chi phí ngoài kiểm soát
├── 2. Subscription Tiers (Public Release — Giai đoạn 11)
│   ├── Gói Free & Gói Premium (Google Play Billing)
│   ├── Quản lý trạng thái: Đang hoạt động / Gia hạn / Hết hạn / Hủy
│   └── Hiển thị màn hình nâng cấp rõ ràng (quyền lợi & chi phí minh bạch)
└── 3. Lightweight Admin Monitoring
    └── Theo dõi: số người dùng hoạt động, tổng phút gọi AI, chi phí AI ước tính/người dùng, tỷ lệ lỗi hệ thống
2.3. User Stories (MVP v1.0)MãVai trò & Mục tiêuGiá trị mong đợiModuleUS-01Là người mất gốc mới cài app, tôi muốn thiết lập nhanh và chọn bắt đầu thẳng A1 không phải nói kiểm tra ngayVào học được trong chưa đầy 2 phút mà không bị ngại hay áp lựcM2US-02Là người đi làm bận rộn, tôi muốn chọn tốc độ 5 từ/ngày thay vì bị ép học 20 từDuy trì được thói quen hằng ngày mà không quá tảiM1, M2US-03Là người học từ vựng, tôi muốn nghe audio chuẩn, xem IPA, nghĩa tiếng Việt và ví dụ ngắnHiểu đúng cách đọc và cách dùng từ ngay lần đầu họcM4US-04Là người hay quên, tôi muốn app tự nhắc đúng những từ sắp quên qua SRS mỗi ngàyGhi nhớ lâu dài thay vì học trước quên sauM4US-05Là người ngại lộ mặt, tôi muốn gọi video với nhân vật động vật 3D mà app không mở camera của tôiThoải mái mở miệng luyện nói ở bất kỳ đâuM5US-06Là người mất gốc A1, tôi muốn bật phụ đề Song ngữ và chỉnh giọng AI nói chậm 0.75xNghe kịp AI đang hỏi gì và tự tin trả lờiM5US-07Là người học vừa xong 10 từ mới, tôi muốn AI khéo léo hỏi những câu có dùng lại các từ đó khi gọiBiến từ vựng đã học thành phản xạ nói thậtM5US-08Là người dùng thích sự vui vẻ, tôi muốn nhân vật động vật khen khi mình nói đúng và cà khịa hài hước (không xúc phạm) khi saiCó hứng thú luyện nói mỗi ngày thay vì thấy chánM5US-09Là người quan tâm riêng tư, tôi muốn trò chuyện tâm sự ở Companion Mode mà biết chắc AI không lưu lại câu chuyện của mìnhYên tâm tương tác tự nhiên với ứng dụngM6US-10Là người dùng miễn phí, tôi muốn biết rõ hôm nay mình còn bao nhiêu phút/lượt gọi AI trước khi bấm gọiChủ động phân bổ thời gian học và không bị gián đoạn bất ngờM8US-11Là người dùng muốn rời bỏ app, tôi muốn có nút xóa toàn bộ tài khoản và dữ liệu ngay trong phần Hồ sơKiểm soát hoàn toàn dữ liệu cá nhân theo quyền lợi của mìnhM12.4. Use Cases chi tiết (Các luồng trọng yếu)UC-01: Học từ vựng & Đưa vào lịch ôn SRSActor: Người học (A1–A2).Tiền điều kiện: Đã hoàn thành Onboarding; kho từ vựng MVP đã sẵn sàng trên thiết bị.Luồng chính:Từ Trang chủ, người dùng bấm Học từ mới hôm nay (5/10/15–20 từ).Xem lần lượt từng thẻ Flashcard, bấm nghe phát âm, lật thẻ xem nghĩa + ví dụ.Chọn mức độ ghi nhớ (Quên / Khó / Nhớ tốt).Hệ thống chuyển sang bài Quiz nhanh (trắc nghiệm + nghe chọn từ) để kiểm tra lại.Hệ thống cập nhật trạng thái từ, tính ngày ôn SRS tiếp theo, cộng XP cơ bản và lưu kết quả.Luồng ngoại lệ: Nếu người dùng thoát giữa chừng, các từ đã đánh giá vẫn được lưu lại tiến độ (không bắt học lại từ đầu).UC-02: Gọi AI Video Call (Learning Mode) & Xử lý báo cáoActor: Người học.Tiền điều kiện: Có kết nối Internet; còn hạn mức gọi AI (gói Free hoặc Premium); đã cấp quyền Micro.Luồng chính:Từ Trang chủ hoặc tab AI, chọn nhân vật động vật 3D và chế độ Learning Mode.Hệ thống kiểm tra Quota và quyền Micro, hiển thị nhân vật 3D cùng 4 nút điều khiển.Người dùng nhấn nút Push-to-Talk, nói câu tiếng Anh ngắn rồi thả/tắt nút.Hệ thống xử lý âm thanh tạm thời → nhận diện nội dung & độ dễ hiểu phát âm → AI trả lời theo tính cách nhân vật (lồng ghép từ vừa học khi phù hợp) → xóa bản ghi âm gốc ngay lập tức.Nhân vật 3D chuyển trạng thái (Speaking / Happy / Playful Tease), đồng bộ khẩu hình với giọng nói và hiển thị phụ đề theo chế độ người dùng chọn.Nếu phát hiện từ mới hữu ích, hệ thống hiện thẻ [SAVE] / [SKIP].Khi bấm End Call, hệ thống xuất Post-call Report: lưu chi tiết cục bộ trên máy (7–30 ngày), xóa transcript, chỉ đẩy chỉ số tổng hợp & nhãn lỗi học thuật lên máy chủ và trừ thời lượng gọi vào Quota.Luồng phụ (Companion Mode): Giống bước 1–5 nhưng không tự sửa lỗi, không tạo Post-call Report và xóa sạch 100% nội dung trò chuyện khi kết thúc cuộc gọi.UC-03: Lưu từ vựng AI đề xuất ([SAVE] / [SKIP])Actor: Người học.Luồng chính: Khi thẻ từ mới xuất hiện trong cuộc gọi hoặc trên Post-call Report → Người dùng bấm [SAVE] → Hệ thống thêm từ vào tab "Từ AI gợi ý đã lưu" ở trạng thái New để đưa vào luồng Flashcard/SRS → Nếu bấm [SKIP] thì bỏ qua và không lưu vào bộ nhớ.UC-04: Xóa tài khoản & Dữ liệuActor: Người học.Luồng chính: Vào Hồ sơ → Cài đặt quyền riêng tư → Xóa tài khoản → Đọc cảnh báo không thể khôi phục → Xác nhận lại → Hệ thống xóa toàn bộ tài khoản, dữ liệu từ vựng, tiến độ trên máy chủ và dữ liệu cục bộ trên thiết bị, sau đó đưa về màn hình Welcome.2.5. Luồng chức năng tổng thể (Functional Flow)[MỞ APP]
   │
   ▼
Đã đăng nhập? ── Chưa ──► Onboarding 4–5 bước (60s Quiz cục bộ hoặc Vào thẳng A1)
   │                                  │
   Có ◄───────────────────────────────┘
   │
   ▼
[TRANG CHỦ (HOME)]
   ├──► Học từ mới / Ôn SRS (M4 - Chạy được cả Offline)
   │          │
   │          ▼
   │    Flashcard → Quiz → Cập nhật lịch SRS & Tiến độ
   │          │
   │          └──► Đẩy danh sách từ vừa học cho AI Call
   │
   └──► Bấm "Gọi AI luyện nói ngay" (M5 - Cần Internet)
              │
              ▼
        Kiểm tra Quota (M8) & Quyền Micro
              ├── Hết hạn mức Free ──► Hiển thị thông báo + Gợi ý nâng cấp Premium
              └── Hợp lệ ──► Chọn Learning Mode / Companion Mode
                                   │
                                   ▼
                             Push-to-Talk ──► Xử lý & Xóa âm thanh gốc ngay
                                   │
                                   ▼
                             Nhân vật 3D nói + Đồng bộ khẩu hình + Phụ đề
                                   │
                                   ▼
                             Kết thúc cuộc gọi
                                   ├── Companion Mode ──► Xóa sạch 100% nội dung
                                   └── Learning Mode  ──► Lưu Report cục bộ (7–30 ngày)
                                                        + Lưu chỉ số/nhãn lỗi trên server
                                                        + Xóa transcript gốc
2.6. Đặc tả Đầu vào / Đầu ra (Input / Output Specification)ModuleĐầu vào (Input)Đầu ra (Output)M2 – OnboardingMục tiêu học, tốc độ từ (5/10/15–20), lựa chọn nhân vật, đáp án 3–5 câu test 60s (hoặc Skip)Hồ sơ người dùng, trình độ ước tính ban đầu (A1/A2), kế hoạch ngày đầu tiênM4 – Flashcard / SRSLựa chọn mức độ nhớ (Quên/Khó/Nhớ tốt), đáp án QuizTrạng thái từng từ, thời điểm ôn tập tiếp theo, điểm XP, bộ đếm từ đến hạn trên HomeM5 – AI Voice TurnLuồng âm thanh ngắn (Push-to-Talk), chế độ (Learning/Companion), tốc độ nói, mức sửa lỗi, danh sách từ mới học gần nhất (chỉ ở Learning Mode)Câu trả lời văn bản + phụ đề + giọng nói AI + trạng thái cảm xúc/biểu cảm 3D + danh sách từ phát âm lệch (nếu có) + thẻ gợi ý từ [SAVE]/[SKIP]M6 – Post-call ReportTổng hợp phiên gọi Learning Mode (không bao gồm Companion Mode)Báo cáo chi tiết cục bộ (7–30 ngày) + gói chỉ số tổng hợp & nhãn lỗi phi cá nhân gửi lên serverM8 – Quota CheckID người dùng, trạng thái gói (Free/Premium), thời lượng/số lượt đã dùng trong ngày/thángCho phép gọi (kèm số phút còn lại) hoặc từ chối (kèm mã lý do QUOTA_EXCEEDED)2.7. Xử lý trường hợp lỗi (Error Handling)Tình huống lỗiPhản hồi cho người dùng (UX)Hành vi hệ thống bắt buộcMất mạng Internet khi bấm Gọi AI"Hiện chưa có mạng. Bạn có thể tiếp tục ôn từ vựng ngoại tuyến nhé!" + nút chuyển về LearnChặn gọi AI an toàn, không trừ lượt gọi/QuotaTừ chối quyền MicroGiải thích ngắn lý do (chỉ cần micro để luyện nói, không dùng camera) + nút mở Cài đặt máyKhông cho vào chế độ ghi âm; không crash appÂm thanh quá nhỏ / quá ồn / không nghe rõNhân vật 3D biểu cảm bối rối (Confused) và hỏi lại nhẹ nhàng: "Mình nghe chưa rõ, bạn nói lại chậm hơn chút nhé!"Tuyệt đối không tự đoán bừa nội dung hay phạt lỗi phát âm giảAI phản hồi chậm (> 5 giây) hoặc lỗi kết nối AIHiện trạng thái Thinking rõ ràng; nếu quá thời gian chờ, báo lỗi thân thiện và có nút Thử lạiHủy lượt gọi bị treo, không trừ phút gọi lỗi vào Quota của người dùngHết hạn mức gọi AI (gói Free)Hiện thông báo thân thiện về hạn mức đã dùng hết hôm nay + thời điểm làm mới + nút xem gói PremiumDừng cuộc gọi an toàn ở cuối lượt đang nói (không cắt ngang đột ngột giữa câu AI đang phát)Người dùng nhắc chủ đề cấm/nhạy cảm ở Companion ModeNhân vật từ chối nhẹ nhàng và chuyển hướng sang chủ đề an toànKhông lưu lại nội dung vi phạmĐồng bộ học từ Offline bị trùng/xung độtXử lý ngầm mượt mà, không làm gián đoạn trải nghiệm họcÁp dụng quy tắc giữ kết quả học mới nhất theo dấu thời gian, không ghi đè dữ liệu mới bằng dữ liệu cũLỗi tải mô hình 3D trên máy Android yếuHiển thị hình ảnh tĩnh/2D dự phòng của nhân vật để cuộc gọi vẫn diễn ra bình thườngGhi log lỗi hiệu năng (không chứa nội dung trò chuyện)2.8. Tiêu chí nghiệm thu (Acceptance Criteria — MVP v1.0)Onboarding & Màn hình Home: Người dùng mới hoàn thành Onboarding trong ≤ 2 phút; có thể vào thẳng A1 mà không bắt buộc nói; màn hình Home hiển thị rõ ràng nút Gọi AI 3D và Kế hoạch học hôm nay ngay nửa trên trên màn hình Android phổ thông.Vocabulary & SRS: Kho 300 từ (Beta) / 600–1.000 từ (Public) hiển thị đầy đủ từ, IPA, audio, nghĩa tiếng Việt, ví dụ, bản dịch; Flashcard & Quiz hoạt động bình thường cả khi ngắt mạng; một từ chỉ được tính là Mastered sau khi qua kiểm tra ôn tập SRS (không tính chỉ vì đã xem qua).AI Video Call 1 chiều:Ứng dụng không yêu cầu quyền Camera (CAMERA permission absent).Hiển thị mượt 2 nhân vật động vật 3D (mở đủ 2 cho Premium, 1 mặc định cho Free), đồng bộ khẩu hình khi phát giọng nói.Đủ 4 chế độ phụ đề, lặp lại câu, chỉnh tốc độ nói (0.75x / 1.0x / 1.25x), Push-to-Talk hoạt động ổn định.Trong Learning Mode, AI lồng ghép tự nhiên ít nhất 1–2 từ vừa học (nếu có) và chỉ ra được từ phát âm lệch kèm đọc mẫu chậm + IPA.Nhân vật giữ đúng tính cách (khen khi đúng, cà khịa nhẹ khi sai) và 0% trường hợp xuất hiện từ ngữ xúc phạm hoặc tục tĩu trong bộ kịch bản kiểm thử.Quyền riêng tư & Bộ nhớ:Kiểm tra lưu trữ server xác nhận: 0 bản ghi âm gốc, 0 transcript hội thoại Companion Mode, 0 transcript hội thoại Learning Mode được lưu dài hạn.Thẻ [SAVE]/[SKIP] chỉ thêm từ vào kho cá nhân khi người dùng bấm [SAVE].Post-call Report chi tiết hiển thị được từ bộ nhớ máy trong 7–30 ngày và biến mất hoàn toàn khi bấm xóa tay hoặc hết hạn.Chức năng Xóa tài khoản xóa sạch dữ liệu trên cả máy chủ lẫn thiết bị.Quota & Kiểm soát chi phí: Người dùng Free không thể vượt quá hạn mức 3–5 phút (hoặc 1–2 lượt gọi)/ngày; hệ thống ghi nhận chính xác tổng phút gọi AI và ước tính chi phí trên mỗi người dùng.2.9. Yêu cầu phi chức năng (Non-Functional Requirements — NFR)NhómYêu cầu cụ thể (Ngưỡng mục tiêu MVP v1.0)Tương thích nền tảngHỗ trợ tốt các thiết bị Android tầm trung phổ biến tại Việt Nam (từ Android 9/10 trở lên, RAM 4GB+); kích thước màn hình linh hoạt, cỡ chữ rõ ràng cho người lớn tuổi (18–60+)Hiệu năng & Độ trễThời gian mở app nhanh; các thao tác Flashcard/Quiz phản hồi tức thì; tổng độ trễ từ lúc người dùng nhả nút Push-to-Talk đến khi AI bắt đầu phát âm thanh mục tiêu ≤ 3–4 giây trong điều kiện mạng ổn địnhTiêu thụ tài nguyênTối ưu mô hình động vật 3D nhẹ để không gây giật lag hoặc nóng máy bất thường trong cuộc gọi 5–10 phútĐộ tin cậy & Sẵn sàngKhi dịch vụ AI gặp lỗi hoặc mạng chập chờn, các module Học từ vựng (Flashcard, Quiz, SRS) vẫn hoạt động độc lập 100%Bảo mật & Tuân thủTruyền tải dữ liệu mã hóa (HTTPS/TLS); phân quyền rõ ràng giữa tài khoản người dùng và tài khoản Admin; tuân thủ Nghị định 13/2023/NĐ-CP và chính sách Google Play Data Safety (nhóm 18+, có xóa tài khoản)Khả năng mở rộngCấu trúc dữ liệu tách bạch theo language_code (giao diện & ngôn ngữ học) và tách riêng Character Profile khỏi AI Teacher Prompt để dễ thêm ngôn ngữ mới (Nhật, Hàn, Trung) và nhân vật 3D mới mà không phá kiến trúcKhả năng tiếp cận (Accessibility)Độ tương phản màu tốt trên cả Light Mode và Dark Mode; nút bấm (đặc biệt nút Micro Push-to-Talk) đủ lớn, dễ thao tác cho người dùng trung niên/lớn tuổiKiểm tra chuyển giai đoạn (Exit Criteria sang Giai đoạn 03 — UX/UI Design)[x] Toàn bộ 8 Module MVP v1.0 được phân rã chi tiết, gắn mã SYS-01 → SYS-22.[x] Đầy đủ User Stories, Use Cases, Functional Flow, Input/Output, Error Handling, Acceptance Criteria và NFR.[x] Không còn điểm mâu thuẫn với Giai đoạn 01 (APPROVED).[ ] Chờ Người sáng lập phê duyệt tài liệu PRD v1.0 để bắt đầu Giai đoạn 03 — UX/UI Design (15 màn hình, User Flow, IA, Wireframe & Prototype).