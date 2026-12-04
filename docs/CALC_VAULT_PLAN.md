# KẾ HOẠCH DỰ ÁN: SECRET VAULT (CALCULATOR CAMOUFLAGE)
## Ứng dụng Ngụy trang & Khóa Ảnh, Video, Tài liệu Bí mật

- **Package Name / Bundle ID:** `com.vn.hifi`

---

## I. GỢI Ý ĐẶT TÊN APP CHUẨN ASO (App Store Optimization)

> **Công thức ASO chuẩn:** `[Tên thương hiệu ngắn] - [Từ khóa chính có lượt tìm kiếm cao]` (Tối đa 30 ký tự cho iOS, 30 ký tự cho Google Play).

### Nhóm 1: Ngụy trang Máy tính (Dễ lên top tìm kiếm nhất)
1. **CalcVault - Hide Photo, Video**
   - *Subtitle/Short description:* Secret calculator & photo lock
   - *Ưu điểm:* Ngắn gọn, từ khóa "Hide Photo", "Video", "CalcVault" cực mạnh trên ASO toàn cầu.
2. **Kalk: Secret Photo Vault**
   - *Subtitle/Short description:* Calculator lock & file hider
   - *Ưu điểm:* Tên "Kalk" phát âm giống Calculator, hiện đại, dễ nhớ như một thương hiệu độc lập.
3. **Secret Calc - Khóa Ảnh, Video** *(Tối ưu thị trường Việt Nam)*
   - *Subtitle/Short description:* Máy tính ẩn ảnh & tài liệu bảo mật
   - *Ưu điểm:* Thân thiện, đánh trúng tâm lý người dùng Việt tìm kiếm từ "khóa ảnh", "máy tính".

### Nhóm 2: Ngụy trang Đa năng (Hiện đại, cao cấp hơn)
4. **Vaulty: Private Media Locker**
   - *Subtitle/Short description:* Disguised photo & video vault
5. **GhostVault - Secret Gallery**
   - *Subtitle/Short description:* Hidden safe for photo & notes

---

## II. ĐỊNH HÌNH KIẾN TRÚC & TÍNH NĂNG CHÍNH (SCOPE)

```mermaid
flowchart TD
    A[Mở ứng dụng] --> B[Giao diện Máy tính hoạt động 100%]
    B -- Nhập phép tính thường '5 + 8 =' --> C[Hiển thị kết quả: 13]
    B -- Nhập PIN bí mật '1998=' --> D{Kiểm tra loại PIN}
    D -- Mã thật --> E[Kho thật: Toàn bộ Ảnh, Video, File riêng tư]
    D -- Mã giả Decoy --> F[Kho giả: 2-3 ảnh phong cảnh trống trơn]
    B -- Nhập sai liên tiếp 3 lần --> G[Chụp ảnh camera trước ẩn - Intruder Selfie]
```

### 1. Vỏ bọc (Disguise Layer)
- **Giao diện Máy tính thật (Functional Calculator):**
  - Thực hiện đầy đủ các phép toán cộng, trừ, nhân, chia, phần trăm.
  - Người ngoài bấm vào không hề nghi ngờ, hoạt động mượt mà.
- **Trigger bí mật:**
  - Nhập mã PIN (VD: `7788`) rồi bấm phím `=` để mở khóa.
  - Hỗ trợ đổi icon app bên ngoài launcher (Dynamic Icon).

### 2. Kho bí mật (Real Vault)
- **Quản lý đa phương tiện:**
  - Thư mục Ảnh (Album), Thư mục Video, Thư mục File/Tài liệu, Ghi chú bí mật.
- **Trình xem đa phương tiện nội bộ (Built-in Viewer/Player):**
  - Trình chiếu ảnh phóng to/thu nhỏ mượt mà.
  - Trình phát Video cục bộ có hỗ trợ tạm dừng, tua nhanh.
- **Nhập/Xuất an toàn:**
  - Import ảnh/video từ thư viện máy.
  - Hỗ trợ nhắc nhở xóa file gốc khỏi Album hệ thống để không để lại dấu vết.

### 3. Tính năng Cao cấp (Dành cho bản Pro)
- **Mật khẩu kép (Decoy / Fake Vault):** Cài đặt mã PIN thứ 2 mở ra một kho giả rỗng để đối phó khi bị ép mở khóa.
- **Bẫy kẻ đột nhập (Intruder Selfie):** Tự động kích hoạt camera trước chụp ảnh khi ai đó nhập sai mã quá 3 lần.
- **Cơ chế bảo vệ tức thì:** Úp màn hình điện thoại xuống bàn (Face Down) -> Tự động đóng kho bí mật và chuyển ngay về màn hình máy tính.

### 4. Sơ đồ Màn hình & Điều hướng (Không dùng Bottom Tab Bar)
Mỗi chức năng chỉ nằm ở đúng 1 màn hình, tránh trùng lặp:
1. **Nhóm Vỏ bọc & PIN:**
   - `CalculatorScreen` (Mặc định): Máy tính thật; nhập `PIN + =` để mở Kho thật/Kho giả; sai 3 lần tự chụp Intruder Selfie.
   - `PinConfigScreen`: Dùng chung cho tạo PIN lần đầu, đổi PIN thật và cài/đổi Decoy PIN.
2. **Nhóm Kho Bí mật (Mở khóa vào thẳng Thư mục):**
   - `VaultFoldersScreen`: Hiển thị tất cả thư mục (*Ảnh, Video, Tài liệu, Ghi chú* + album tự tạo). Header có nút **`+ Import`** góc phải (mở `ImportBottomSheet` dùng chung), nút **Cài đặt**, và nút **Khóa nhanh**. *Decoy Vault dùng chung UI này nhưng tách riêng 2 DB `sqflite_sqlcipher` độc lập (`real_vault.db` / `decoy_vault.db`) và ẩn mục nhạy cảm.*
   - `FolderDetailScreen`: Danh sách/lưới item bên trong thư mục đang mở (hỗ trợ chọn nhiều để Unhide, Di chuyển, Xóa và nhập nhanh vào đúng thư mục đó).
3. **Nhóm Trình xem & Soạn thảo Nội bộ:**
   - `MediaViewerScreen` (Xem ảnh zoom/pan), `VideoPlayerScreen` (Phát video cục bộ), `DocumentViewerScreen` (Xem tài liệu), `NoteEditorScreen` (Tạo/xem/sửa ghi chú bí mật).
4. **Nhóm Cài đặt & Bảo mật:**
   - `SettingsScreen`: Điểm cấu hình duy nhất (Đổi PIN, Decoy PIN, Face Down Lock, Intruder Selfie, Dynamic Icon) + `IntruderLogsScreen` (xem ảnh kẻ đột nhập, ẩn hoàn toàn khi ở Decoy Mode).
   - `Face Down Lock`, `Background Auto-Lock` và `FLAG_SECURE` gắn ở lớp bọc Vault Wrapper để không lặp lại ở từng màn hình con.

---

## III. KIẾN TRÚC KỸ THUẬT (FLUTTER TECH STACK)

1. **Framework:** Flutter 3.x / Dart 3.x
2. **State Management:** Provider / Riverpod
3. **Database:** `sqflite` (hoặc `sqflite_sqlcipher`) quản lý thư mục, metadata, tags.
4. **Key Management:** `flutter_secure_storage` (lưu PIN hash, Decoy PIN hash, mã hóa muối PBKDF2).
5. **Storage & Media Handling:**
   - Media Picker: `image_picker` hoặc `wechat_assets_picker` (chọn nhiều ảnh/video mượt mà).
   - Video Player: `video_player` / `chewie`.
   - File Path: `path_provider` (lưu vào thư mục private sandbox của app).
6. **Bảo mật:**
   - Mã hóa file stream hoặc đổi tên & che giấu header file.
   - Bật `FLAG_SECURE` trên Android để chặn chụp màn hình và che giao diện trong Recent Apps đa nhiệm.
   - Hoàn toàn **Offline 100% (Zero Network Permission)** trong `AndroidManifest.xml` và `Info.plist`.

---

## IV. LỘ TRÌNH TRIỂN KHAI THEO GIAI ĐOẠN (ROADMAP)

### Giai đoạn 1: Nền tảng & Vỏ bọc Máy tính (Tuần 1)
- [ ] Khởi tạo dự án Flutter mới (`calc_vault`).
- [ ] Thiết kế bàn phím & logic tính toán máy tính chuẩn xác.
- [ ] Xây dựng luồng tạo mã PIN lần đầu và luồng kiểm tra mã bí mật qua phím `=`.
- [ ] Tích hợp `flutter_secure_storage` lưu trữ mã PIN an toàn.

### Giai đoạn 2: Quản lý Kho Lưu Trữ & Media (Tuần 2)
- [ ] Thiết lập SQLite quản lý Album, danh sách Ảnh, Video, Tài liệu.
- [ ] Tích hợp bộ chọn ảnh/video từ máy vào thư mục sandbox riêng của app.
- [ ] Xây dựng màn hình xem ảnh (Gallery viewer) và xem Video (Video player).
- [ ] Cơ chế xuất ngược ảnh/video về lại Thư viện máy (Unhide).

### Giai đoạn 3: Tính năng Bảo mật Nâng cao (Tuần 3)
- [ ] Mật khẩu kép (Decoy Vault).
- [ ] Chụp ảnh kẻ đột nhập khi nhập sai mật khẩu (Intruder Selfie với `camera`).
- [ ] Khóa tự động khi app vào background hoặc úp điện thoại (Proximity/Lifecycle sensor).
- [ ] Bật chế độ che màn hình Recent Apps (Privacy blur).

### Giai đoạn 4: Hoàn thiện & Tối ưu ASO (Tuần 4)
- [ ] Tối ưu icon ứng dụng, screenshot giới thiệu trên Store.
- [ ] Viết chính sách bảo mật (Privacy Policy - nhấn mạnh Offline 100%).
- [ ] Build & Test trên cả Android và iOS.
