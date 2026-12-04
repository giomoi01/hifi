# Kinh Nghiệm & Các Lỗi Đã Fix (Flutter / Android / Windows)

> Tài liệu lưu lại toàn bộ các lỗi thực tế đã gặp và cách xử lý triệt để trong quá trình xây dựng `com.vn.hifi`, dùng làm checklist cho các dự án Flutter tiếp theo để không phải sửa lặp lại.

---

## 1. Lỗi Kotlin Daemon khác ổ đĩa trên Windows (`this and base files have different roots`)
- **Triệu chứng:** Khi chạy `flutter build apk` / `flutter run`, task `:compileDebugKotlin` báo:
  `java.lang.IllegalArgumentException: this and base files have different roots: C:\Users\...\Pub\Cache\... and D:\...\android`
- **Nguyên nhân:** Mã nguồn dự án nằm ở ổ `D:\` nhưng Flutter Pub Cache nằm ở ổ `C:\`, khiến Kotlin incremental compiler lỗi khi tính đường dẫn tương đối.
- **Cách fix chuẩn (làm ngay khi khởi tạo dự án):**
  1. Thêm vào cuối file `android/gradle.properties`:
     ```properties
     kotlin.incremental=false
     ```
  2. Nếu trước đó đã build lỗi, chạy dừng daemon cũ:
     ```powershell
     cd android
     .\gradlew --stop
     ```

---

## 2. Lỗi `flutter test` (`WebSocketException: HTTP status code: 403`) & `flutter pub` TLS Error
- **Triệu chứng:**
  - `flutter test` không load được suite, báo `WebSocketException: Connection to 'http://127.0.0.1:...' was not upgraded to websocket, HTTP status code: 403`.
  - Hoặc `flutter pub add` / `flutter pub get` báo `Got TLS error trying to find package ... at https://pub.dev`.
- **Nguyên nhân:** Biến môi trường `HTTP_PROXY` / `HTTPS_PROXY` trên máy đang trỏ qua proxy cục bộ nhưng `NO_PROXY` bị rỗng, chặn cả kết nối loopback `127.0.0.1` của `flutter_tester`.
- **Cách fix:** Xóa proxy tạm thời trong phiên PowerShell và đặt `NO_PROXY`:
  ```powershell
  $env:NO_PROXY='127.0.0.1,localhost'
  $env:HTTP_PROXY=''
  $env:HTTPS_PROXY=''
  flutter test
  ```

---

## 3. Lỗi Splash Screen Android 12+ (API 31+) hiện icon nhỏ hoặc bị cắt 4 góc
- **Triệu chứng:**
  1. Đã sửa `launch_background.xml` và `splash_logo.png` nhưng khi mở app trên Android 12+ icon vẫn nhỏ như cũ.
  2. Khi phóng to logo sát mép ảnh, 4 góc của icon/khiên bị cắt mất.
- **Nguyên nhân:**
  - Android 12+ **bỏ qua `launch_background.xml`** ở màn hình Splash hệ thống và tự dùng `ic_launcher` thu nhỏ.
  - Ngoài ra, `windowSplashScreenAnimatedIcon` trên Android 12+ áp **mặt nạ hình tròn (~66% đường kính)** lên tâm ảnh.
- **Cách fix chuẩn:**
  1. Tạo đủ `android/app/src/main/res/values-v31/styles.xml` và `values-night-v31/styles.xml`:
     ```xml
     <item name="android:windowSplashScreenBackground">@android:color/white</item>
     <item name="android:windowSplashScreenAnimatedIcon">@drawable/splash_logo</item>
     <item name="android:windowSplashScreenIconBackgroundColor">@android:color/white</item>
     ```
  2. Khi xuất `drawable-nodpi/splash_logo.png` (VD: `768×768` RGB không alpha), **chỉ đặt phần logo nằm gọn trong ~60–62% trung tâm** (chừa lề nền ~19% mỗi cạnh) để không bị cắt 4 góc.
  3. Đồng bộ `values-night/styles.xml` về nền `@android:color/white` nếu app chạy Light Mode, tránh chớp đen khi máy bật Dark Mode hệ thống.

---

## 4. Lỗi Widget Test `pumpAndSettle timed out` & `SnackBar` che nút ở đáy
- **Triệu chứng:** Widget test dùng `pumpAndSettle()` bị timeout hoặc tap nút ở đáy màn hình không ăn.
- **Nguyên nhân:**
  - `Isolate.run` và `File` I/O thật không chạy trong `FakeAsync` của `testWidgets`.
  - `SnackBar` vừa hiện ở đáy màn hình sẽ che mất nút nằm ở Bottom Bar.
- **Cách fix:**
  - Trong fake repository phục vụ widget test, ưu tiên thao tác đồng bộ (`writeAsBytesSync` / `existsSync`) hoặc bọc chờ I/O trong `await tester.runAsync(...)`.
  - Gọi `ScaffoldMessenger.of(context).removeCurrentSnackBar(); await tester.pump();` trước khi test bấm nút ở đáy màn hình.

---

## 5. Lưu ý `file_picker` v13+ & Cam kết Offline 100%
- **`file_picker` (^13.4.1):** Dùng `FilePicker.pickFiles(...)` và `(await FilePicker.pickDirectory())?.toFilePath()` (thay cho `FilePicker.platform.*`).
- **Giữ 0 quyền `INTERNET` trên bản Release:**
  - Trong `android/app/src/main/AndroidManifest.xml`, luôn thêm `xmlns:tools="http://schemas.android.com/tools"` và `<uses-permission android:name="android.permission.INTERNET" tools:node="remove" />` + `android:allowBackup="false"`.
  - Không dùng `google_fonts` (vì tải font runtime qua mạng), hãy nhúng font local trong `assets/fonts/`.
  - *(Lưu ý: bản `debug` luôn có `INTERNET` từ `src/debug/AndroidManifest.xml` để Flutter Hot Reload, chỉ bản `release` mới bỏ sạch 100%).*
