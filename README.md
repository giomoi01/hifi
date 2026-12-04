# HiFi Vault (`com.vn.hifi`)

Ứng dụng két sắt bảo mật ngụy trang Máy tính bỏ túi bằng **Flutter** (Android & iOS), hỗ trợ mã hóa cục bộ **AES-256** (`AES-256-GCM` / `AES-256-CTR`), cơ sở dữ liệu **SQLCipher**, Kho giả (Decoy Vault), Chụp kẻ đột nhập (Intruder Selfie), Đổi biểu tượng ứng dụng và Sao lưu `.hifi`.

---

## 1. Yêu cầu môi trường

- **Flutter SDK** (Dart `^3.13.7`)
- **JDK 17** hoặc **JDK 18+** (cho Android Gradle Plugin `9.1.0`)
- **Android Studio / Android SDK** (khi build Android)
- **Xcode + CocoaPods** (khi build iOS trên macOS)

---

## 2. Hướng dẫn cài đặt & chạy cho thành viên mới

### Bước 1: Clone repository & tải thư viện
```bash
git clone https://github.com/giomoi01/hifi.git
cd hifi/frontend
flutter pub get
```

### Bước 2: Chạy bản Debug (không cần keystore Release)
```bash
flutter run
# Hoặc build APK debug:
flutter build apk --debug
```

### Bước 3: Kiểm tra chất lượng mã nguồn & chạy test
```bash
flutter analyze
flutter test
```

---

## 3. Hướng dẫn cấu hình Keystore & Build bản Release (`.aab` / `.apk`)

Repository **không** lưu khóa ký thật và `.env` vì lý do bảo mật. Để build bản Release:

1. Tại thư mục gốc repo (`hifi/`), tạo file `.env` từ file mẫu [`.env.example`](.env.example):
   ```bash
   cp .env.example .env
   ```
2. Đặt file keystore phát hành vào thư mục `certs/` ở gốc repo (ví dụ `certs/hifi-keystore.keystore`), hoặc tự tạo keystore thử nghiệm cục bộ:
   ```bash
   mkdir -p certs
   keytool -genkeypair -v -keystore certs/hifi-keystore.keystore -keyalg RSA -keysize 2048 -validity 10000 -alias hifi-release
   ```
3. Mở `.env` và điền đầy đủ thông tin khớp với keystore:
   ```env
   ANDROID_KEYSTORE_PATH=certs/hifi-keystore.keystore
   ANDROID_KEYSTORE_PASSWORD=<mat_khau_keystore>
   ANDROID_KEY_ALIAS=hifi-release
   ANDROID_KEY_PASSWORD=<mat_khau_key>
   ```
4. Build Android App Bundle (`.aab`) để tải lên Google Play:
   ```bash
   cd frontend
   flutter build appbundle --release
   ```
   File đầu ra nằm tại: `frontend/build/app/outputs/bundle/release/app-release.aab`.

> **Lưu ý Windows (nếu máy có ít RAM ~8 GB):** File `frontend/android/gradle.properties` đã cấu hình sẵn `-Xmx1536M` và `org.gradle.workers.max=2` để tránh lỗi tràn bộ nhớ Gradle daemon khi build Release.

---

## 4. Cấu trúc thư mục chính

- `frontend/lib/`: Mã nguồn Flutter (Clean/Feature-first architecture: `data/`, `domain/`, `ui/`).
- `frontend/test/`: Unit test & Widget test.
- `frontend/android/`, `frontend/ios/`: Cấu hình native Android (`MainActivity.kt`, `InAppUpdateHelper.kt`, `VideoThumbnailHelper.kt`) & iOS.
- `docs/`: Tài liệu kế hoạch (`PLAN.md`), trang giới thiệu (`index.html`), chính sách quyền riêng tư (`privacy-policy.html`).
- `.env.example`: Mẫu biến môi trường cho cấu hình ký Android Release.

> **Cảnh báo bảo mật:** Không bao giờ commit `.env`, `certs/`, `keystore/`, `*.jks`, `*.keystore` lên GitHub.
