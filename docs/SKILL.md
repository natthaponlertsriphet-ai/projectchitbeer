---
name: chitholding-attendance-system
description: >-
  Complete architectural blueprint, thinking process, step-by-step build workflow,
  and full tooling/dependency specification for the Chit Holding Employee Attendance
  & Corporate Wi-Fi Verification System (Web PWA + Node.js API + Flutter Android/iOS).
  Use this skill to understand, rebuild, extend, deploy, or troubleshoot every layer
  of the system from scratch.
---

# CHIT HOLDING — Employee Attendance & Corporate Wi-Fi Verification System (`SKILL.md`)

เอกสารฉบับนี้รวบรวม **ขั้นตอนการคิด (Architectural Thinking)**, **ขั้นตอนการทำตั้งแต่เริ่มต้นจนพร้อมใช้งานจริง (End-to-End Implementation Workflow)** และ **เครื่องมือ ซอฟต์แวร์ ไลบรารี และ Dependencies ทั้งหมดที่จำเป็นต่อระบบ** สำหรับระบบบริหารจัดการเวลาเข้า–ออกงานของพนักงาน **Chit Holding** ทั้งฝั่งเว็บ (Web Application / PWA) และแอปพลิเคชันมือถือ (Android & iOS)

---

## 1. ภาพรวมระบบและขอบเขตการทำงาน (System Overview)

ระบบถูกออกแบบมาเพื่อใช้งานจริงในองค์กร **Chit Holding** โดยเน้นความปลอดภัยของสถานที่ลงเวลา (ต้องเชื่อมต่อ Wi-Fi ของบริษัทเท่านั้น) และแยกประสบการณ์ใช้งานตามบทบาทอย่างเด็ดขาด:

1. **หน้าเข้าสู่ระบบเต็มจอ (Standalone Full-Screen Login):**
   - แยกแท็บล็อกอิน **👤 พนักงาน (Employee)** และ **🛡️ ผู้ดูแลระบบ (Admin)**
   - แสดงสถานะการตรวจจับ Wi-Fi สด และลิงก์ไปยังหน้าติดตั้งแอปมือถือ (`/download`)
   - ไม่มีปุ่มสลับบทบาท (`Role Switcher`) — ต้องออกจากระบบ (`Logout`) และเข้าสู่ระบบใหม่เท่านั้น
2. **พอร์ทัลผู้ดูแลระบบ (Admin Portal):**
   - **Admin Dashboard:** KPI 5 การ์ด, เกจอัตราการเข้างานวันนี้, กราฟแนวโน้ม, สตรีมลงเวลาสด
   - **ปฏิทินลงเวลารายวัน (Daily Attendance Calendar):** ปฏิทินรายเดือนที่คลิกเลือกดูรายการเข้า–ออกของพนักงานแยกตามวันได้ พร้อมระยะเวลาทำงานแบบ `X ชม. Y นาที`
   - **จัดการข้อมูลพนักงาน (Employee Management):** เพิ่ม / แก้ไข / ลบ พนักงาน พร้อมกำหนด **ID และรหัสผ่าน** สำหรับล็อกอินของพนักงานแต่ละคน
   - **จัดการเครือข่าย Wi-Fi (Wi-Fi Network Management):** เพิ่ม / เปิด–ปิด / ลบ เครือข่าย Wi-Fi บริษัท (ปกป้องเครือข่ายหลัก `chitholebrewing` ไม่ให้ถูกลบ)
   - **รายงานการเข้างานสรุป (Summary Reports) & ส่งออก Excel:** สรุปจำนวนวันทำงาน มาสาย และเวลารวมเป็น **`X ชม. Y นาที`** พร้อมส่งออกไฟล์ `.csv` (UTF-8 BOM เปิดบน Microsoft Excel ได้ทันที)
   - **กำหนดเวลาทำงานและเกณฑ์มาสาย (Working Time Settings):** เวลาเริ่มงาน เลิกงาน นาทีอนุโลมสาย และวันทำงาน บันทึกถาวรลงฐานข้อมูล
   - **จัดการบัญชีผู้ใช้งานและสิทธิ์ (User Accounts & Permissions):** สร้าง แก้ไข เปลี่ยนสิทธิ์ (`admin`/`employee`) รีเซ็ตรหัสผ่าน และระงับบัญชี
3. **พอร์ทัลพนักงาน (Employee Portal):**
   - **ลงเวลาเข้า–ออกงาน (Check-in / Check-out Hero):** นาฬิกา GMT+7 สด, บังคับล็อก Wi-Fi บริษัท 100%, รองรับการ **ลงเวลาเข้า–ออกงานซ้ำ (Re-Check-in / Re-Check-out)** พร้อมกล่องยืนยันก่อนบันทึกทับและบันทึก Audit Log เผื่อพนักงานกดผิด
   - **ตารางเวลางานและประวัติส่วนตัว (Work Schedule & My Attendance Calendar):** แสดงกะทำงานรายสัปดาห์จาก `/api/settings` และประวัติ/ปฏิทินลงเวลาส่วนตัวแบบ `X ชม. Y นาที`
   - **โปรไฟล์ & ตรวจสอบเครือข่าย**
4. **ศูนย์ติดตั้งแอปมือถือแยกเฉพาะ (`/download` — Android & iOS):**
   - **Android:** ไฟล์ติดตั้ง Native Flutter `.apk` (`WORKTIME-v1.0.0.apk`)
   - **iOS (iPhone & iPad):** โปรไฟล์ติดตั้งหน้าจอโฮม `.mobileconfig` (`WORKTIME-iOS-App.mobileconfig`), รองรับ Safari Add to Home Screen (PWA) และชุดโปรเจกต์ Xcode (`WORKTIME-iOS-Xcode.zip` + `codemagic.yaml`) สำหรับคอมไพล์ `.ipa` บน macOS/Cloud

---

## 2. ขั้นตอนการคิดและหลักการออกแบบสถาปัตยกรรม (Thinking & Design Decisions)

### 2.1 การออกแบบความปลอดภัยเครือข่าย Wi-Fi แบบ Fail-Closed (Zero Simulator Policy)
- **ปัญหาพื้นฐาน:** เว็บเบราว์เซอร์ (Chrome/Safari) ไม่สามารถอ่านชื่อ Wi-Fi (SSID) โดยตรงด้วย JavaScript เนื่องจากข้อจำกัด Sandbox
- **แนวคิดการแก้ปัญหา (Hybrid Perimeter Verification):**
  1. **ฝั่งเครื่องเซิร์ฟเวอร์ (Web / Localhost):** Node.js Backend (`server.mjs`) อ่าน Network Adapter (`os.networkInterfaces()`) และคำสั่งระบบ Wi-Fi เพื่อตรวจ SSID, BSSID (`AA:BB:CC:DD:EE:FF`), และ IP Subnet (`192.168.x.0/24`) ที่ตั้งค่าไว้ในระบบแบบเรียลไทม์
  2. **ฝั่งมือถือ Native (Android / iOS):** แอป Flutter ใช้ `network_info_plus` + `permission_handler` (สิทธิ์ Location) อ่าน SSID และ IP จากตัวเครื่องมือถือโดยตรง ไม่รอเรียก `127.0.0.1`
  3. **การตรวจสอบฝั่งเซิร์ฟเวอร์ (Server-Side Enforcement):** ทุกคำขอ `POST /api/attendance/checkin` และ `/checkout` จะถูกตรวจสอบซ้ำบน Server ผ่าน `isRequestFromOfficeLan()` (ตรวจทั้ง IP Subnet / Public IP ที่อนุญาตและชื่อ `wifi_ssid`) หากไม่ตรงจะคืน `HTTP 403 Forbidden` ทันที
  4. **Fail-Closed Default & Zero Simulator:** ค่าเริ่มต้นของ Frontend ต้องเป็น `isAuthorizedWifi: false` เสมอ (หากติดต่อ API ไม่ได้ให้บล็อกไว้ก่อน) และ **ห้ามมีโหมดจำลอง Wi-Fi (`toggleWifiSimulation`)** ในโค้ดใช้งานจริงทุกแพลตฟอร์ม

### 2.2 การแยกสิทธิ์แบบ Login-Only RBAC
- แยกโครงสร้าง UI ออกเป็น 2 โลกชัดเจน:
  - เมื่อยังไม่มี Session (`localStorage: worktime_auth_session`) ให้ใส่คลาส `body.auth-locked` ซ่อน Header และ Sidebar แสดงหน้า `#view-login` เต็มจอ
  - ลบปุ่มสลับ Role (`Admin | Employee`) ออกทั้งเว็บและมือถือ
  - ป้องกันระดับโค้ดใน `switchView()` ด้วย `ADMIN_ONLY_VIEWS` และกรองคำสั่งใน Command Palette (`Ctrl+K`) ตามสิทธิ์ผู้ใช้
  - ตัดเมนู "จัดการข้อมูลแผนก (Department Management)" ออกจาก UI เพื่อให้ระบบกระชับตรงกับการใช้งานจริงของ Chit Holding

### 2.3 ความแม่นยำของเวลาประเทศไทย (GMT+7) และป้องกันนาฬิกาเครื่องเพี้ยน
- **ปัญหาที่พบจริง:**
  1. `new Date().toISOString().split('T')[0]` ใน JavaScript คืนค่าเป็น **UTC** ทำให้ช่วง `00:00–06:59 น.` เวลาไทย วันที่ผิดไปเป็นเมื่อวาน
  2. เครื่อง Windows ที่ไม่ได้ซิงก์ `w32tm` นาฬิกา CMOS อาจคลาดเคลื่อนเป็นวัน
- **วิธีแก้:**
  - ตั้ง `TZ=Asia/Bangkok` ใน `.env` และ `process.env.TZ = 'Asia/Bangkok'` ใน `server.mjs`
  - จัดรูปแบบวันที่และเวลาผ่าน `Intl.DateTimeFormat('en-GB', { timeZone: 'Asia/Bangkok', ... })` ทั้ง Backend และ Frontend
  - เพิ่ม `syncInternetClockOffset()` ใน `server.mjs` ดึง HTTP `Date` Header จากอินเทอร์เน็ตทุก 15 นาทีมาคำนวณ Offset (`getTrueNow()`) และเปิด `GET /api/time` ให้หน้าเว็บซิงก์เวลาตรงกับเซิร์ฟเวอร์

### 2.4 การรองรับลงเวลาซ้ำอย่างปลอดภัย (Audited Re-Check-in / Re-Check-out)
- พนักงานอาจกดผิดปุ่มหรือเผลอกดโดน จึงไม่ล็อกตายหลังลงเวลาครั้งแรก
- ก่อนลงเวลาซ้ำทุกครั้ง ต้องผ่าน **2 ด่าน**: (1) ตรวจ Wi-Fi จริงผ่าน และ (2) กดยืนยันกล่องเตือนที่ระบุเวลาเดิมที่เคยบันทึกไว้
- บันทึก Audit Trail ทุกครั้งลง `database/attendance_logs.json` โดยระบุ `action: 're_check_in'` หรือ `'re_check_out'` พร้อม `previousTime` และ `time` ใหม่ เพื่อให้ Admin ตรวจสอบย้อนหลังได้
- คำนวณเวลาทำงานเป็นหน่วยนาทีเต็ม (`workMinutes`) แล้วแปลงเป็นข้อความที่คนไทยอ่านง่าย: **`X ชม. Y นาที`**

### 2.5 แนวคิด UX/UI & การถอดอัตลักษณ์แบรนด์ Chit Holding
- ตรวจสอบและดึงไฟล์โลโก้จริงจาก `https://chitholding.com/en/` (`logo-black.svg`, `logo-white.svg`, `apple-touch-icon.png`) เก็บไว้ใน `assets/`
- ลบคำว่า `WORKTIME` ออกจากตำแหน่งแบรนด์บนหน้าจอ ใช้โลโก้ **Chit Holding** เป็นจุดศูนย์กลาง คู่กับฟอนต์ **`Prompt`** + `Inter` + `IBM Plex Sans Thai` และสีทอง **Chit Holding Craft Gold (`#FBBF24` / `#CA8A04`)**
- ใช้มาตรฐานระดับ Linear/Stripe/Vercel:
  - ย้ายฟอนต์จาก CSS `@import` ไป `<link rel="preconnect">` ใน `<head>` ลด Render-Blocking
  - ใช้ `font-variant-numeric: tabular-nums` กับนาฬิกา, KPI, และตาราง เพื่อไม่ให้ตัวเลขกระโดด
  - ปรับ `--text-muted` ให้ผ่าน WCAG AA (`>= 4.5:1`) และแก้ Dark Mode Contrast ของป้าย Avatar ด้วย `--text-inverse`
  - Service Worker (`sw.js`) ใช้กลยุทธ์ **Network-First** พร้อม Cache Versioning (`worktime-cache-v10-repunch`) และ `Cache-Control: no-store` บน Server เพื่อไม่ให้หน้าเว็บค้างแคชเก่า

### 2.6 กลยุทธ์แพ็กแอปมือถือ Android & iOS บนเครื่อง Windows
- **Android:** คอมไพล์เป็น Release `.apk` โดยตรงด้วย Flutter + Android Studio JBR (Java 17) + Android SDK 36
- **iOS:** เนื่องจาก Windows ไม่มี Xcode สำหรับคอมไพล์ `.ipa` โดยตรง จึงจัดทำครบทั้ง 3 ทางเลือก:
  1. **Apple Web Clip Profile (`.mobileconfig`)** ฝังไอคอน PNG + `FullScreen: true` สำหรับติดตั้งลงหน้าจอโฮม iPhone/iPad ทันที (MIME `application/x-apple-aspen-config`)
  2. **Safari PWA (`manifest.webmanifest` + `apple-touch-icon`)** สำหรับกด Share -> Add to Home Screen
  3. **Xcode Project (`worktime_mobile/ios/`)** ตั้งค่า `Bundle ID: com.worktime.mobile`, `Info.plist`, `Runner.entitlements` (`com.apple.developer.networking.wifi-info`) + `codemagic.yaml` สำหรับ Build `.ipa` บน Mac หรือ Cloud CI

---

## 3. ขั้นตอนการทำแบบละเอียด (Step-by-Step Implementation Workflow)

### Phase 1: เตรียมสภาพแวดล้อมและฐานข้อมูล
1. ตั้งค่า Environment ใน `.env` (`PORT=3000`, `TZ=Asia/Bangkok`, `PRIMARY_WIFI_SSID="YOUR_WIFI_SSID"`, `PRIMARY_WIFI_IP="192.168.x.100"`).
2. เตรียมโครงสร้างจัดเก็บข้อมูลแบบ Zero-Dependency JSON Persistence ใน `database/` (ทำงานทันทีเมื่อรัน `node server.mjs`):
   - `database/employees.json` — รายชื่อพนักงาน + รหัสผ่านล็อกอิน
   - `database/users.json` — บัญชีผู้ใช้งานและสิทธิ์ (ตั้งรหัสผ่าน Admin ผ่าน `ADMIN_DEFAULT_PASSWORD` ใน `.env`)
   - `database/wifi_networks.json` — รายการ Wi-Fi บริษัท (Seed `chitholebrewing` เป็น Primary)
   - `database/settings.json` — กะทำงาน (`09:00–18:00`), นาทีอนุโลมสาย (`15`), วันทำงาน (`Mon–Fri`)
   - `database/attendance.json` — บันทึกการลงเวลาเข้า–ออกรายวันพร้อม `workMinutes` และ `workDurationText`
   - `database/attendance_logs.json` — Audit Trail การลงเวลาและลงเวลาซ้ำ
3. เตรียมโครงสร้าง NoSQL / Enterprise Database พร้อมขยายระบบในอนาคต:
   - `prisma/schema.prisma` (`provider = "mongodb"`, BSON ObjectID) + `lib/prisma.js` + `prisma/seed.mjs`
   - `database/mongodb_schema.json` (BSON Validator)
   - `lib/firebase.js` (Firebase Firestore collections adapter)
   - `database/schema.sql` & `api/*.php` (ทางเลือกฝั่ง MySQL/PHP)

### Phase 2: พัฒนา Backend Server (`server.mjs`)
1. สร้าง HTTP Server แบบ Dual-Stack (`server.listen(PORT)` รองรับทั้ง IPv4 และ IPv6 `::1`) พร้อม Header CORS และ `Cache-Control: no-store`.
2. พัฒนา 20 REST API Endpoints & Routes:

| Method | Endpoint | หน้าที่การทำงาน |
| :--- | :--- | :--- |
| `POST` | `/api/auth/login` | ตรวจสอบล็อกอิน Admin (`users.json`) และ Employee (`employees.json`) พร้อมเช็คสถานะ `suspended` |
| `GET` | `/api/time` | คืนค่าวัน–เวลาประเทศไทย GMT+7 ที่ซิงก์กับอินเทอร์เน็ตแล้ว |
| `GET` | `/api/network/detect` | ตรวจจับ SSID/BSSID/IP จริงจาก OS (`netsh wlan` + Network Adapter) |
| `GET` / `POST` | `/api/wifi/networks` | อ่านและบันทึกรายการ Wi-Fi บริษัทที่อนุญาต |
| `GET` / `POST` / `PUT` | `/api/settings` | อ่านและบันทึกเวลาเริ่มงาน–เลิกงาน, เกณฑ์มาสาย, วันทำงาน |
| `GET` / `POST` | `/api/employees` | อ่านและเพิ่มพนักงานใหม่ (รองรับตั้งรหัสผ่านล็อกอิน) |
| `PUT` / `DELETE` | `/api/employees/:id` | แก้ไขและลบพนักงานตาม ID |
| `GET` / `POST` | `/api/users` | อ่านและเพิ่มบัญชีผู้ใช้พร้อมสิทธิ์ (`admin` / `employee`) |
| `PUT` / `DELETE` | `/api/users/:id` | แก้ไขสิทธิ์/รหัสผ่าน/สถานะ และลบบัญชี (ป้องกันลบบัญชี `admin` หลัก) |
| `GET` | `/api/attendance` | ดึงประวัติลงเวลารองรับตัวกรอง `?date=YYYY-MM-DD`, `?month=YYYY-MM`, `?empCode=...` |
| `POST` | `/api/attendance/checkin` | ลงเวลาเข้างาน / ลงซ้ำ (`re_check_in`) พร้อมตรวจ Wi-Fi และคำนวณสายจาก `settings.json` |
| `POST` | `/api/attendance/checkout` | ลงเวลาออกงาน / ลงซ้ำ (`re_check_out`) คำนวณ `workMinutes` และ `X ชม. Y นาที` |
| `GET` | `/api/attendance/logs` | ดึงประวัติ Audit Trail ทั้งหมด |
| `GET` | `/api/reports/summary` | สรุปรายงานรายเดือนแยกตามพนักงาน คิดเวลารวมเป็น `X ชม. Y นาที` |
| `GET` | `/` และ `/download` | เสิร์ฟหน้าเว็บหลัก (`index.html`), ศูนย์โหลดแอป (`download.html`) และไฟล์ `.apk` / `.mobileconfig` / `.zip` |

### Phase 3: พัฒนา Web Frontend & PWA (`index.html`, `css/worktime.css`, `js/app.js`, `sw.js`)
1. ดึงโลโก้และไอคอนจาก `https://chitholding.com/en/` มาเก็บใน `assets/`.
2. วางโครง HTML Semantic (`<header>`, `<aside>`, `<main>`) ครบ 13 Views (`#view-admin-dashboard`, `#view-employee-dashboard`, `#view-checkin`, `#view-employees`, `#view-attendance-records`, `#view-attendance-history`, `#view-reports`, `#view-export-excel`, `#view-wifi-networks`, `#view-working-settings`, `#view-user-accounts`, `#view-profile`, `#view-login`).
3. สร้างระบบ Theme Light/Dark ใน `css/worktime.css` พร้อมสี Chit Holding Craft Gold, ปฏิทินรายเดือน, สไตล์หน้า Login เต็มจอ และ Responsive Media Queries (`1024px`, `768px`, `480px`).
4. เขียน Logic ใน `js/app.js`:
   - `syncServerClock()` + `startClock()` (GMT+7)
   - `refreshLiveNetwork()` + Polling ทุก 3.5 วินาที
   - `applyAuthLayout()` + `applyRoleUI()` + `logout()` + RBAC Guard ใน `switchView()` และ Command Palette (`Ctrl+K`)
   - ปฏิทินลงเวลารายวัน (Admin Calendar & Employee History Calendar)
   - ปุ่มลงเวลาหลัก + ปุ่ม `#btn-re-checkin` / `#btn-re-checkout` พร้อม Confirmation Dialog
   - ตัวส่งออก Excel (`.csv` UTF-8 BOM) พร้อมคอลัมน์ชั่วโมง–นาที
5. ตั้งค่า `sw.js` (Network-First) และ `manifest.webmanifest`.

### Phase 4: พัฒนาแอปมือถือ Flutter (`worktime_mobile/`)
1. ตั้งค่า Clean Architecture + Riverpod State Management + GoRouter:
   - `lib/core/theme/` — `app_colors.dart` (Chit Holding Craft Gold + Nordic palette), `app_theme.dart`
   - `lib/models/` — `user_model.dart`, `network_model.dart`, `attendance_model.dart` (มี `formatWorkDuration` -> `X ชม. Y นาที`), `work_settings_model.dart`
   - `lib/services/` — `app_config_service.dart` (เก็บ Server URL & โปรไฟล์ใน `SharedPreferences`), `wifi_service.dart` (ตรวจ Native Wi-Fi บน Android/iOS และ API บน Web/Desktop), `attendance_api_service.dart`
   - `lib/providers/` — `auth_provider.dart`, `network_provider.dart`, `attendance_provider.dart` (รองรับ Re-Check-in/out & โหลดประวัติจริง), `settings_provider.dart`
   - `lib/presentation/screens/` — `home_screen.dart` (โลโก้ CHIT HOLDING, Wi-Fi สด, ปุ่ม Check-in/out & ลงซ้ำพร้อม Dialog ยืนยัน, การ์ดตารางเวลางาน), `history_screen.dart`, `dashboard_screen.dart`, `profile_screen.dart` (ตั้งค่า Server URL และเลือกพนักงาน), `main_navigation_screen.dart`
2. ตั้งค่าแพลตฟอร์ม Android (`com.worktime.mobile` ใน `build.gradle.kts`, `MainActivity.kt`, ลบ `package=` ออกจาก `AndroidManifest.xml`, เพิ่ม `ACCESS_FINE_LOCATION` & `usesCleartextTraffic="true"`).
3. ตั้งค่าแพลตฟอร์ม iOS (`com.worktime.mobile` ใน `project.pbxproj`, `Info.plist` Location permissions + ATS, และ `Runner.entitlements` สำหรับ `com.apple.developer.networking.wifi-info` ผูกกับ `CODE_SIGN_ENTITLEMENTS`).

### Phase 5: Build & แพ็กไฟล์ติดตั้ง Android / iOS
1. **Build Android Release APK:**
   ```powershell
   $env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
   $env:ANDROID_HOME = "$env:LOCALAPPDATA\Android\Sdk"
   cd worktime_mobile
   flutter build apk --release
   ```
   จะได้ไฟล์ `worktime_mobile/build/app/outputs/flutter-apk/app-release.apk` (~50.3 MB) จากนั้นคัดลอกไปไว้ที่ `downloads/WORKTIME-v1.0.0.apk`.
2. **สร้างไฟล์ติดตั้ง iOS:**
   - สร้าง `downloads/WORKTIME-iOS-App.mobileconfig` (Apple Web Clip Profile ชี้ไปที่ LAN IP ของ Server)
   - สร้าง `downloads/WORKTIME-iOS-Xcode.zip` (รวม `worktime_mobile/` + `codemagic.yaml`) สำหรับ Build `.ipa` บน Mac หรือ Codemagic
3. สร้างหน้าดาวน์โหลดแยก `download.html` ที่เสิร์ฟผ่าน `/download`.

### Phase 6: การตรวจสอบคุณภาพ (Quality Gates)
รันชุดตรวจสอบทุกครั้งหลังแก้ไขโค้ด:
```powershell
node --check server.mjs
node --check js/app.js
node lint.mjs          # ตรวจโครงสร้างไฟล์, HTML/A11y, Views, CSS Tokens, JS Security, SQL/PHP (48 checks)
node inspect.mjs       # รัน Headless Chrome ทดสอบ 1440px/768px/390px, Security Modal, Auth, 0 Console Errors (16 checks)
cd worktime_mobile
flutter analyze --no-pub
flutter test
```

---

## 4. เครื่องมือ ซอฟต์แวร์ ไลบรารี และ Dependencies ทั้งหมดที่จำเป็นต่อระบบ

### 4.1 Runtime, SDKs และเครื่องมือระบบ (System & Build Tools)
| เครื่องมือ | เวอร์ชันที่ใช้จริง / แนะนำ | บทบาทในระบบ |
| :--- | :--- | :--- |
| **Node.js** | `v18.18.0` (หรือ LTS `>= 18`) | รัน `server.mjs`, `lint.mjs`, `inspect.mjs`, `prisma/seed.mjs` |
| **npm** | `9.8.1+` | จัดการแพ็กเกจ Node.js และรัน Scripts |
| **Flutter SDK** | `3.50.1` (Channel `stable`) | พัฒนา ทดสอบ และคอมไพล์แอปมือถือ Android / iOS / Web |
| **Dart SDK** | `3.14.0` (Constraint `>=3.0.0 <4.0.0`) | ภาษาหลักของแอป `worktime_mobile` |
| **Java JDK (Android Studio JBR)** | **OpenJDK `17.0.6`** (`C:\Program Files\Android\Android Studio\jbr`) | จำเป็นสำหรับ Gradle 9.5 & Android Gradle Plugin 9.3.1 (Java 11 ไม่พอ) |
| **Android SDK** | Platform `android-34`, `35`, `36` + Build-Tools `36.0.0` | คอมไพล์ Android Release APK |
| **Android NDK & CMake** | NDK `28.2.13676358`, CMake `3.22.1` | คอมไพล์ Native Libraries ของปลั๊กอิน Flutter |
| **Gradle Wrapper** | `gradle-9.5.0-all` / AGP `9.3.1` / Kotlin `2.4.20` | Build system ของโปรเจกต์ Android |
| **Google Chrome** | Desktop Chrome (CDP `--remote-debugging-pipe`) | รัน Headless QA (`inspect.mjs`) และรัน Flutter Web (`flutter run -d chrome`) |
| **Windows WLAN CLI (`netsh`)** | Built-in Windows 10/11 (`netsh wlan show interfaces`) | อ่านชื่อ Wi-Fi (SSID) และ BSSID จริงของเครื่อง Server |
| **PowerShell 5.1+ / .NET** | Windows Built-in (`System.Drawing`, `System.IO.Compression`) | สร้างไอคอน PNG, ไฟล์ `.mobileconfig`, และแพ็กไฟล์ `.zip` |
| **macOS + Xcode / Codemagic** | Xcode Latest + CocoaPods (ผ่าน `codemagic.yaml`) | จำเป็นเฉพาะขั้นตอนคอมไพล์ไฟล์ `.ipa` สำหรับ App Store / Ad-Hoc iOS |

### 4.2 Node.js & Database Dependencies (`package.json`)
- **Node.js Built-in Modules (Zero External Server Deps):** `node:http`, `node:https`, `node:fs`, `node:path`, `node:os`, `node:child_process`
- **Dependencies:**
  - `@prisma/client`: `^5.22.0` — Prisma ORM Client สำหรับเชื่อมต่อ MongoDB NoSQL
- **DevDependencies:**
  - `prisma`: `^5.22.0` — Prisma CLI (`generate`, `migrate`, `studio`) *(เลือก v5 LTS เพราะรองรับ Node 18.18)*
  - `prettier`: `^3.3.3` — จัดรูปแบบโค้ด
- **Optional Production Databases:**
  - **MongoDB** (Local `mongodb://localhost:27017/worktime_db` หรือ MongoDB Atlas) ผ่าน `prisma/schema.prisma`
  - **Firebase Firestore** ผ่านโครงสร้างใน `lib/firebase.js`
  - **PHP 8+ & MySQL/InnoDB** ผ่าน `database/schema.sql` และ `api/*.php`

### 4.3 Flutter Mobile Dependencies (`worktime_mobile/pubspec.yaml`)
| แพ็กเกจ | เวอร์ชัน | หน้าที่การทำงาน |
| :--- | :--- | :--- |
| `flutter_riverpod` | `^2.5.1` | State Management (Auth, Network, Attendance, Settings) |
| `go_router` | `^14.0.0` | จัดการเส้นทางหน้าจอ (Declarative Routing) |
| `dio` | `^5.4.3+1` | HTTP Client เชื่อมต่อ REST API ของ `server.mjs` |
| `network_info_plus` | `^5.0.3` | อ่าน Wi-Fi SSID และ IP Address ของมือถือแบบ Native |
| `connectivity_plus` | `^6.0.3` | ตรวจสอบสถานะการเชื่อมต่อเครือข่าย |
| `permission_handler` | `^11.3.1` | ขออนุญาตสิทธิ์ Location (`locationWhenInUse`) บน Android/iOS เพื่ออ่าน SSID |
| `shared_preferences` | `^2.2.3` | บันทึก Server URL และข้อมูลพนักงานที่เลือกไว้บนเครื่อง |
| `intl` | `^0.19.0` | จัดรูปแบบวันที่–เวลาภาษาไทย (`th`) |
| `google_fonts` | `^6.2.1` | ฟอนต์ Typography ในแอปมือถือ |
| `flutter_test` / `flutter_lints` | `sdk` / `^3.0.0` | Unit/Widget Testing และ Static Analysis |

### 4.4 Web Assets, Fonts & Standards
- **Web Fonts (Google Fonts via `<link rel="preconnect">`):** `Prompt`, `Inter`, `IBM Plex Sans Thai`
- **Brand Assets (`assets/`):**
  - `assets/chitholding-logo.svg` (Light theme)
  - `assets/chitholding-logo-white.svg` (Dark theme)
  - `assets/chitholding-icon.png` (Favicon / Apple Touch Icon)
- **Web Platform APIs:** Service Worker (`sw.js`), Web App Manifest (`manifest.webmanifest`), `localStorage`, `Intl.DateTimeFormat`, `Blob` CSV/Excel Download

---

## 5. โครงสร้างโปรเจกต์ทั้งหมด (Project File Map)

```text
projectchitbeer/
├── server.mjs                      # Node.js Dual-Stack HTTP Server + 20 REST APIs + Live Wi-Fi + GMT+7 Sync
├── index.html                      # Web App Shell (13 Views: Login, Admin Portal, Employee Portal)
├── download.html                   # หน้าศูนย์ติดตั้งแอปมือถือแยกเฉพาะ (Android APK & iOS)
├── css/worktime.css                # Chit Holding Design System (Nordic Light/Dark + Craft Gold + Responsive)
├── js/app.js                       # Client App Logic (Auth, RBAC, Calendar, Re-Punch, Reports, Excel, Ctrl+K)
├── sw.js                           # PWA Service Worker (Network-First, v10)
├── manifest.webmanifest            # PWA Manifest
├── .env / .env.example             # Environment Config (PORT, TZ=Asia/Bangkok, Wi-Fi, DB)
├── package.json                    # Node Scripts & Prisma Dependencies
├── lint.mjs                        # Static Quality Gate Linter (48 Assertions)
├── inspect.mjs                     # Headless Chrome Responsive & Security Inspector (16 Assertions)
├── codemagic.yaml                  # Cloud macOS CI Workflow สำหรับ Build iOS .ipa
├── assets/                         # โลโก้ Chit Holding (SVG Light/Dark) และไอคอน PNG
├── database/                       # ฐานข้อมูล JSON ใช้งานจริง + schema.sql + mongodb_schema.json
│   ├── employees.json
│   ├── users.json
│   ├── wifi_networks.json
│   ├── settings.json
│   ├── attendance.json
│   └── attendance_logs.json
├── downloads/                      # ไฟล์ติดตั้งพร้อมดาวน์โหลดผ่าน /downloads/*
│   ├── WORKTIME-v1.0.0.apk
│   ├── WORKTIME-iOS-App.mobileconfig
│   └── WORKTIME-iOS-Xcode.zip
├── prisma/                         # Prisma MongoDB Schema (schema.prisma) & Seeder (seed.mjs)
├── lib/                            # Prisma Singleton (prisma.js) & Firebase Adapter (firebase.js)
├── api/                            # PHP Legacy/Optional Endpoints (config.php, attendance.php, export_excel.php)
├── docs/                           # OpenAPI Spec (openapi.yaml) & Architecture Decision Records (adr/)
└── worktime_mobile/                # แอปมือถือ Flutter (Android & iOS)
    ├── pubspec.yaml
    ├── lib/                        # Clean Architecture (core, models, services, providers, routes, presentation)
    ├── android/                    # Android Config (com.worktime.mobile, Gradle 9.5, Permissions)
    ├── ios/                        # iOS Xcode Project (com.worktime.mobile, Info.plist, Runner.entitlements)
    └── test/widget_test.dart       # Flutter Widget Tests
```

---

## 6. คู่มือการรันใช้งานประจำวัน (Operations Cheatsheet)

```powershell
# 1. ติดตั้ง Dependencies (ครั้งแรกหรือเมื่อย้ายเครื่อง)
npm install
cd worktime_mobile; flutter pub get; cd ..

# 2. รันระบบหลัก (Web Portal + REST API + Download Center)
node server.mjs
# -> หน้าเว็บ: http://localhost:3000  (หรือ http://<IP-เครื่อง-Server>:3000)
# -> หน้าโหลดแอปมือถือ: http://<IP-เครื่อง-Server>:3000/download

# 3. รันแอป Flutter บน Chrome (โหมดพัฒนา)
cd worktime_mobile; flutter run -d chrome --web-port 8080

# 4. รันชุดตรวจสอบคุณภาพทั้งหมด
node --check server.mjs; node --check js/app.js; node lint.mjs; node inspect.mjs
cd worktime_mobile; flutter analyze --no-pub; flutter test
```

**บัญชีเริ่มต้นของระบบ:**
- **Admin:** `admin` / `admin1234` (เปลี่ยนผ่าน `ADMIN_PASSWORD` ใน Environment หรือหน้าจัดการบัญชีผู้ใช้)
- **Employee:** ใช้ **รหัสพนักงาน** (หรืออีเมล) และ **รหัสผ่าน** ที่ Admin ตั้งไว้ตอนเพิ่มพนักงาน (หากไม่ตั้ง รหัสผ่านเริ่มต้นคือรหัสพนักงาน)

---

## 7. บทเรียนและปัญหาจริงที่แก้ไขแล้ว (Troubleshooting & Pitfalls)

1. **`ECONNREFUSED ::1:3000` ทำให้ Wi-Fi Lock หลุด:** อย่าใช้ `server.listen(PORT, '0.0.0.0')` อย่างเดียวบน Windows เพราะ Chrome เรียก `localhost` ผ่าน IPv6 `::1` — ต้องใช้ `server.listen(PORT)` (Dual-Stack) และตั้งค่าเริ่มต้น `isAuthorizedWifi: false` เสมอ
2. **หน้าเว็บไม่อัปเดตหลังแก้โค้ด:** Service Worker แบบ Cache-First จะดึงไฟล์เก่ามาแสดงตลอด — ต้องใช้ **Network-First** ใน `sw.js`, Bump ชื่อ Cache + `?v=N` ทุกครั้งที่ปล่อยเวอร์ชัน และส่ง `Cache-Control: no-store` จาก `server.mjs`
3. **วันที่ผิดวันช่วง 00:00–06:59 น. และนาฬิกาเครื่องไม่ตรง:** ห้ามใช้ `toISOString().split('T')[0]` (UTC) ให้ใช้ `Intl.DateTimeFormat(..., { timeZone: 'Asia/Bangkok' })` และซิงก์ Offset เวลาจากอินเทอร์เน็ต
4. **เพิ่มพนักงานแล้วลบไม่ได้ทันที:** Frontend ต้องรับ `id` ที่ Backend คืนมาจาก `POST /api/employees` แทนการใช้ `Date.now()` คนละครั้ง
5. **Android Build พังเพราะ Java 11 / `package=` ซ้ำซ้อน:** ต้องชี้ `JAVA_HOME` ไปที่ OpenJDK 17 (`Android Studio\jbr`) และลบ `package="..."` ออกจาก `AndroidManifest.xml` (ใช้ `namespace` ใน `build.gradle.kts` แทน)
6. **Prisma 7/8 ไม่รองรับ Node 18:** ต้องปักหมุด `prisma@^5.22.0` และ `@prisma/client@^5.22.0` เมื่อรันบน Node.js 18.x
7. **Widget Test (`pumpAndSettle`) ค้างเพราะ `Dio`:** ใน `widget_test.dart` ต้อง Override ทั้ง `wifiServiceProvider` และ `attendanceApiProvider` ด้วย Mock Service
