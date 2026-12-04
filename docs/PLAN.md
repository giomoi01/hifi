# Kế Hoạch Phát Triển Ứng Dụng HiFi Vault (`com.vn.hifi`)

> Tài liệu này tổng hợp kiến trúc, phạm vi màn hình và phân rã nhiệm vụ cho **Đợt 1 (Core MVP)** và **Đợt 2 (Security Pro)** để xác nhận trước khi khởi tạo mã nguồn tại `d:\Develop\hifi\frontend\`.

---

## 1. Tổng Quan & Quyết Định Đã Chốt

| Hạng mục | Quyết định đã chốt |
| :--- | :--- |
| **Package & Nền tảng** | `com.vn.hifi` — Flutter 3.x / Dart 3.x tại `d:\Develop\hifi\frontend\`, ngôn ngữ hiển thị **Tiếng Việt**. |
| **Giao diện (Crisp Light Mode)** | Theo Google Stitch Project `5811809590133516114`: Nền `#FFFFFF`, thẻ `#F8FAFC` / `#F1F5F9`, viền `#E2E8F0`, chữ chính `#0F172A`, chữ phụ `#64748B`, nhấn Emerald `#059669`, Amber `#F59E0B`, Đỏ `#DC2626`. **Tuyệt đối không dùng màu tím.** Font nhúng local tại `assets/fonts/` (không dùng `google_fonts` runtime). |
| **Offline 100% (Zero Network)** | Không khai báo quyền `INTERNET` (`tools:node="remove"` trong `AndroidManifest.xml`), không dùng `http`, `google_sign_in`, `in_app_update`, `url_launcher`. |
| **Bảo mật hệ thống** | `android:allowBackup="false"`, bật `FLAG_SECURE` (chặn chụp màn hình/quay màn hình) và Privacy Blur khi app vào nền trên Android/iOS. |
| **Mã hóa & Lưu trữ ngoài (SAF)** | Trên Android tự động tạo & lưu mặc định tại **`Documents/HiFiVault/`** (trên iOS lưu trong app + hỗ trợ đồng bộ ra *Files*) để **gỡ app không mất data**. Toàn bộ Ảnh, Tài liệu, **Video** và bản sao DB (`sqflite_sqlcipher`) được **mã hóa AES-256 trên Isolate** trước khi ghi. Phát video bằng Local Stream Proxy AES (`127.0.0.1`) ngay từ Đợt 1. |
| **Quên PIN & Khôi phục app** | Cấp **Mã Khôi Phục (Recovery Key)** 1 lần lúc tạo PIN (kèm nút mở app Mail/Chia sẻ sẵn có trên máy để người dùng tự gửi Recovery Key về Email cá nhân, **giữ 0 quyền `INTERNET`**). Khi cài lại app, chọn lại `Documents/HiFiVault/` (hoặc file `.hifi`) + nhập PIN/Recovery Key cũ để khôi phục toàn bộ. |
| **Kiến trúc & Chuẩn Code (P0)** | Hybrid Layered + Feature-first, `provider` (`ChangeNotifier`) + `go_router`. Tách riêng `*_styles.dart` cho UI, mỗi hàm `<= 50` dòng, mỗi file `<= 1000` dòng. Ưu tiên áp dụng các skill `flutter-*` và `dart-*`. |

---

## 2. Kiến Trúc Thư Mục `frontend/lib/`

Áp dụng mô hình phân lớp (`UI` -> `Repository` -> `Service`) kết hợp tổ chức `ui/features/` theo từng tính năng:

```text
frontend/lib/
├── main.dart                         # Khởi tạo app, khóa hướng/bảo mật nền tảng, Provider root
├── app.dart                          # MaterialApp.router, Crisp Light Theme, Privacy Blur overlay
├── app_router.dart                   # Cấu hình GoRouter (không dùng Bottom Tab Bar)
├── data/
│   ├── models/                       # Raw DB/Storage DTOs (map SQLCipher / JSON)
│   ├── services/
│   │   ├── database_service.dart     # Quản lý kết nối sqflite_sqlcipher (Main & Decoy DB)
│   │   ├── crypto_service.dart       # Mã hóa/giải mã AES-256 trên Isolate
│   │   ├── storage_service.dart      # Thao tác file trên thư mục ngoài do user chọn (SAF / Files)
│   │   ├── backup_service.dart       # Đóng gói & giải nén file sao lưu .hifi / đồng bộ DB ra thư mục ngoài
│   │   ├── security_platform_service.dart # MethodChannel FLAG_SECURE & Privacy Blur
│   │   ├── video_stream_proxy_service.dart# [Đợt 1] Local loopback HTTP proxy (127.0.0.1) giải mã AES video
│   │   ├── intruder_camera_service.dart   # [Đợt 2] Chụp ảnh camera trước khi sai PIN
│   │   ├── sensor_lock_service.dart       # [Đợt 2] Cảm biến úp máy (Face Down Lock)
│   │   └── icon_switcher_service.dart     # [Đợt 2] Đổi icon app (activity-alias / iOS)
│   └── repositories/
│       ├── auth_repository.dart      # Xác thực PIN thật / Decoy PIN, đổi PIN
│       ├── folder_repository.dart    # CRUD thư mục trong két
│       ├── media_repository.dart     # Nhập, giải mã, xóa, di chuyển ảnh/video/tài liệu
│       ├── note_repository.dart      # CRUD ghi chú bảo mật trong SQLCipher
│       ├── settings_repository.dart  # Lưu cấu hình bảo mật & sao lưu
│       └── intruder_repository.dart  # [Đợt 2] Lưu & truy vấn nhật ký kẻ xâm nhập
├── domain/
│   └── models/
│       ├── vault_folder.dart         # Domain model Thư mục
│       ├── vault_item.dart           # Domain model Tệp (ảnh, video, tài liệu)
│       ├── vault_note.dart           # Domain model Ghi chú
│       ├── app_settings.dart         # Trạng thái cấu hình bảo mật
│       ├── backup_manifest.dart      # Metadata gói sao lưu .hifi
│       └── intruder_log.dart         # [Đợt 2] Bản ghi ảnh & thời gian nhập sai PIN
└── ui/
    ├── core/
    │   ├── theme/
    │   │   ├── app_colors.dart       # Bảng màu Crisp Light Mode (cấm màu tím)
    │   │   ├── app_typography.dart   # Typography dùng font local
    │   │   └── app_theme.dart        # ThemeData tổng hợp
    │   └── widgets/                  # Shared widgets (mỗi widget có *_styles.dart riêng)
    └── features/
        ├── calculator/               # CalculatorScreen + ViewModel + calculator_styles.dart
        ├── pin_config/               # PinConfigScreen + ViewModel + pin_config_styles.dart
        ├── vault_folders/            # VaultFoldersScreen + ViewModel + vault_folders_styles.dart
        ├── folder_detail/            # FolderDetailScreen + ViewModel + folder_detail_styles.dart
        ├── media_viewer/             # MediaViewerScreen + ViewModel + media_viewer_styles.dart
        ├── video_player/             # VideoPlayerScreen + ViewModel + video_player_styles.dart
        ├── document_viewer/          # DocumentViewerScreen + ViewModel + document_viewer_styles.dart
        ├── note_editor/              # NoteEditorScreen + ViewModel + note_editor_styles.dart
        ├── settings/                 # SettingsScreen + ViewModel + settings_styles.dart
        └── intruder_logs/            # [Đợt 2] IntruderLogsScreen + ViewModel + intruder_logs_styles.dart
```

---

## 3. Bảng Tổng Hợp Chức Năng & Danh Sách Màn Hình

Ứng dụng **không sử dụng Bottom Tab Bar**. Mở khóa từ máy tính sẽ vào thẳng `VaultFoldersScreen`.

| STT | Màn hình | Route | Đợt | Chức năng chính |
| :-: | :--- | :--- | :-: | :--- |
| 1 | `CalculatorScreen` | `/` | 1 | Máy tính bỏ túi hoạt động thật (`+`, `-`, `×`, `÷`, `%`, nút xóa `⌫`), nhập PIN + `=` để mở két (hoặc mở Decoy Vault ở Đợt 2). Chạm giữ/nút ẩn để khôi phục từ `.hifi` khi mới cài app. |
| 2 | `PinConfigScreen` | `/pin-config` | 1 & 2 | Màn hình dùng chung cho **Tạo PIN lần đầu**, **Đổi PIN chính**, và **Thiết lập Decoy PIN** (Đợt 2) theo tham số chế độ. |
| 3 | `VaultFoldersScreen` | `/vault` | 1 | Màn hình chính sau mở khóa: danh sách/lưới thư mục, nút `+ Nhập` ở góc phải trên (nhập ảnh/video/tài liệu hoặc tạo ghi chú/thư mục), nút mở `SettingsScreen`. |
| 4 | `FolderDetailScreen` | `/vault/folder/:id` | 1 | Hiển thị các mục trong thư mục (ảnh, video, tài liệu, ghi chú), chọn nhiều mục để xóa/di chuyển, nhập thêm tệp vào thư mục. |
| 5 | `MediaViewerScreen` | `/viewer/image/:id` | 1 | Xem ảnh đã giải mã từ AES, hỗ trợ thu phóng (pinch-to-zoom) và nút chuyển **nền tối** khi xem ảnh. |
| 6 | `VideoPlayerScreen` | `/viewer/video/:id` | 1 | Phát video đã mã hóa AES từ thư mục ngoài thông qua Local AES Stream Proxy (`127.0.0.1`). |
| 7 | `DocumentViewerScreen` | `/viewer/doc/:id` | 1 | Xem tài liệu (PDF/văn bản) sau khi giải mã AES an toàn trong bộ nhớ/tệp tạm và tự hủy tệp tạm khi thoát. |
| 8 | `NoteEditorScreen` | `/viewer/note/:id` | 1 | Tạo và chỉnh sửa ghi chú văn bản lưu trực tiếp trong `sqflite_sqlcipher`. |
| 9 | `SettingsScreen` | `/settings` | 1 & 2 | Đợt 1: Đổi PIN, **Sao lưu & Khôi phục `.hifi`**, Khóa ngay. Đợt 2: Decoy PIN, Chụp kẻ xâm nhập, Face Down Lock, Đổi Icon app (ẩn toàn bộ mục nhạy cảm khi đang ở chế độ Decoy). |
| 10 | `IntruderLogsScreen` | `/settings/intruders` | 2 | Xem danh sách ảnh camera trước và mốc thời gian khi có người nhập sai PIN. |

---

## 4. Chia Nhỏ Nhiệm Vụ (Task Breakdown)

### Đợt 1: Core MVP (Nền tảng Offline + Két Bảo Mật + Sao Lưu `.hifi`)

1. **Khởi tạo dự án & Cấu hình Offline 100%**
   - Tạo Flutter project tại `d:\Develop\hifi\frontend` với package `com.vn.hifi`, nhúng font local vào `assets/fonts/` và khai báo `pubspec.yaml` (chỉ dùng gói offline: `provider`, `go_router`, `sqflite_sqlcipher`, `cryptography` / `encrypt`, `path_provider`, `file_picker`, `image_picker`, `video_player`, v.v.).
   - Cấu hình `AndroidManifest.xml`: thêm `tools:node="remove"` cho `android.permission.INTERNET`, đặt `android:allowBackup="false"`.
   - *Verify:* `flutter pub get` thành công; kiểm tra `AndroidManifest.xml` không có quyền mạng.
2. **Bảo mật Platform (`FLAG_SECURE` & Privacy Blur) + Crisp Light Theme**
   - Triển khai `SecurityPlatformService` (MethodChannel Android `FLAG_SECURE` + iOS privacy screen overlay khi `AppLifecycleState.inactive/paused`).
   - Xây dựng `app_colors.dart`, `app_typography.dart`, `app_theme.dart` đúng bảng màu Crisp Light Mode (không màu tím).
   - *Verify:* Chạy thử app, chuyển sang app switcher thấy màn hình mờ/che nội dung; kiểm tra lint không có mã màu tím.
3. **Tầng Data: SQLCipher, AES Isolate & Lưu Trữ Thư Mục Ngoài (SAF)**
   - Xây dựng `DatabaseService` (`sqflite_sqlcipher`), `CryptoService` (mã hóa/giải mã AES-256 trên Isolate cho Ảnh, Tài liệu và **Video**), `StorageService` (đọc/ghi file trực tiếp trên thư mục ngoài do người dùng chọn qua SAF/Files + đồng bộ bản sao DB mã hóa ra thư mục ngoài).
   - Tạo đầy đủ Domain Models và Repositories (`AuthRepository`, `FolderRepository`, `MediaRepository`, `NoteRepository`, `SettingsRepository`).
   - *Verify:* Viết Unit Test (`dart-add-unit-test`) cho `CryptoService` (mã hóa -> giải mã khớp bytes) và `DatabaseService` (mở sai khóa thất bại, đúng khóa thành công).
4. **Luồng Máy Tính & Cấu Hình PIN**
   - Xây dựng `CalculatorScreen` + `CalculatorViewModel` + `calculator_styles.dart` (tính toán chuẩn, nút xóa `⌫`, bắt chuỗi `PIN + =`).
   - Xây dựng `PinConfigScreen` + `PinConfigViewModel` + `pin_config_styles.dart` (chế độ Tạo PIN lần đầu + chọn thư mục lưu trữ ngoài & Đổi PIN).
   - Cấu hình `AppRouter` (`go_router`) điều hướng khởi tạo: chưa có PIN -> `PinConfigScreen`, đã có PIN -> `CalculatorScreen`.
   - *Verify:* Widget Test (`flutter-add-widget-test`) kiểm tra phép tính, nút `⌫`, nhập đúng `PIN + =` chuyển vào `/vault`.
5. **Quản Lý Két: Thư Mục & Chi Tiết Thư Mục**
   - Xây dựng `VaultFoldersScreen` (vào thẳng danh sách thư mục, nút `+ Nhập` góc phải trên, nút `Cài đặt`) và `FolderDetailScreen` (danh sách tệp/ghi chú, chọn nhiều để xóa/di chuyển).
   - Tích hợp nhập **Ảnh, Tài liệu và Video**: toàn bộ được mã hóa AES-256 trên Isolate trước khi ghi ra thư mục ngoài (tuyệt đối không để file thô lộ ra ngoài).
   - *Verify:* Widget Test & test tích hợp luồng tạo thư mục, nhập tệp giả lập, kiểm tra file ghi ra đĩa là dữ liệu đã mã hóa, xóa tệp.
6. **Các Trình Xem, Local AES Stream Proxy & Ghi Chú**
   - Xây dựng `VideoStreamProxyService` chạy HTTP loopback `127.0.0.1` (nội bộ thiết bị, không ra mạng) hỗ trợ Range Request giải mã AES theo từng chunk cho `VideoPlayerScreen` (không tạo file video thô ra đĩa).
   - Xây dựng `MediaViewerScreen` (zoom + nút chuyển nền tối), `DocumentViewerScreen` (giải mã tạm trong RAM/cache & tự hủy ngay khi thoát), `NoteEditorScreen` (lưu SQLCipher).
   - *Verify:* Unit Test HTTP Range Request trên `127.0.0.1` trả về đúng byte video đã giải mã; kiểm tra mở từng loại nội dung không crash và tự dọn file tạm.
7. **Cài Đặt & Khôi Phục Dữ Liệu Khi Cài Lại App**
   - Xây dựng cơ chế **Khôi phục từ thư mục ngoài / file `.hifi`**: khi cài lại app, người dùng chọn lại thư mục ngoài đã lưu (hoặc file `.hifi`) và nhập PIN/mật khẩu cũ để giải mã DB + toàn bộ Ảnh/Video/Tài liệu.
   - Xây dựng `SettingsScreen` (Đổi PIN, Đổi/Sao lưu thư mục ngoài, Khôi phục dữ liệu cũ, Khóa ngay).
   - *Verify:* Unit Test xóa sạch dữ liệu app -> trỏ lại thư mục ngoài giả lập -> nhập PIN đúng (khôi phục thành công) và PIN sai (từ chối).

#### Tiêu Chí Nghiệm Thu Đợt 1
- [ ] `flutter analyze` trả về 0 errors / 0 warnings.
- [ ] `flutter test` toàn bộ Unit Test & Widget Test đạt 100%.
- [ ] Kiểm tra file build/merged manifest (`AndroidManifest.xml`): **0 quyền `INTERNET`** (Loopback `127.0.0.1` không cần quyền mạng ngoài), `allowBackup="false"`.
- [ ] Kiểm tra tuân thủ P0: mọi hàm `<= 50` dòng, mọi file `<= 1000` dòng, mỗi màn hình có `*_styles.dart` riêng, không dùng màu tím.

---

### Đợt 2: Security Pro (Ngụy Trang & Phòng Thủ Chủ Động)

1. **Decoy Vault (Két Giả Độc Lập)**
   - Mở rộng `DatabaseService` & `AuthRepository` hỗ trợ `decoy_vault.db` tách biệt hoàn toàn với `main_vault.db`.
   - Tái sử dụng `PinConfigScreen` ở chế độ thiết lập Decoy PIN; cập nhật `SettingsScreen` tự động ẩn các mục nhạy cảm khi đăng nhập bằng Decoy PIN.
   - *Verify:* Unit Test xác nhận nhập Decoy PIN chỉ đọc `decoy_vault.db`, không lộ dữ liệu `main_vault.db`.
2. **Intruder Selfie & Nhật Ký Xâm Nhập**
   - Xây dựng `IntruderCameraService` chụp âm thầm bằng camera trước khi nhập sai PIN vượt ngưỡng, lưu ảnh mã hóa AES qua `IntruderRepository`.
   - Xây dựng `IntruderLogsScreen` + `intruder_logs_styles.dart` hiển thị ảnh và thời gian vi phạm.
   - *Verify:* Unit/Widget Test luồng ghi nhận log sai PIN và hiển thị danh sách trên `IntruderLogsScreen`.
3. **Face Down Lock (Khóa Khi Úp Máy)**
   - Xây dựng `SensorLockService` kết hợp cảm biến gia tốc + `AppLifecycleState` tự động khóa về `CalculatorScreen` khi úp điện thoại.
   - *Verify:* Unit Test giả lập stream cảm biến úp máy kích hoạt điều hướng khóa về `/`.
4. **Dynamic App Icon (Đổi Biểu Tượng Ứng Dụng)**
   - Cấu hình `activity-alias` trên Android và Alternate Icons trên iOS qua `IconSwitcherService`, kết nối công tắc trong `SettingsScreen`.
   - *Verify:* Kiểm tra cấu hình manifest/Info.plist và gọi service chuyển đổi icon không lỗi.

#### Tiêu Chí Nghiệm Thu Đợt 2
- [ ] `flutter analyze` và `flutter test` (cả Đợt 1 + Đợt 2) đạt 100%.
- [ ] Xác nhận vẫn giữ **0 quyền `INTERNET`** (Loopback `127.0.0.1` không cần quyền mạng ngoài).
- [ ] Kiểm tra P0 (`<= 50` dòng/hàm, `<= 1000` dòng/file, `*_styles.dart`) trên toàn bộ mã nguồn mới.
