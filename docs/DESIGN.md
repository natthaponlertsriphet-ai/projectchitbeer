# DESIGN.md — CHIT HOLDING • WORKTIME

> **Product:** CHIT HOLDING • WORKTIME (Employee Attendance & Corporate Wi-Fi Verification System)  
> **Platforms:** Responsive Web Application (PWA: Desktop, Tablet, Mobile) + Native Cross-Platform Mobile App (Flutter iOS / Android / Web)  
> **Languages:** Thai (Primary, `th`) & English (`en`)  
> **Theme Support:** Light Mode (Default) & Dark Mode (Synchronized across all pages & platforms)

---

## 1. Visual Direction & Design Philosophy

**Style:** **Modern Nordic Functionalist** inspired by **Linear, Stripe, and Vercel**.
- **Clarity over decoration:** Clean off-white canvases (`#F8F9FA`) and crisp white elevated cards (`#FFFFFF`) in Light Mode; deep charcoal-slate surfaces (`#090C10` / `#0F141C`) in Dark Mode.
- **Brand Authority:** High-contrast Charcoal (`#1E232A`) paired with signature **Chit Holding Gold** (`#FBBF24` / `#FBBF11`) used sparingly for brand accents, active admin highlights, and subtle focus cues—never garish or overly saturated.
- **Trust & Security First (Fail-Closed UX):** Corporate Wi-Fi verification status is always unmistakable at a glance using semantic Emerald Green (Verified) vs. Crimson Red (Blocked / Unauthorized).
- **Strict Role Separation:** Admin Portal and Employee Portal are completely separated in navigation and screen hierarchy to prevent cognitive overload and privilege confusion.

---

## 2. Color Palette & Design Tokens

### 2.1 Light Mode (`data-theme="light"`)

| Category | Token | Hex | Usage |
|---|---|---|---|
| **Surfaces** | `--bg-canvas` | `#F8F9FA` | Main page background |
| | `--bg-surface` | `#FFFFFF` | Cards, sidebar, top header, modals |
| | `--bg-subtle` | `#F1F5F9` | Segmented tabs, secondary pills, table headers |
| | `--bg-hover` | `#F8FAFC` | Row hover & interactive list items |
| **Typography** | `--text-primary` | `#1E232A` | Headings, primary data, active nav (WCAG AA) |
| | `--text-secondary` | `#475569` | Body text, descriptions, table cells |
| | `--text-muted` | `#64748B` | Captions, metadata, timestamps, placeholders |
| | `--text-inverse` | `#FFFFFF` | Text on dark primary buttons & avatars |
| **Borders** | `--border-subtle` | `#E2E8F0` | Card outlines, dividers, hairlines |
| | `--border-strong` | `#CBD5E1` | Form inputs, secondary buttons |
| | `--border-focus` | `#1E232A` | Active input focus ring |
| **Brand** | `--brand-primary` | `#1E232A` | Primary CTA buttons, brand charcoal |
| | `--brand-hover` | `#0F172A` | Primary CTA hover |
| | `--chit-gold` | `#FBBF24` | Brand gold accent bar, admin active indicator |
| | `--chit-gold-dark` | `#CA8A04` | Gold text / icon on light surfaces |
| | `--chit-gold-bg` | `#FEF9C3` | Gold badge background |
| | `--chit-gold-border` | `#FDE047` | Gold badge border |
| **Status: Normal / Verified** | `--status-normal` | `#10B981` | Verified Wi-Fi, On-time check-in |
| | `--status-normal-bg` | `#ECFDF5` | Normal badge / banner fill |
| | `--status-normal-text` | `#065F46` | Normal badge text |
| | `--status-normal-border` | `#A7F3D0` | Normal badge border |
| **Status: Late / Warning** | `--status-late` | `#F59E0B` | Late arrival (after grace period) |
| | `--status-late-bg` | `#FFFBEB` | Late badge fill |
| | `--status-late-text` | `#92400E` | Late badge text |
| | `--status-late-border` | `#FDE68A` | Late badge border |
| **Status: Absent / Blocked** | `--status-absent` | `#EF4444` | Absent, Unauthorized Wi-Fi, Destructive CTA |
| | `--status-absent-bg` | `#FEF2F2` | Blocked banner / error fill |
| | `--status-absent-text` | `#991B1B` | Blocked text |
| | `--status-absent-border` | `#FECACA` | Blocked border |
| **Status: Leave / Info** | `--status-leave` | `#3B82F6` | Leave / informational chips |
| | `--status-leave-bg` | `#EFF6FF` | Leave badge fill |
| | `--status-leave-text` | `#1E40AF` | Leave badge text |
| | `--status-leave-border` | `#BFDBFE` | Leave badge border |

### 2.2 Dark Mode (`data-theme="dark"`)

| Category | Token | Value | Usage |
|---|---|---|---|
| **Surfaces** | `--bg-canvas` | `#090C10` | Deep obsidian canvas |
| | `--bg-surface` | `#0F141C` | Cards, sidebar, header |
| | `--bg-subtle` | `#161D28` | Inputs, tab tracks, subtle containers |
| | `--bg-elevated` | `#1A2230` | Modals, command palette, popovers |
| **Typography** | `--text-primary` | `#F1F5F9` | Headings & primary copy |
| | `--text-secondary` | `#CBD5E1` | Secondary labels & body |
| | `--text-muted` | `#94A3B8` | Metadata & helper text |
| | `--text-inverse` | `#090C10` | Text on gold primary CTA |
| **Borders** | `--border-subtle` | `#1E293B` | Card hairlines & dividers |
| | `--border-strong` | `#334155` | Inputs & outlined buttons |
| **Brand** | `--brand-primary` | `#FBBF24` | Chit Gold becomes primary CTA in Dark Mode |
| | `--brand-hover` | `#F59E0B` | Hover state |
| | `--chit-gold-bg` | `rgba(251, 191, 36, 0.14)` | Subtle gold tint |
| **Status (Dark)** | Normal / Late / Absent / Leave | `12%` tinted fills (`#34D399` / `#FBBF24` / `#F87171` / `#60A5FA` text) | High-legibility dark-mode badges |

---

## 3. Typography & Hierarchy

### Font Families
- **Thai & UI Sans:** `'IBM Plex Sans Thai', 'Prompt', 'Inter', -apple-system, BlinkMacSystemFont, sans-serif`
- **Numeric & Technical Mono:** `'JetBrains Mono', ui-monospace, SFMono-Regular, Menlo, monospace`
- **Tabular Figures (`font-variant-numeric: tabular-nums`):** Mandatory for live server clocks, check-in/out timestamps, KPI counters, work duration totals, and IP/Subnet diagnostics so digits never jitter.

### Type Scale
- **Hero Clock (Check-in):** `48px–56px`, Weight `700`, `tabular-nums`, tight tracking `-0.02em`
- **Page Title (`h1`):** `22px–24px`, Weight `700`, Line Height `1.3`
- **Page Subtitle:** `13px–14px`, Weight `400`, `--text-muted`
- **Card / Section Title (`h2`):** `15px–16px`, Weight `600`
- **KPI Metric Value:** `28px–32px`, Weight `700`, `tabular-nums`
- **Body / Table Cell:** `13px–14px`, Weight `400–500`
- **Nav Group Header:** `10.5px–11px`, Weight `700`, uppercase/wide tracking `0.06em`, `--text-muted`
- **Status Pill / Badge:** `11px–12px`, Weight `600`

---

## 4. Layout, Spacing, Radii & Elevation

- **App Shell (Desktop ≥ 1024px):**
  - Sticky Top Header: `72px` height (`--header-height`), full width, 1px bottom border (`--border-subtle`).
  - Fixed Left Sidebar: `264px` width (`--sidebar-width`), scrollable nav groups + pinned live Wi-Fi status widget at bottom.
  - Main Content Viewport: max-width `1360px`, centered with `24px–32px` padding.
- **Responsive Breakpoints:**
  - **Desktop:** `≥ 1024px` (Persistent sidebar, 4-column KPI grids, 2-column dashboard panels)
  - **Tablet:** `768px – 1023px` (Collapsible slide-over drawer sidebar, 2-column KPI grids)
  - **Mobile:** `≤ 767px` (Compact header with hamburger trigger, single-column stacked cards, touch-friendly `44px+` tap targets)
- **Spacing Scale:** `4px` (`xs`), `8px` (`sm`), `16px` (`md`), `24px` (`lg`), `32px` (`xl`), `48px` (`2xl`)
- **Border Radius:** `6px` (`xs`), `8px` (`sm` inputs/buttons), `12px` (`md` nav items/tabs), `16px` (`lg` cards), `20px` (`xl` login card/modals), `9999px` (`full` pills/badges/avatars)
- **Shadows (Light Mode):**
  - Card: `0 1px 2px rgba(15,23,42,0.04), 0 4px 12px rgba(15,23,42,0.03)`
  - Elevated / Modal / Login Shell: `0 12px 32px -4px rgba(15,23,42,0.08), 0 4px 12px -2px rgba(15,23,42,0.04)`

---

## 5. Brand Identity & Logo Rules

- **Logo Assets:**
  - Light Mode: `assets/chitholding-logo.svg` (Charcoal wordmark + Chit Hole Gold `#FBBF11` circular emblem)
  - Dark Mode: `assets/chitholding-logo-white.svg` (White `#FFFFFF` wordmark + Chit Hole Gold `#FBBF11` circular emblem)
  - App Icon / Favicon: `assets/chitholding-icon.png`
- **Logo Placement & Sizing:**
  - Top Header (left): `height: 36px` (Desktop), `28px` (Mobile), clean logo only — **no extra role pill (`ADMIN PORTAL`) or subtitle badge (`Install Center`) beside the logo**.
  - Login Card Header (centered): `height: 54px`, `max-width: 260px`, followed by a `44px × 3px` pill-shaped gold accent bar (`#FBBF24`).
  - Only **one** logo variant is visible at any time (`light` in Light Mode, `dark` in Dark Mode).

---

## 6. Global Navigation & Core Components

### 6.1 Top Header Bar
- **Left:** Mobile menu toggle (tablet/mobile) + clean Chit Holding SVG logo.
- **Center:**
  - Live Server Clock badge (pulsing green dot + `เวลาเซิร์ฟเวอร์: HH:MM:SS` in Bangkok GMT+7).
  - Real-time Wi-Fi Status Pill (Green `Wi-Fi: <SSID>` when authorized; Red `ไม่อนุญาต` / `Wi-Fi ภายนอก` when outside corporate network).
  - Spotlight Command Palette trigger (`ค้นหาด่วน...` + `Ctrl K` / `⌘K` keycap).
- **Right:** Light/Dark theme toggle icon button + User Profile button (circular initials avatar + Thai full name + role/empCode subtitle).

### 6.2 Left Sidebar Navigation
- **Admin Navigation (visible ONLY to Admin):**
  - *ภาพรวมผู้ดูแลระบบ:* `Admin Dashboard`, `ปฏิทินลงเวลารายวัน`, `จัดการข้อมูลพนักงาน`, `จัดการเครือข่าย Wi-Fi`
  - *รายงานและส่งออก:* `รายงานสรุปการเข้างาน`, `ส่งออกรายงาน Excel`
  - *ตั้งค่าระบบและสิทธิ์:* `กำหนดเวลาทำงาน & เกณฑ์สาย`, `จัดการบัญชี & สิทธิ์ผู้ใช้`, `ตรวจสอบเครือข่าย` (Admin-only Network Diagnostics)
- **Employee Navigation (visible ONLY to Employee):**
  - *เมนูพนักงาน:* `ลงเวลาเข้า–ออกงาน` (`LIVE` badge), `ตารางเวลางาน & สรุปส่วนตัว`, `ประวัติการลงเวลาส่วนตัว`
- **Shared Account & App Links (Bottom group):**
  - `โปรไฟล์` (Profile only — no network diagnostics)
  - `ดาวน์โหลดแอปมือถือ` (`iOS/APK` chip → `/download`)
- **Pinned Footer Widget:** Live Wi-Fi status box (`Wi-Fi สำนักงาน`, `VERIFIED` / `BLOCKED` badge, current SSID or `เครือข่ายภายนอก (ไม่ได้รับอนุญาต)`, IP address, `ตรวจจับ Wi-Fi สด` refresh button, and Logout button on mobile).

### 6.3 Reusable Component Patterns
- **Spotlight Command Palette (`Ctrl+K` / `⌘K`):** Centered elevated modal with instant fuzzy search across role-filtered navigation items, live Wi-Fi refresh, theme toggle, and logout.
- **Multi-Round Attendance Chips:** Compact chips showing multiple check-in/out rounds per day (`ครั้งที่ 1`, `ครั้งที่ 2`, total hours worked).
- **Thai Calendar Widget:** Interactive Buddhist Era (พ.ศ.) month grid with day selection, attendance status dots, and daily log drawer/list.
- **Fail-Closed Unauthorized Wi-Fi Modal:** High-clarity warning dialog explaining why Check-in/out is blocked outside corporate Wi-Fi, displaying detected status (`เครือข่ายภายนอก (ไม่ได้รับอนุญาต)`) and a button to re-check Wi-Fi.
- **Toast Notifications:** Floating top-right status toasts (Success / Info / Error) with smooth cubic-bezier entry.

---

## 7. Complete Screen & UX Flow Inventory (All 15 Views)

### A. Authentication
1. **Login Screen (`#view-login` / `/login`)**
   - Full-screen centered card (`max-width: 440px`) over subtle radial gold-tinted canvas gradient.
   - Top-right quick controls: Theme toggle (+ Server URL config icon on mobile).
   - Header: Chit Holding logo (`54px`) + `44px` gold bar + Thai subtitle (`ระบบลงเวลาและบริหารจัดการพนักงานผ่าน Wi-Fi บริษัท`).
   - Segmented Role Tabs: `พนักงาน (Employee)` | `ผู้ดูแลระบบ (Admin)`.
   - Form: Username / Employee Code / Email field, Password field with show/hide eye toggle, primary submit button (`เข้าสู่ระบบ`).
   - Inline Error Banner (crimson tint) on failed auth.
   - Footer status bar: Live Wi-Fi status (`Wi-Fi: <SSID>` or `เครือข่ายภายนอก (ไม่ได้รับอนุญาต)`) + Server config / Download App link.

### B. Admin Portal (Strict Admin-Only — 9 Screens)
2. **Admin Dashboard (`#view-admin-dashboard`)**
   - 4 KPI Stat Cards: พนักงานทั้งหมด, เข้างานวันนี้ (ปกติ), มาสาย, ขาด/ยังไม่ลงเวลา.
   - Attendance Rate Gauge (circular/arc progress visual) + Hourly & Monthly Attendance Trends SVG Chart.
   - Real-time Recent Check-in Activity Stream table with quick link to full daily records.
3. **Daily Attendance Calendar & Records (`#view-attendance-records`)**
   - Two-column layout (Desktop): Interactive Thai Month Calendar on the left + Daily Attendance Records table on the right.
   - Filter by date, search by employee name/code, filter by status (`ปกติ`, `มาสาย`, `ขาดงาน`, `ลางาน`), inspect multi-round check-in/out timestamps and worked hours.
4. **Employee Management (`#view-employees`)**
   - Search bar, department filter dropdown, `+ เพิ่มพนักงานใหม่` primary button.
   - Data table / mobile cards: Avatar, Emp Code, Thai/English Name, Department, Position, Email/Phone, Status badge, Edit & Delete actions.
   - Add/Edit Employee Modal form (including initial password and department assignment).
5. **Wi-Fi Network Management (`#view-wifi-networks`)**
   - Header with `+ เพิ่มเครือข่าย Wi-Fi` button.
   - List/table of corporate allowlist networks: SSID, BSSID (MAC), Subnet CIDR, Gateway, Location, Primary tag, Active toggle switch, Edit & Delete actions.
6. **Attendance Summary Reports (`#view-reports`)**
   - Report period selector (รายวัน / รายเดือน / รายปี) + Department filter.
   - Summary KPI cards (อัตราเข้างาน, จำนวนมาสายสะสม, ชั่วโมงทำงานเฉลี่ย) + breakdown table by employee/department.
7. **Excel & CSV Export (`#view-export-excel`)**
   - Export configuration card: Report type selector (รายงานรายวัน, รายเดือน, รายปี, แยกตามแผนก, สรุปมาสาย/ขาดงาน), Date range pickers, Department filter.
   - Action buttons: `ส่งออก Excel (.xlsx)` & `ส่งออก CSV (UTF-8 BOM)` with live preview count.
8. **Working Time & Grace Period Settings (`#view-working-settings`)**
   - Form card: Shift Start Time (`09:00`), Shift End Time (`18:00`), Grace Period (`15` minutes), Minimum Work Hours (`8` hrs), Working Days pill toggles (Mon–Sun), and `บังคับตรวจสอบเครือข่าย Wi-Fi บริษัทเท่านั้น (Strict Wi-Fi Enforcement)` toggle switch.
9. **User Accounts & Permissions (`#view-user-accounts`)**
   - Role filter (`Admin` / `HR` / `Employee`), `+ สร้างบัญชีผู้ใช้` button.
   - Accounts table: Username, Linked Employee, Role badge, Status (`Active` / `Suspended`), Reset Password / Edit Role / Toggle Active actions.
10. **Network Diagnostics (`#view-network-diagnostics`) — Admin-Only Dedicated Page**
    - Separated cleanly from Profile so employees never see technical network diagnostics.
    - Single focused card (`max-width: 720px`) with `LIVE CHECK` badge: Wi-Fi Authorization Status (`VERIFIED` / `BLOCKED`), Current SSID (`เครือข่ายภายนอก (ไม่ได้รับอนุญาต)` when unauthorized), Client IP, Subnet, Gateway, Network Interface, Location, Server URL config (tap to edit on mobile), diagnostic message box, and `ตรวจจับสถานะเครือข่ายสด` refresh button.

### C. Employee Portal (Strict Employee-Only — 3 Screens)
11. **Employee Check-in / Check-out Hero (`#view-checkin`)**
    - Centered Hero Card with live Bangkok GMT+7 digital clock (`tabular-nums`) and Thai Buddhist Era date.
    - Prominent Wi-Fi verification status pill (Green verified with SSID & IP, or Red `เครือข่ายภายนอก (ไม่ได้รับอนุญาต)`).
    - Large tactile circular primary action button (`ลงเวลาเข้างาน` / `ลงเวลาออกงาน` / `ลงเวลาเข้างานรอบที่ N`) with subtle elevation and pulse state.
    - Optional remarks input + Today's Multi-Round Attendance Timeline card (`รอบการลงเวลาวันนี้`: ครั้งที่ 1, ครั้งที่ 2, total hours).
12. **Employee Dashboard & Weekly Work Schedule (`#view-employee-dashboard`)**
    - Personal KPI summary cards (วันทำงานเดือนนี้, ตรงเวลา, มาสาย, ชั่วโมงทำงานสะสม).
    - Weekly Work Schedule card (`ตารางเวลางานประจำสัปดาห์`) showing shift times, grace period, and working days.
13. **Personal Attendance History (`#view-attendance-history`)**
    - Month/status filter controls + personal attendance history table/cards showing date, check-in/out rounds, total hours, Wi-Fi verified badge, and status pill.

### D. Shared & Utility Screens (2 Screens)
14. **Profile (`#view-profile`) — Shared (Admin & Employee)**
    - Clean single-column card (`max-width: 640px`) focused strictly on user account info (no network diagnostics).
    - Avatar circle with initials, Thai name, Employee Code & Position, Role badge (`ADMINISTRATOR` / `EMPLOYEE`), readonly Corporate Email, Phone input, `ดาวน์โหลดแอปมือถือ` link, and crimson `ออกจากระบบ (Logout)` button with confirmation modal.
15. **Mobile App Install Center (`/download`)**
    - Clean standalone landing page with top bar (Chit Holding logo only, `กลับหน้าเว็บหลัก`, Light/Dark theme toggle synced with `/`).
    - Hero section: Chit Holding logo (`46px`) + gold rule + headline (`ติดตั้งแอป CHIT HOLDING บนมือถือ`).
    - Live Corporate Wi-Fi Verification Banner (`ตรวจสอบใหม่` button).
    - 2-Column Platform Cards:
      - **Android Native App (.apk):** 3-step installation checklist + primary `.apk` download CTA.
      - **iPhone & iPad (iOS):** 3-step Safari Add to Home Screen guide + `.mobileconfig` profile CTA + Safari PWA link + Xcode Mac build archive link.

---

## 8. UX / UI Guardrails (Do's & Don'ts)

### DO
- Keep Light Mode and Dark Mode 1:1 consistent in spacing, contrast (WCAG AA), and component hierarchy.
- Display clean, human-friendly Thai labels for unauthorized networks: always show **`เครือข่ายภายนอก (ไม่ได้รับอนุญาต)`** (never expose raw OS strings like `<redacted> (macOS Privacy)`).
- Keep the top-left header brand minimal: Chit Holding SVG logo only.
- Enforce strict visual separation between Admin Portal and Employee Portal (Employees only see Check-in, Personal Dashboard, Personal History, and Profile).
- Use `tabular-nums` for all clocks, dates, KPIs, and durations.

### DON'T
- Do NOT place `ADMIN PORTAL`, `EMPLOYEE PORTAL`, or `Install Center` badges beside the header logo.
- Do NOT show Network Diagnostics inside the Employee Profile screen (Network Diagnostics is its own Admin-only page).
- Do NOT render both Light and Dark SVG logos simultaneously.
- Do NOT include hardcoded internal LAN IPs, BSSIDs, or passwords in mockups or UI placeholders (use generic examples like `192.168.1.100` or `your-server-domain.com`).
