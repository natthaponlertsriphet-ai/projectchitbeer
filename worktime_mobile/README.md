# WORKTIME Mobile — Flutter Cross-Platform Application (Android & iOS)

แอปพลิเคชันมือถือสำหรับลงเวลาเข้า–ออกงานพนักงาน พร้อมระบบตรวจสอบความปลอดภัยผ่านเครือข่าย Wi-Fi ของบริษัทแบบ Real-time พัฒนาด้วย **Flutter 3+** และ **Riverpod** ตามสถาปัตยกรรม Clean Architecture

---

## 📱 คุณสมบัติเด่น (Features)
1. **ระบบลงเวลาเข้า–ออกงาน (Check-in / Check-out Hero):**
   - นาฬิกาบอกเวลามาตรฐาน Real-time
   - ปุ่ม Check-in และ Check-out พร้อมการตรวจจับเงื่อนไขเวลาเข้างาน (อนุโลมถึง 09:15 น., หลังจากนั้นถือว่าสาย)
2. **ระบบตรวจสอบ Wi-Fi บริษัท (Wi-Fi Security Verification):**
   - ตรวจสอบ SSID และ IP Subnet ของอุปกรณ์จริงแบบ Native (Android & iOS) และ Live API
   - ปฏิเสธการลงเวลาเมื่อเชื่อมต่อเครือข่ายภายนอกทุกกรณี
3. **ประวัติการลงเวลา (Attendance History):**
   - แสดงรายการลงเวลาย้อนหลัง พร้อมแถบสถานะ (ปกติ, มาสาย, ลางาน, ขาดงาน)
4. **แดชบอร์ดผู้ดูแลระบบ (Admin Dashboard):**
   - สรุป KPI การเข้างาน, อัตรา Attendance Rate และสถิติแยกตามแผนก
5. **โปรไฟล์และการตั้งค่า (Profile & Settings):**
   - ดูข้อมูลพนักงาน แผนก ตำแหน่ง และรายการเครือข่าย Wi-Fi ที่ได้รับอนุญาต
   - ปุ่มสลับสิทธิ์การทดสอบ (Admin / Employee)

---

## 🏗️ โครงสร้างโปรเจกต์ (Project Structure)

```text
worktime_mobile/
├── pubspec.yaml               # รายการ Dependencies (Riverpod, GoRouter, Dio, etc.)
├── android/
│   └── app/src/main/
│       └── AndroidManifest.xml # กำหนด Permissions สำหรับ Wi-Fi & Location
├── ios/
│   └── Runner/
│       └── Info.plist         # กำหนด NSLocationWhenInUseUsageDescription
└── lib/
    ├── main.dart              # จุดเริ่มต้นแอปพลิเคชัน (ProviderScope)
    ├── core/
    │   └── theme/
    │       ├── app_colors.dart # ชุดสี Modern Nordic Minimalist
    │       └── app_theme.dart  # Material 3 Theme & Typography
    ├── models/
    │   ├── user_model.dart     # โมเดลข้อมูลพนักงาน
    │   ├── attendance_model.dart # โมเดลข้อมูลการลงเวลา
    │   └── network_model.dart  # โมเดลสถานะเครือข่าย Wi-Fi
    ├── services/
    │   ├── wifi_service.dart   # Service ตรวจสอบ Wi-Fi จริง (Native + Live API)
    │   └── attendance_api_service.dart # Service เชื่อมต่อ Backend API
    ├── providers/
    │   ├── auth_provider.dart  # State ผู้ใช้งานปัจจุบัน
    │   ├── network_provider.dart # State สถานะเครือข่าย Wi-Fi
    │   └── attendance_provider.dart # State จัดการลงเวลาและประวัติ
    ├── routes/
    │   └── app_router.dart     # ระบบ Routing ด้วย GoRouter
    └── presentation/
        └── screens/
            ├── main_navigation_screen.dart # Bottom Navigation Bar
            ├── home_screen.dart           # หน้าหลัก Check-in / Check-out Hero
            ├── history_screen.dart        # หน้าประวัติการลงเวลา
            ├── dashboard_screen.dart      # หน้า Admin KPI Dashboard
            └── profile_screen.dart        # หน้าข้อมูลพนักงานและการตั้งค่า
```

---

## 🚀 วิธีการรันและทดสอบแอปพลิเคชัน (How to Run)

### 1. ติดตั้ง Flutter SDK (หากยังไม่มีในเครื่อง)
- ดาวน์โหลด Flutter SDK จาก: [https://flutter.dev/docs/get-started/install](https://flutter.dev/docs/get-started/install)
- ตรวจสอบความพร้อมด้วยคำสั่ง:
  ```bash
  flutter doctor
  ```

### 2. รันแอปพลิเคชัน
เข้าไปที่โฟลเดอร์ `worktime_mobile` แล้วรัน:
```bash
cd worktime_mobile
flutter pub get
flutter run
```

### 3. การทดสอบบน Platform ต่างๆ
- **Android Emulator / อุปกรณ์จริง:**
  - เชื่อมต่อเครื่องแล้วรัน `flutter run -d android`
- **iOS Simulator / iPhone:**
  - รัน `flutter run -d ios` (บน macOS ที่มี Xcode)
- **Web Browser (สำหรับทดสอบ UI ทันที):**
  ```bash
  flutter run -d chrome
  ```
