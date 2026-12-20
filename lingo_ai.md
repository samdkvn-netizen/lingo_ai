# LINGO AI — TÀI LIỆU GIAI ĐOẠN 01: PRODUCT DISCOVERY

**Dự án:** LINGO AI  
**Giai đoạn:** 01 — Product Discovery  
**Phiên bản:** 1.0  
**Trạng thái:** Chờ Người sáng lập phê duyệt (`PENDING APPROVAL`)  
**Ngày cập nhật:** 17/12/2026  
**Nền tảng ưu tiên:** Android trước (Google Play), sẵn sàng mở rộng iOS  
**Thị trường đầu tiên:** Việt Nam (Ngôn ngữ MVP: Tiếng Anh; Kiến trúc sẵn sàng đa ngôn ngữ)  
**Chuẩn mã hệ thống thống nhất:** 22 phân hệ (`SYS-01` → `SYS-22`)

---

## 1.1. Tầm nhìn sản phẩm (Product Vision)

**Trạng thái:** `CONFIRMED`

LINGO AI là nền tảng học ngoại ngữ trên di động tích hợp trí tuệ nhân tạo, kết hợp ba vai trò trong cùng một trải nghiệm liền mạch:

1. **Ứng dụng học ngoại ngữ có cấu trúc**: Giúp người mất gốc tiếp thu từ vựng và kiến thức nền tảng theo lộ trình rõ ràng, có lặp lại ngắt quãng (SRS).
2. **Gia sư AI cá nhân**: Dạy, gợi ý bài tập, sửa lỗi theo trình độ và phản hồi phát âm theo mức độ dễ hiểu.
3. **Người bạn đồng hành AI (AI Companion)**: Nhân vật hoạt hình động vật 3D có tính cách độc lập (từ hiền lành đến nghiêm khắc/cà khịa hài hước) giao tiếp qua giao diện Video Call 1 chiều không mở camera người học.

**Sứ mệnh:** Giúp người học ngoại ngữ — bắt đầu từ người trưởng thành mất gốc tiếng Anh tại Việt Nam — xóa bỏ nỗi sợ nói sai, ghi nhớ từ vựng bền vững và sử dụng ngay kiến thức đã học vào giao tiếp thực tế hằng ngày.

**Khẩu hiệu (Product Slogan):** *LEARN SMARTER. SPEAK BETTER. GROW TOGETHER.*

**Tầm nhìn dài hạn:** Mở rộng thành nền tảng học đa ngôn ngữ trên một tài khoản duy nhất (tiếng Anh, Nhật, Hàn, Trung...), hỗ trợ đa nền tảng (Android, iOS), đa lứa tuổi (bổ sung Chế độ Học sinh/Trẻ em ở v2.0) và hệ sinh thái tùy biến/tạo nhân vật 3D riêng.

**Nguyên tắc sản phẩm bất biến:**
- **Learning First:** Ưu tiên hiệu quả giáo dục; không đánh đổi độ chính xác kiến thức lấy giao diện đẹp.
- **User Freedom & Control:** AI đề xuất kế hoạch và hoạt động, nhưng người học luôn có quyền chọn, bỏ qua hoặc điều chỉnh.
- **Privacy by Design:** Bảo vệ quyền riêng tư tối đa (không mở camera, không lưu hội thoại thường/tâm sự, không lưu bản ghi âm gốc mặc định).
- **Contextual & Continuous Learning:** Liên kết dữ liệu giữa học từ vựng và gọi AI để người học dùng ngay từ vừa học.
- **Multilingual & Modular Ready:** Thiết kế dữ liệu và phân hệ đủ linh hoạt để mở rộng ngôn ngữ và tính năng về sau mà không phải xây lại từ đầu.

---

## 1.2. Vấn đề người học (Problem Statement)

**Trạng thái:** `PROPOSED` *(Các giả thuyết sản phẩm cốt lõi, cần kiểm chứng hành vi thực tế trong Giai đoạn 10 — Closed Beta)*

| Mã | Giả thuyết vấn đề (Pain Point) | Biểu hiện ở người mất gốc A1–A2 (18–60+) | Hướng giải quyết của LINGO AI |
| :--- | :--- | :--- | :--- |
| **P1** | Học nhiều nhưng nhanh quên | Chỉ đọc/chép từ đơn lẻ, không ôn đúng thời điểm nên vài ngày sau quên sạch | Vocabulary Engine + Spaced Repetition (SRS) thích ứng theo từng từ |
| **P2** | Thiếu môi trường thực hành nói | Biết nghĩa từ khi đọc nhưng không có ai luyện phản xạ nghe – nói mỗi ngày | AI Video Call 1 chiều với nhân vật động vật 3D luyện nói mọi lúc |
| **P3** | Ngại giao tiếp, sợ bị chê cười | Ngại nói trước người thật, ngại mở camera khi phát âm sai hoặc ngồi ở nhà | Giao diện gọi chỉ hiện nhân vật 3D, tắt hoàn toàn camera người học |
| **P4** | Kiến thức và giao tiếp bị tách rời | Học từ vựng một nơi, khi nói chuyện lại không nhớ để lôi ra dùng | Vocabulary Integration: AI lồng ghép tự nhiên từ vừa học vào hội thoại |
| **P5** | Lộ trình cứng nhắc, dễ quá tải | Mục tiêu cố định quá nặng khiến người đi làm hoặc lớn tuổi bỏ ngang sau tuần đầu | Tốc độ học linh hoạt (5 / 10 / 15–20 từ/ngày) + Onboarding không áp lực |
| **P6** | Thiếu động lực duy trì lâu dài | Học với ứng dụng vô cảm dễ nhàm chán, không có cảm giác gắn kết | Nhân vật động vật 3D có cá tính (hiền → nghiêm khắc/cà khịa hài hước) + Companion Mode |

---

## 1.3. Đối tượng khách hàng mục tiêu (User Personas)

**Trạng thái:** `CONFIRMED`

### Đối tượng mũi nhọn MVP v1.0 (Beachhead Segment)
- **Trình độ:** Người mất gốc và mới bắt đầu tiếng Anh (**CEFR A1–A2**).
- **Độ tuổi:** Người trưởng thành **18+ mọi lứa tuổi (18–60+, không giới hạn trần tuổi trên)**.
- **Ranh giới loại trừ ở v1.0:** Thanh thiếu niên và trẻ em dưới 18 tuổi được tách chính thức sang lộ trình **v2.0** (Chế độ Học sinh / Trẻ em) để tuân thủ chính sách Google Play Families, Nghị định 13/2023/NĐ-CP và đảm bảo an toàn nội dung cho Companion Mode.

### 2 Phân nhóm tâm lý chính trong tập khách hàng MVP v1.0

| Thuộc tính | Persona 1A: Người trẻ mất gốc (18–30 tuổi) | Persona 1B: Người đi làm / Lớn tuổi mất gốc (31–60+ tuổi) |
| :--- | :--- | :--- |
| **Bối cảnh** | Sinh viên, người mới đi làm; biết lác đác từ đơn lẻ nhưng gần như không nói được câu hoàn chỉnh | Người đi làm, kinh doanh hoặc trung niên/lớn tuổi muốn học giao tiếp đời sống, du lịch hoặc nói chuyện cơ bản |
| **Rào cản lớn nhất** | Sợ phát âm sai, nhanh chán với kiểu học truyền thống khô khan | Quỹ thời gian ít (10–15 phút/ngày), ngại công nghệ phức tạp, dễ tự ti nếu bị sửa lỗi gắt |
| **Tốc độ học phù hợp** | 10–20 từ/ngày | 5–10 từ/ngày |
| **Gu nhân vật 3D** | Nhân vật động vật ngầu/hài hước, cà khịa nhẹ để tạo hứng thú | Nhân vật động vật dễ thương, hiền lành, kiên nhẫn, nói chậm và giải thích tiếng Việt rõ |
| **Khả năng chi trả** | Nhạy cảm về giá; cần thấy trải nghiệm gọi AI thực sự vui và hữu ích mới nâng cấp | Sẵn sàng chi trả tốt hơn nếu app dễ dùng, chữ rõ ràng và thấy nói được câu cơ bản |

### Nhóm khách hàng mở rộng ở các giai đoạn sau (`v1.1+` / `v2.0`)
- **Persona 2 (Intermediate Student / B1):** Cần luyện phản xạ nhanh, Real-time ngắt lời và ôn thi.
- **Persona 3 (Working Professional B1–B2):** Cần Business English, phỏng vấn, thuyết trình và chấm âm vị chi tiết.
- **Persona 4 (Language Enthusiast):** Học nhiều ngôn ngữ trên cùng một tài khoản.
- **Persona 5 (Kids & Teens — v2.0):** Có luồng xác minh phụ huynh, giao diện riêng và bộ lọc nội dung trẻ em.

---

## 1.4. Phân tích đối thủ & Khoảng trống thị trường (Competitor Analysis)

**Trạng thái:** `PROPOSED` *(Tổng hợp phân tích định vị cấp độ Discovery)*

| Nhóm đối thủ tại Việt Nam | Điểm mạnh chính | Điểm yếu / Khoảng trống với người mất gốc A1–A2 | Cơ hội khác biệt của LINGO AI |
| :--- | :--- | :--- | :--- |
| **App học từ vựng / Gamification** *(nhóm Duolingo...)* | Dễ tạo thói quen, giao diện vui nhộn, miễn phí rộng rãi | Ít hội thoại nói tự nhiên hai chiều; học xong vẫn khó mở miệng nói câu hoàn chỉnh | Kết nối trực tiếp từ vựng đã học vào cuộc gọi AI 3D để thực hành nói ngay |
| **App chấm phát âm chuyên sâu** *(nhóm ELSA...)* | Chấm âm vị chi tiết, lộ trình luyện phát âm bài bản | Tạo áp lực điểm số cao với người mất gốc; thiếu cảm giác trò chuyện tự nhiên cùng bạn đồng hành | Đánh giá độ dễ hiểu giao tiếp không áp lực ở v1.0 + nhân vật động vật 3D khen/cà khịa có cảm xúc |
| **AI Voice tổng quát** *(nhóm ChatGPT Voice...)* | Thông minh, trò chuyện tự do mọi chủ đề | Không có giáo trình từ vựng A1–A2 kiểm duyệt, không có SRS, không có nhân vật 3D và giao diện hỗ trợ người mất gốc (3 chế độ phụ đề) | Kết hợp giáo trình A1–A2 kiểm duyệt + SRS + phụ đề song ngữ + nhân vật 3D cá tính |
| **App / Khóa học gia sư người thật** | Giao tiếp trực tiếp với giáo viên | Học phí cao, phải đặt lịch trước, người mất gốc rất ngại mở camera và sợ nói sai | Gọi mọi lúc, chi phí thấp hơn nhiều, tắt hoàn toàn camera người học, không lo bị đánh giá |

---

## 1.5. Giá trị khác biệt cốt lõi (Unique Value Proposition)

**Trạng thái:** `CONFIRMED`

**Tuyên bố giá trị cốt lõi:** LINGO AI là ứng dụng học tiếng Anh trên Android giúp người trưởng thành mất gốc (18–60+) **học từ vựng có hệ thống và mở miệng nói ngay lập tức** thông qua cuộc gọi Video Call 1 chiều không lộ mặt với **nhân vật động vật 3D có tính cách riêng**, đồng thời bảo vệ tuyệt đối quyền riêng tư hội thoại.

**5 trụ cột giá trị:**
1. **Vòng lặp học khép kín (Learning Continuity):** Học từ vựng A1–A2 → Luyện Flashcard/Quiz/SRS → Gọi AI sử dụng ngay các từ vừa học → Nhận phản hồi và lưu thêm từ mới.
2. **An toàn tâm lý tuyệt đối:** Video Call 1 chiều chỉ hiển thị nhân vật động vật 3D, không bao giờ mở camera người học.
3. **Nhân vật động vật 3D có cá tính rõ rệt:** Tạo hình mặt và thân động vật từ dễ thương → hung dữ/ngầu tương ứng tính cách từ hiền lành → nghiêm khắc (khen nhiệt tình khi đúng, cà khịa duyên dáng không xúc phạm khi sai).
4. **Quyền riêng tư minh bạch (`Vocabulary-Only Memory`):** AI chỉ ghi nhớ dữ liệu từ vựng được phép lưu; không lưu hội thoại thường, không lưu tâm sự trong Companion Mode, không lưu âm thanh gốc.
5. **Trải nghiệm linh hoạt theo nhịp sống người lớn:** Mục tiêu 5 / 10 / 15–20 từ/ngày, Onboarding 4–5 bước không ép kiểm tra nói ngay, 3 chế độ phụ đề hỗ trợ người mất gốc.

---

## 1.6. Mô hình kinh doanh & Chiến lược chi phí (Business Model)

**Trạng thái:** `CONFIRMED` (Chiến lược 2 chặng & cấu trúc gói) | `PENDING` (Con số giá VND và hạn mức phút gọi cụ thể — chốt sau khi tính chi phí kỹ thuật ở Giai đoạn 04)

### Nguyên tắc tài chính & Lộ trình 2 chặng (`A + B`)
- **Ngân sách khởi động:** Chấp nhận chi phí cố định nhỏ một lần (ví dụ phí tài khoản nhà phát triển Google Play khoảng 25 USD); mục tiêu cốt lõi là **không phải bỏ tiền túi bù lỗ cho chi phí vận hành hằng tháng**.
- **Chặng 1 — Closed Beta (20–50 người dùng thử):** Vận hành ở mức chi phí gần 0 đồng bằng hạn mức miễn phí và nhóm thử nghiệm giới hạn để kiểm chứng tỷ lệ quay lại học (`Retention`), chất lượng phản hồi phát âm và chi phí AI thực tế trên mỗi người dùng.
- **Chặng 2 — Public Release v1.0 trên Google Play:** Áp dụng mô hình **Freemium tự nuôi chi phí** với **2 gói (`Free` + `Premium`)**; tạm dời gói `Pro` sang **v1.1+** khi có thêm tính năng cao cấp (Real-time ngắt lời, chấm âm vị chi tiết, tùy biến trang phục 3D).

### Cấu trúc phân tầng gói MVP v1.0

| Hạng mục | Gói Free (Tối ưu chi phí gần 0 đồng) | Gói Premium (Tự nuôi chi phí + biên lợi nhuận) | Gói Pro (`v1.1+`) |
| :--- | :--- | :--- | :--- |
| **Từ vựng A1–A2 (Flashcard, Quiz, SRS)** | Học từ vựng cơ bản lưu cục bộ (giới hạn số chủ đề/từ mỗi ngày — `PENDING`) | Mở toàn bộ kho từ vựng A1–A2 (600–1.000 từ) và SRS đầy đủ | Toàn bộ nội dung mở rộng |
| **Nhân vật động vật 3D** | 1 nhân vật mặc định (`PENDING` chốt cụ thể) | Mở đầy đủ cả 2 nhân vật MVP (Hiền & Nghiêm khắc) | Thư viện mở rộng & tùy biến 3D |
| **AI Video Call (Learning + Companion)** | Hạn mức dùng thử cực ngắn để trải nghiệm (`PENDING` số phút/lượt) | Hạn mức gọi AI Voice chất lượng cao theo tháng (giá bán > chi phí AI) | Hạn mức cao hơn + Real-time ngắt lời |
| **Chấm phát âm** | Độ dễ hiểu & chỉ rõ từ lệch + đọc mẫu IPA | Độ dễ hiểu & chỉ rõ từ lệch + đọc mẫu IPA | Chấm chi tiết từng âm vị (v1.1+) |
| **Báo cáo tiến độ** | Tiến độ cơ bản & báo cáo cục bộ trên máy | Báo cáo đầy đủ + đồng bộ chỉ số tiến bộ | Phân tích chuyên sâu |

### Chỉ số thành công (Success Metrics)
- **North Star Metric:** **Weekly Active Learners (WAL)** — số người dùng hoạt động trong tuần và hoàn thành ít nhất 1 chu trình học thực chất (*Học từ/kiến thức → Luyện tập → Vận dụng nói với AI → Nhận phản hồi*). Không dùng số lượt tải ứng dụng làm chỉ số thành công duy nhất.
- **Các KPI đi kèm:** `Activation Rate` (hoàn thành Onboarding & bài học đầu tiên), `DAU / WAU`, `Learning Completion Rate`, `Vocabulary Retention Rate`, `Speaking Practice Time`, `Day-7 / Day-30 Retention`, `AI Cost per User`, `Free-to-Paid Conversion Rate`, `Subscription Churn Rate`.

---

## 1.7. Danh mục tính năng thống nhất theo 22 phân hệ (Unified Feature List)

**Trạng thái:** `CONFIRMED` *(Thống nhất hoàn toàn theo bộ 22 phân hệ `SYS-01` → `SYS-22` thay cho bản 18 phân hệ cũ)*

| Mã | Tên phân hệ | Vai trò cốt lõi | Phạm vi trong MVP v1.0 | Giai đoạn mở rộng (`v1.1+` / `v2.0`) |
| :--- | :--- | :--- | :--- | :--- |
| `SYS-01` | User Management | Tài khoản & hồ sơ | Đăng ký/Đăng nhập nhanh, hồ sơ cơ bản, xóa tài khoản | Đồng bộ đa thiết bị nâng cao |
| `SYS-02` | Language Management | Quản lý ngôn ngữ | Tiếng Anh (học) + Tiếng Việt (giao diện); cấu trúc DB đa ngôn ngữ | Thêm ngoại ngữ & ngôn ngữ giao diện mới |
| `SYS-03` | Onboarding | Thiết lập ban đầu | Luồng 4–5 bước nhanh; chọn tốc độ 5/10/15–20 từ/ngày | Tối ưu cá nhân hóa theo hành vi |
| `SYS-04` | Assessment | Đánh giá đầu vào | Bài chạm chọn nghe/từ 60 giây (cục bộ 0 đồng) hoặc bỏ qua vào A1; Quick Assessment nói tùy chọn trên Home | Comprehensive Assessment 15–20 phút (7 kỹ năng) |
| `SYS-05` | Learning Management | Điều phối lộ trình | Kế hoạch hằng ngày cơ bản xoay quanh Từ vựng + Gọi AI | Khóa học chuyên biệt (Business, Travel, Exam...) |
| `SYS-06` | Vocabulary Engine | Hệ thống từ vựng | 300 từ (Beta) → 600–1.000 từ (Public); Flashcard, Quiz, Nghe/Phát âm, SRS, AI gợi ý lưu từ | Mở rộng đủ 6 dạng bài tập (Writing, Context Practice sâu) |
| `SYS-07` | Grammar Engine | Học ngữ pháp | Chưa đưa vào MVP v1.0 (chỉ sửa lỗi ngữ pháp cơ bản khi gọi AI) | Giáo trình ngữ pháp có cấu trúc (`v1.1+`) |
| `SYS-08` | AI Teacher | Gia sư AI | Dạy & giải thích ưu tiên tiếng Việt cho A1–A2; sửa lỗi cơ bản, đánh giá độ dễ hiểu phát âm | Tách tầng Intermediate/Advanced; chấm từng âm vị |
| `SYS-09` | AI Companion | Người bạn AI | 2 chế độ: Learning Mode & Companion Mode cơ bản; bộ lọc an toàn nội dung | Mở rộng kịch bản giải trí, kể chuyện chuyên sâu |
| `SYS-10` | AI Conversation | Quản lý hội thoại | Hội thoại có ngữ cảnh trong phiên; lồng ghép từ vựng vừa học; 4 chế độ cơ bản | Roleplay nhiều nhánh nâng cao |
| `SYS-11` | AI Avatar System | Nhân vật 3D | 2 nhân vật động vật 3D có sẵn (Dễ thương/Hiền & Hung dữ-Ngầu/Nghiêm khắc), đồng bộ khẩu hình & biểu cảm cơ bản | Tùy biến trang phục/phụ kiện (`v1.1+`), Tự tạo nhân vật (`Later`) |
| `SYS-12` | AI Voice System | Xử lý giọng nói | Video Call 1 chiều (không camera), Push-to-Talk, 3 chế độ phụ đề + tắt, lặp lại câu, chỉnh tốc độ | Real-time Conversation + Ngắt lời (Barge-in) (`v1.1+`) |
| `SYS-13` | AI Memory | Bộ nhớ từ vựng | Vocabulary-Only Memory; xác nhận `[SAVE]/[SKIP]` từ mới; không lưu hội thoại thường | Tinh chỉnh đề xuất từ thông minh hơn |
| `SYS-14` | Learning Analytics | Thống kê học tập | Chỉ số học tập cơ bản + nhãn lỗi học thuật trên server; Post-call Report chi tiết lưu cục bộ 7–30 ngày | Biểu đồ phân tích kỹ năng chuyên sâu (`v1.1+`) |
| `SYS-15` | Gamification | Trò chơi hóa | Streak & XP cơ bản tạo động lực (`PROPOSED` tinh gọn) | Level, Daily Missions, Achievements, Leaderboard, Weekly Challenges (`v1.1+`) |
| `SYS-16` | Bonding | Gắn kết nhân vật | Chưa đưa đầy đủ vào v1.0 | 5 cấp độ gắn kết (Stranger → Best Friend) & Character Rewards (`v1.1+`) |
| `SYS-17` | Notification | Thông báo | Nhắc học cơ bản có tắt/bật và khung giờ yên lặng (`PROPOSED` tinh gọn) | Tin nhắn thông minh theo tính cách nhân vật (`v1.1+`) |
| `SYS-18` | Offline Learning | Học ngoại tuyến | Lưu cục bộ kho từ vựng MVP để giảm chi phí server | Tải gói bài học lớn & đồng bộ xung đột phức tạp (`v1.1+`) |
| `SYS-19` | Subscription | Quản lý gói | Chặng 1 (Beta): Quota/phân quyền nội bộ; Chặng 2 (Public): 2 gói Free & Premium + Google Play Billing | Gói Pro (`v1.1+`) |
| `SYS-20` | Content Management | Quản lý học liệu | Kho từ vựng A1–A2 kiểm duyệt thủ công 100% (300 → 600–1.000 từ) | CMS quản trị đa giáo trình, đa ngôn ngữ |
| `SYS-21` | Admin Management | Quản trị hệ thống | Giám sát chi phí AI và lỗi hệ thống cơ bản | Dashboard quản trị phân quyền đầy đủ (`v1.1+`) |
| `SYS-22` | Security & Privacy | Bảo mật & riêng tư | Xóa âm thanh gốc & Companion Mode ngay; xóa tài khoản theo Google Play; rào chắn nội dung nhạy cảm | Kiểm định bảo mật nâng cao & chế độ trẻ em (`v2.0`) |

---

## 1.8. Phạm vi MVP v1.0 & Lộ trình phát hành (MVP Scope)

**Trạng thái:** `CONFIRMED`

### Must Have — Bắt buộc có trong MVP v1.0 (Android)
- **Tài khoản & Onboarding rút gọn (4–5 bước):** Đăng nhập nhanh, chọn mục tiêu & tốc độ **5 / 10 / 15–20 từ/ngày**, chọn 1 trong 2 nhân vật động vật 3D, làm bài chạm chọn nghe/từ 60 giây (cục bộ 0 đồng) **hoặc** bỏ qua vào thẳng A1.
- **Hệ thống Học từ vựng (`SYS-06`):** Kho **300 từ A1–A2 kiểm duyệt 100%** cho Closed Beta (mở rộng **600–1.000 từ** trước khi lên Google Play), Flashcard, Quiz, phát âm & nghe, thuật toán ôn tập **Spaced Repetition (SRS)**, đề xuất lưu từ từ AI (`[SAVE] / [SKIP]`).
- **AI Video Call 1 chiều (`SYS-08` đến `SYS-12`):**
  - Giao diện gọi chỉ hiển thị nhân vật động vật 3D (không mở camera người học).
  - **2 nhân vật động vật 3D có sẵn**: 1 con vật dễ thương (tính cách hiền lành, kiên nhẫn) và 1 con vật hung dữ/ngầu kiểu hoạt hình (tính cách nghiêm khắc, hài hước/cà khịa nhẹ, không xúc phạm).
  - Tương tác **Push-to-Talk**, lặp lại câu, chỉnh tốc độ nói, 4 trạng thái phụ đề (Tiếng Anh, Tiếng Việt, Song ngữ, Tắt).
  - **2 chế độ:** Learning Mode (lồng ghép từ vựng vừa học, sửa lỗi cơ bản, chấm độ dễ hiểu phát âm & chỉ rõ từ lệch + đọc mẫu IPA) và Companion Mode cơ bản (có bộ lọc an toàn chủ đề nhạy cảm).
- **Quyền riêng tư & Tiến độ cơ bản (`SYS-13`, `SYS-14`, `SYS-22`):** Vocabulary-Only Memory, lưu chỉ số & nhãn lỗi học thuật trên máy chủ, lưu `Post-call Report` chi tiết cục bộ 7–30 ngày, hỗ trợ xóa toàn bộ tài khoản.
- **Kiểm soát hạn mức & Thu phí (`SYS-19`):** Khung giới hạn lượt/phút gọi AI ở Closed Beta; tích hợp 2 gói `Free` và `Premium` qua Google Play Billing ở bước Public Release (Giai đoạn 11).

### Should Have — Dời sang `v1.1+`
- Hội thoại **Real-time Conversation** hỗ trợ ngắt lời AI (barge-in).
- Chấm phát âm chi tiết theo từng âm vị (**Phoneme-level scoring**).
- Giáo trình Ngữ pháp, Đọc, Viết chuyên sâu & Comprehensive Assessment 15–20 phút.
- Hệ thống Gamification đầy đủ (Leaderboard, Weekly Challenges, Achievements) & Character Bonding (5 cấp độ, trang phục/phụ kiện thưởng).
- Gói thành viên `Pro`, Offline Learning đầy đủ (tải nhiều gói bài học), và bản **iOS**.

### Later — Lộ trình dài hạn (`v2.0+`)
- Tự tạo nhân vật 3D riêng (`Custom Character Creation`) & thư viện nhân vật mở rộng.
- Mở rộng đa ngôn ngữ học (Nhật, Hàn, Trung...) và đa ngôn ngữ giao diện.
- **Chế độ Học sinh / Trẻ em dưới 18 tuổi** (có xác minh phụ huynh và bộ lọc Google Play Families).
- Tính năng cộng đồng (`Community`) và Character Marketplace.

---

## 1.9. Yêu cầu Quyền riêng tư & Quản trị Rủi ro (Privacy & Risks)

**Trạng thái:** `CONFIRMED`

### Quy tắc Quyền riêng tư & Bộ nhớ (`PRIVACY_REQUIREMENTS`)
1. **Không sử dụng camera:** Ứng dụng không xin quyền truy cập camera trên Android ở MVP v1.0.
2. **Xóa âm thanh tức thì:** Bản ghi âm giọng nói người dùng chỉ xử lý tạm thời để nhận diện lời nói/độ dễ hiểu rồi xóa ngay, không lưu mặc định.
3. **Phân tách tuyệt đối 2 chế độ:**
   - `Companion Mode`: Xóa hoàn toàn nội dung trò chuyện ngay khi kết thúc phiên, không lưu ở máy chủ lẫn điện thoại, không xây hồ sơ tâm lý/sở thích cá nhân.
   - `Learning Mode`: Xóa nội dung hội thoại (transcript) sau phiên; **máy chủ** chỉ giữ *chỉ số tổng hợp và nhãn lỗi học thuật phi cá nhân*; **điện thoại người dùng** giữ tạm chi tiết `Post-call Report` trong **7–30 ngày** (có nút xóa tay bất kỳ lúc nào).
4. **Rào chắn an toàn nội dung (`Companion Mode`):** Tự động từ chối hoặc chuyển hướng nhẹ nhàng các chủ đề 18+, bạo lực/tự hại, chính trị nhạy cảm, kích động thù hằn và không cung cấp tư vấn y tế/tài chính/pháp lý chuyên sâu theo chuẩn Google Play.
5. **Quyền xóa dữ liệu:** Người dùng có thể yêu cầu xóa toàn bộ tài khoản, dữ liệu từ vựng và tiến độ học tập ngay trong ứng dụng (đáp ứng yêu cầu bắt buộc của Google Play & Nghị định 13/2023/NĐ-CP).

### Ma trận Rủi ro Sản phẩm trọng yếu (`PRODUCT_RISKS`)

| Rủi ro | Mức độ | Nguyên nhân gốc | Biện pháp kiểm soát ngay từ thiết kế |
| :--- | :--- | :--- | :--- |
| **Vỡ chi phí AI Voice** | Cao | Người dùng Free hoặc Companion Mode gọi quá lâu | Gói Free chỉ dùng thử cực ngắn; kiểm soát chặt bằng Quota ở Giai đoạn 06; đo `AI Cost per User` ở Closed Beta trước khi định giá Premium |
| **Nhận diện sai giọng người mất gốc** | Cao | Phát âm A1–A2 thường lệch chuẩn, dễ gây ức chế nếu AI hiểu sai | Yêu cầu AI hỏi lại nhẹ nhàng khi không nghe rõ (không đoán bừa); chấm theo độ dễ hiểu ở v1.0 và kiểm thử trực tiếp với người mất gốc thật ở Beta |
| **Độ trễ gọi thoại & giật 3D trên Android tầm trung** | Cao | Thiết bị Android tại Việt Nam đa dạng cấu hình | Dùng Push-to-Talk ở v1.0 (giảm phức tạp luồng mạng), tạo hình động vật 3D tối giản/nhẹ, kiểm thử trên máy Android tầm trung ở Giai đoạn 09 |
| **Người mất gốc bỏ cuộc sau tuần đầu** | Trung bình – Cao | Quá tải từ vựng hoặc sợ nói sai | Onboarding 4–5 bước bỏ qua test nói; chọn linh hoạt 5/10/15–20 từ/ngày; tắt camera; nhân vật động vật dễ thương nâng đỡ tâm lý |
| **AI sửa sai kiến thức hoặc cà khịa quá đà** | Trung bình | Phản hồi AI thiếu kiểm soát | Kiến thức từ vựng nền tảng kiểm duyệt tay 100%; tách riêng `Correction Intensity` và `Character Personality`; cấm tuyệt đối từ ngữ xúc phạm |
| **Từ chối duyệt app trên Google Play** | Trung bình | Khai báo Data Safety sai hoặc vướng chính sách độ tuổi | Chốt rõ 18+ cho v1.0, không xin quyền camera, có nút xóa tài khoản và chính sách bảo mật khớp 100% hành vi lưu dữ liệu |

---

## 1.10. Sổ đăng ký quyết định & 2 điểm cần chốt để đóng Giai đoạn 01 (Discovery Decision Register)

### Tóm tắt trạng thái quyết định
- **Đã xác nhận (`CONFIRMED`):** Tầm nhìn, Video Call 1 chiều 3D không camera, Phạm vi MVP v1.0 (lát cắt dọc), Khách hàng mục tiêu (A1–A2, 18–60+, Kids v2.0), Tạo hình nhân vật động vật 3D (2 nhân vật MVP), Chiến lược chi phí & gói 2 chặng (`A + B`), Chiến lược nội dung 2 chặng (300 → 600–1.000 từ kiểm duyệt 100%), Quy tắc Privacy (`A + 1 phần C`), Luồng Onboarding 4–5 bước (`D + A`), Quy tắc chấm phát âm (`Phương án C`), Rào chắn an toàn Companion Mode, Bộ 22 phân hệ thống nhất (`SYS-01` → `SYS-22`).
- **Đề xuất (`PROPOSED`):** 6 giả thuyết vấn đề người học (kiểm chứng ở Closed Beta), Phân tích đối thủ, Tối giản Gamification (chỉ giữ Streak/XP cơ bản) & Notification cơ bản trong v1.0.

### 2 điểm nhỏ còn chờ xác nhận (`PENDING`) trước khi sang Giai đoạn 02 (PRD)

1. **Bố cục ưu tiên của màn hình Home (MVP v1.0):** Nên ưu tiên hiển thị nổi bật nhất **Nút Gọi AI 3D + Kế hoạch học hôm nay (Ôn từ SRS / Học từ mới)** ngay nửa trên màn hình (tối giản cho người 18–60+ dễ bấm), và ẩn bớt các khối v1.1+ (như Daily Missions/Leaderboard) để không rối mắt — bạn đồng ý hướng bố cục tối giản này không?
2. **Khung giới hạn tạm thời cho gói Free ở giai đoạn thử nghiệm (Closed Beta / trước khi có bảng giá kỹ thuật ở Giai đoạn 04):** Nên đặt mặc định gói Free ở mức **học từ vựng cơ bản miễn phí + 1 nhân vật động vật mặc định + giới hạn khoảng 3–5 phút (hoặc 1–2 lượt gọi) AI Call mỗi ngày** để đủ trải nghiệm mà không phát sinh chi phí lớn — bạn đồng ý khung tạm này để làm đầu vào viết PRD (Giai đoạn 02) không?
