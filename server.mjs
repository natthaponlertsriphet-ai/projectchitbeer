/**
 * WORKTIME Local Development Web Server
 * Enhanced with Live Network Detection & Wi-Fi Policy Enforcement
 */

import http from 'node:http';
import https from 'node:https';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { execSync, execFileSync } from 'node:child_process';
import os from 'node:os';
import { fileURLToPath } from 'node:url';

function loadDotEnv(envPath = path.join(process.cwd(), '.env')) {
  try {
    if (!fs.existsSync(envPath)) return;
    const content = fs.readFileSync(envPath, 'utf8');
    for (const rawLine of content.split(/\r?\n/)) {
      const line = rawLine.trim();
      if (!line || line.startsWith('#')) continue;
      const cleaned = line.startsWith('export ') ? line.slice(7).trim() : line;
      const eqIdx = cleaned.indexOf('=');
      if (eqIdx <= 0) continue;
      const key = cleaned.slice(0, eqIdx).trim();
      if (!/^[A-Za-z_][A-Za-z0-9_]*$/.test(key)) continue;
      let val = cleaned.slice(eqIdx + 1).trim();
      if (
        (val.startsWith('"') && val.endsWith('"') && val.length >= 2) ||
        (val.startsWith("'") && val.endsWith("'") && val.length >= 2)
      ) {
        val = val.slice(1, -1);
      } else {
        const hashIdx = val.indexOf(' #');
        if (hashIdx !== -1) val = val.slice(0, hashIdx).trim();
      }
      if (process.env[key] === undefined) {
        process.env[key] = val;
      }
    }
  } catch (e) {
    console.error('Error loading .env:', e.message);
  }
}

loadDotEnv();

const PORT = (() => {
  const parsed = Number.parseInt(process.env.PORT || '3000', 10);
  return Number.isInteger(parsed) && parsed > 0 && parsed <= 65535 ? parsed : 3000;
})();
process.env.TZ = process.env.TZ || 'Asia/Bangkok';
const TIMEZONE = process.env.TZ;
const ROOT = path.resolve(process.cwd());
const WIFI_CONFIG_FILE = path.join(ROOT, 'database', 'wifi_networks.json');
const EMPLOYEES_FILE = path.join(ROOT, 'database', 'employees.json');
const ATTENDANCE_FILE = path.join(ROOT, 'database', 'attendance.json');
const ATTENDANCE_LOGS_FILE = path.join(ROOT, 'database', 'attendance_logs.json');
const SETTINGS_FILE = path.join(ROOT, 'database', 'settings.json');
const USERS_FILE = path.join(ROOT, 'database', 'users.json');
const AUTH_SECRET_FILE = path.join(ROOT, 'database', '.auth_secret');
const TOKEN_TTL_SECONDS = 24 * 60 * 60;

const PUBLIC_EXACT_PATHS = new Set([
  '/',
  '/index.html',
  '/download',
  '/download.html',
  '/sw.js',
  '/manifest.webmanifest'
]);
const PUBLIC_PREFIXES = ['/css/', '/js/', '/assets/', '/downloads/'];

// -----------------------------------------------------------------------------
// Password Hashing (scrypt) & HMAC-SHA256 Session Tokens
// -----------------------------------------------------------------------------
let cachedAuthSecret = null;

function getAuthSecret() {
  const envSecret = String(process.env.AUTH_SECRET || '').trim();
  if (envSecret) return envSecret;
  if (cachedAuthSecret) return cachedAuthSecret;

  try {
    if (fs.existsSync(AUTH_SECRET_FILE)) {
      const existing = fs.readFileSync(AUTH_SECRET_FILE, 'utf8').trim();
      if (existing.length >= 32) {
        cachedAuthSecret = existing;
        return cachedAuthSecret;
      }
    }
  } catch (e) {
    console.error('Error reading .auth_secret:', e.message);
  }

  const generated = crypto.randomBytes(32).toString('hex');
  try {
    fs.mkdirSync(path.dirname(AUTH_SECRET_FILE), { recursive: true });
    fs.writeFileSync(AUTH_SECRET_FILE, generated, { encoding: 'utf8', mode: 0o600 });
    try { fs.chmodSync(AUTH_SECRET_FILE, 0o600); } catch (_) {}
  } catch (e) {
    console.error('Error persisting .auth_secret:', e.message);
  }
  cachedAuthSecret = generated;
  return cachedAuthSecret;
}

function isScryptHash(value) {
  return /^scrypt\$[0-9a-f]{32,}\$[0-9a-f]{64,}$/i.test(String(value || '').trim());
}

function hashPassword(plainPassword) {
  const salt = crypto.randomBytes(16).toString('hex');
  const hash = crypto.scryptSync(String(plainPassword), salt, 64).toString('hex');
  return `scrypt$${salt}$${hash}`;
}

function safeCompareStrings(a, b) {
  const digestA = crypto.createHash('sha256').update(String(a)).digest();
  const digestB = crypto.createHash('sha256').update(String(b)).digest();
  return crypto.timingSafeEqual(digestA, digestB);
}

function verifyPassword(plainPassword, storedPassword) {
  const stored = String(storedPassword || '').trim();
  if (!stored) return { valid: false, needsRehash: false };

  if (isScryptHash(stored)) {
    const [, salt, hashHex] = stored.split('$');
    const storedBuf = Buffer.from(hashHex, 'hex');
    const derivedBuf = crypto.scryptSync(String(plainPassword), salt, storedBuf.length);
    if (derivedBuf.length !== storedBuf.length) {
      return { valid: false, needsRehash: false };
    }
    return { valid: crypto.timingSafeEqual(derivedBuf, storedBuf), needsRehash: false };
  }

  const valid = safeCompareStrings(String(plainPassword), stored);
  return { valid, needsRehash: valid };
}

function sanitizeUser(user) {
  if (!user || typeof user !== 'object') return user;
  const { password, ...safe } = user;
  return safe;
}

function sanitizeEmployee(emp) {
  if (!emp || typeof emp !== 'object') return emp;
  const { password, ...safe } = emp;
  return safe;
}

function buildPublicUserFromUserRecord(userRecord) {
  const role = userRecord.role === 'admin' ? 'admin' : 'employee';
  return {
    id: userRecord.id,
    username: userRecord.username,
    empCode: userRecord.empCode || (role === 'admin' ? 'ADMIN-01' : userRecord.username),
    nameTh: userRecord.nameTh || (role === 'admin' ? 'ผู้ดูแลระบบ' : userRecord.username),
    nameEn: userRecord.nameEn || userRecord.nameTh || (role === 'admin' ? 'System Administrator' : userRecord.username),
    role,
    departmentId: userRecord.departmentId || 1,
    departmentName: userRecord.departmentName || (role === 'admin' ? 'ฝ่ายบริหารระบบ' : (DEPT_NAMES[userRecord.departmentId] || 'พนักงานประจำ')),
    position: userRecord.position || (role === 'admin' ? 'System Administrator' : 'พนักงาน'),
    email: userRecord.email || '-'
  };
}

function buildPublicUserFromEmployeeRecord(empRecord) {
  return {
    id: empRecord.id,
    empCode: empRecord.code,
    nameTh: empRecord.nameTh,
    nameEn: empRecord.nameEn || empRecord.nameTh,
    role: 'employee',
    departmentId: empRecord.deptId || 1,
    departmentName: DEPT_NAMES[empRecord.deptId] || 'พนักงานประจำ',
    position: empRecord.position || 'พนักงาน',
    email: empRecord.email || '-'
  };
}

function signAuthToken(user) {
  const iat = Math.floor(Date.now() / 1000);
  const exp = iat + TOKEN_TTL_SECONDS;
  const payload = {
    sub: user.id,
    role: user.role,
    empCode: user.empCode,
    nameTh: user.nameTh,
    iat,
    exp
  };
  const payloadB64 = Buffer.from(JSON.stringify(payload), 'utf8').toString('base64url');
  const sigB64 = crypto
    .createHmac('sha256', getAuthSecret())
    .update(payloadB64)
    .digest('base64url');
  return {
    token: `${payloadB64}.${sigB64}`,
    expiresAt: new Date(exp * 1000).toISOString(),
    payload
  };
}

function verifyAuthToken(token) {
  if (typeof token !== 'string') return null;
  const parts = token.trim().split('.');
  if (parts.length !== 2) return null;
  const [payloadB64, sigB64] = parts;
  if (!payloadB64 || !sigB64) return null;

  const expectedSigB64 = crypto
    .createHmac('sha256', getAuthSecret())
    .update(payloadB64)
    .digest('base64url');

  const sigBuf = Buffer.from(sigB64, 'utf8');
  const expectedBuf = Buffer.from(expectedSigB64, 'utf8');
  if (sigBuf.length !== expectedBuf.length || !crypto.timingSafeEqual(sigBuf, expectedBuf)) {
    return null;
  }

  try {
    const payload = JSON.parse(Buffer.from(payloadB64, 'base64url').toString('utf8'));
    const nowSec = Math.floor(Date.now() / 1000);
    if (!payload || typeof payload.exp !== 'number' || payload.exp <= nowSec) {
      return null;
    }
    return payload;
  } catch (_) {
    return null;
  }
}

function resolveAuthenticatedUser(payload) {
  if (!payload) return null;
  const users = getUsersList();
  const employees = readJsonFile(EMPLOYEES_FILE, []);

  if (payload.role === 'admin') {
    const matchedAdmin = users.find(u =>
      u.role === 'admin' && (u.id === payload.sub || (payload.empCode && u.empCode === payload.empCode))
    );
    if (!matchedAdmin || matchedAdmin.status === 'suspended') return null;
    return buildPublicUserFromUserRecord(matchedAdmin);
  }

  const matchedEmp = employees.find(e =>
    e.id === payload.sub || (payload.empCode && e.code && e.code.toLowerCase() === String(payload.empCode).toLowerCase())
  );
  if (matchedEmp) {
    if (matchedEmp.status === 'suspended' || matchedEmp.status === 'inactive') return null;
    return buildPublicUserFromEmployeeRecord(matchedEmp);
  }

  const matchedUser = users.find(u =>
    u.role !== 'admin' && (u.id === payload.sub || (payload.empCode && u.empCode === payload.empCode))
  );
  if (matchedUser) {
    if (matchedUser.status === 'suspended') return null;
    return buildPublicUserFromUserRecord(matchedUser);
  }

  return null;
}

function sendJson(res, statusCode, data, pretty = false) {
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store'
  });
  res.end(pretty ? JSON.stringify(data, null, 2) : JSON.stringify(data));
}

function requireAuth(req, res) {
  const authHeader = String(req.headers.authorization || '').trim();
  const match = authHeader.match(/^Bearer\s+(.+)$/i);
  if (!match) {
    sendJson(res, 401, { success: false, message: 'กรุณาเข้าสู่ระบบก่อนใช้งาน' });
    return null;
  }
  const payload = verifyAuthToken(match[1]);
  if (!payload) {
    sendJson(res, 401, { success: false, message: 'Session หมดอายุหรือไม่ถูกต้อง กรุณาเข้าสู่ระบบใหม่' });
    return null;
  }
  const user = resolveAuthenticatedUser(payload);
  if (!user) {
    sendJson(res, 401, { success: false, message: 'บัญชีผู้ใช้ไม่พร้อมใช้งานหรือถูกระงับ กรุณาเข้าสู่ระบบใหม่' });
    return null;
  }
  return { payload, user };
}

function requireAdmin(req, res) {
  const auth = requireAuth(req, res);
  if (!auth) return null;
  if (auth.user.role !== 'admin') {
    sendJson(res, 403, { success: false, message: 'สิทธิ์ไม่เพียงพอ: เฉพาะผู้ดูแลระบบเท่านั้น' });
    return null;
  }
  return auth;
}

function isPublicStaticPath(pathname) {
  if (!pathname || pathname.includes('\0') || pathname.includes('\\')) return false;
  const segments = pathname.split('/').filter(Boolean);
  if (segments.some(seg => seg.startsWith('.') || seg === '..')) return false;
  if (PUBLIC_EXACT_PATHS.has(pathname)) return true;
  return PUBLIC_PREFIXES.some(prefix => pathname.startsWith(prefix));
}

const DEPT_NAMES = {
  1: 'วิศวกรรมซอฟต์แวร์',
  2: 'ทรัพยากรบุคคล',
  3: 'การตลาดและสื่อสาร',
  4: 'การเงินและบัญชี',
  5: 'ออกแบบผลิตภัณฑ์',
  6: 'ปฏิบัติการและบริการลูกค้า'
};

const DEFAULT_SETTINGS = {
  shiftStartTime: '16:30',
  shiftEndTime: '00:30',
  otStartTime: '00:30',
  otStepMinutes: 30,
  autoCheckoutTime: '05:00',
  gracePeriodMinutes: 15,
  workDays: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
  requireWifiStrict: true
};

function getSettings() {
  try {
    if (fs.existsSync(SETTINGS_FILE)) {
      const parsed = JSON.parse(fs.readFileSync(SETTINGS_FILE, 'utf8'));
      if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
        const shiftEndTime = /^\d{2}:\d{2}$/.test(String(parsed.shiftEndTime || ''))
          ? String(parsed.shiftEndTime)
          : DEFAULT_SETTINGS.shiftEndTime;
        const otStartTime = /^\d{2}:\d{2}$/.test(String(parsed.otStartTime || ''))
          ? String(parsed.otStartTime)
          : shiftEndTime;
        const autoCheckoutTime = /^\d{2}:\d{2}$/.test(String(parsed.autoCheckoutTime || ''))
          ? String(parsed.autoCheckoutTime)
          : DEFAULT_SETTINGS.autoCheckoutTime;
        const rawStep = Number(parsed.otStepMinutes);
        const otStepMinutes = (Number.isFinite(rawStep) && rawStep >= 15) ? Math.round(rawStep) : DEFAULT_SETTINGS.otStepMinutes;
        return {
          ...DEFAULT_SETTINGS,
          ...parsed,
          shiftEndTime,
          otStartTime,
          otStepMinutes,
          autoCheckoutTime,
          gracePeriodMinutes: Math.max(0, Number(parsed.gracePeriodMinutes ?? DEFAULT_SETTINGS.gracePeriodMinutes) || 0),
          workDays: Array.isArray(parsed.workDays) ? parsed.workDays : DEFAULT_SETTINGS.workDays,
          requireWifiStrict: typeof parsed.requireWifiStrict === 'boolean' ? parsed.requireWifiStrict : DEFAULT_SETTINGS.requireWifiStrict
        };
      }
    }
  } catch (e) {
    console.error('Error reading settings.json:', e);
  }
  writeJsonFile(SETTINGS_FILE, DEFAULT_SETTINGS);
  return { ...DEFAULT_SETTINGS };
}

function getUsersList() {
  try {
    if (fs.existsSync(USERS_FILE)) {
      const parsed = JSON.parse(fs.readFileSync(USERS_FILE, 'utf8'));
      if (Array.isArray(parsed) && parsed.length > 0) {
        return parsed;
      }
    }
  } catch (e) {
    console.error('Error reading users.json:', e);
  }

  const initialAdminPassword = (process.env.ADMIN_PASSWORD || '').trim() || crypto.randomBytes(12).toString('base64url');
  if (!process.env.ADMIN_PASSWORD) {
    console.warn('[SECURITY] ADMIN_PASSWORD is not set in .env — generated one-time bootstrap admin password.');
  }

  const defaultUsers = [
    {
      id: 1,
      username: 'admin',
      password: hashPassword(initialAdminPassword),
      empCode: 'ADMIN-01',
      nameTh: 'ผู้ดูแลระบบ',
      nameEn: 'System Administrator',
      role: 'admin',
      departmentId: 1,
      departmentName: 'ฝ่ายบริหารระบบ',
      position: 'System Administrator',
      email: 'admin@worktime.corp',
      status: 'active',
      createdAt: getLocalISODate()
    }
  ];
  writeJsonFile(USERS_FILE, defaultUsers);
  return defaultUsers;
}

function parseTimeToMinutes(hhmm, fallbackMinutes = 9 * 60) {
  const match = String(hhmm || '').match(/^(\d{1,2}):(\d{2})$/);
  if (!match) return fallbackMinutes;
  const h = Number(match[1]);
  const m = Number(match[2]);
  if (!Number.isFinite(h) || !Number.isFinite(m)) return fallbackMinutes;
  return h * 60 + m;
}

function formatWorkDuration(totalMinutes) {
  const mins = Math.max(0, Math.round(Number(totalMinutes) || 0));
  const hours = Math.floor(mins / 60);
  const remMinutes = mins % 60;
  return `${hours} ชม. ${remMinutes} นาที`;
}

function formatLateMinutesThai(totalMinutes) {
  const mins = Math.max(0, Math.round(Number(totalMinutes) || 0));
  if (mins < 60) return `${mins} นาที`;
  const hours = Math.floor(mins / 60);
  const remMinutes = mins % 60;
  return remMinutes === 0 ? `${hours} ชม.` : `${hours} ชม. ${remMinutes} นาที`;
}

function formatOtDurationThai(totalMinutes) {
  const mins = Math.max(0, Math.round(Number(totalMinutes) || 0));
  if (mins <= 0) return '-';
  const hours = Math.floor(mins / 60);
  const remMinutes = mins % 60;
  if (hours === 0) return `${remMinutes} นาที`;
  return remMinutes === 0 ? `${hours} ชม.` : `${hours} ชม. ${remMinutes} นาที`;
}

function computeSessionRawOtMinutes(session, recordDate, settings) {
  if (!session || !session.checkIn || !session.checkOut) return 0;
  const shiftStartMin = parseTimeToMinutes(settings?.shiftStartTime, 16 * 60 + 30);
  const otStartMin = parseTimeToMinutes(settings?.otStartTime || settings?.shiftEndTime, 30);
  const overnight = otStartMin < shiftStartMin;

  const inMin = parseClockToSeconds(session.checkIn) / 60;
  const outMin = parseClockToSeconds(session.checkOut) / 60;

  let inAbs = inMin;
  let outAbs = outMin;
  let otThresholdAbs = otStartMin;

  if (overnight) {
    // Evening/afternoon check-in (e.g. 16:30) -> OT starts at 00:30 next calendar day (+1440m)
    if (inMin >= Math.max(0, shiftStartMin - 240)) {
      otThresholdAbs = otStartMin + 1440;
      if (outMin < inMin || (session.checkOutDate && recordDate && session.checkOutDate > recordDate)) {
        outAbs = outMin + 1440;
      }
    } else {
      // Early-morning check-in on the same calendar day (e.g. 00:15 or 00:40) -> OT starts at 00:30 same day
      otThresholdAbs = otStartMin;
      if (outMin < inMin) {
        outAbs = outMin + 1440;
      }
    }
  } else {
    otThresholdAbs = otStartMin;
    if (outMin < inMin || (session.checkOutDate && recordDate && session.checkOutDate > recordDate)) {
      outAbs = outMin + 1440;
    }
  }

  const rawStart = Math.max(inAbs, otThresholdAbs);
  return Math.max(0, Math.floor(outAbs - rawStart));
}

function computeRecordOvertime(sessions, recordDate, settings) {
  const step = Math.max(15, Math.round(Number(settings?.otStepMinutes) || 30));
  const rawOtMinutes = (Array.isArray(sessions) ? sessions : []).reduce(
    (sum, s) => sum + (s.checkIn && s.checkOut ? computeSessionRawOtMinutes(s, recordDate, settings) : 0),
    0
  );
  // Count in completed 30-minute (0.5 hr) / 1-hour increments: 30m -> 0.5h, 60m -> 1h, 90m -> 1.5h, etc.
  const otMinutes = Math.floor(rawOtMinutes / step) * step;
  const otHours = Number((otMinutes / 60).toFixed(2));
  const otDurationText = formatOtDurationThai(otMinutes);
  return { otRawMinutes: rawOtMinutes, otMinutes, otHours, otDurationText };
}

function parseClockToSeconds(hhmmss) {
  const [h = 0, m = 0, s = 0] = String(hhmmss || '').split(':').map(Number);
  return (Number.isFinite(h) ? h : 0) * 3600 + (Number.isFinite(m) ? m : 0) * 60 + (Number.isFinite(s) ? s : 0);
}

function isOvernightShift(settings) {
  const startMin = parseTimeToMinutes(settings?.shiftStartTime, 9 * 60);
  const endMin = parseTimeToMinutes(settings?.shiftEndTime, 18 * 60);
  return endMin < startMin;
}

function getPreviousLocalISODate(d = getTrueNow()) {
  return getLocalISODate(new Date(d.getTime() - 24 * 60 * 60 * 1000));
}

function computeCalendarDayDiff(inDate, outDate) {
  if (!inDate || !outDate) return 0;
  if (!/^\d{4}-\d{2}-\d{2}$/.test(String(inDate)) || !/^\d{4}-\d{2}-\d{2}$/.test(String(outDate))) {
    return 0;
  }
  const tIn = Date.parse(`${inDate}T00:00:00Z`);
  const tOut = Date.parse(`${outDate}T00:00:00Z`);
  if (!Number.isFinite(tIn) || !Number.isFinite(tOut) || tOut <= tIn) return 0;
  return Math.round((tOut - tIn) / 86400000);
}

function computeSessionWorkMinutes(session, recordDate = null) {
  if (!session || !session.checkIn || !session.checkOut) return 0;
  const inSec = parseClockToSeconds(session.checkIn);
  const outSec = parseClockToSeconds(session.checkOut);
  const inDate = session.checkInDate || recordDate;
  const outDate = session.checkOutDate || null;
  const dayDiff = computeCalendarDayDiff(inDate, outDate);
  let diffSec = (dayDiff * 86400) + (outSec - inSec);
  if (diffSec < 0) {
    diffSec += 86400;
  }
  return Math.max(0, Math.floor(diffSec / 60));
}

function normalizeRecordSessions(rec) {
  if (Array.isArray(rec.sessions) && rec.sessions.length > 0) {
    return rec.sessions
      .filter(s => s && s.checkIn)
      .map((s, idx) => {
        const checkIn = s.checkIn || null;
        const checkOut = s.checkOut || null;
        const workMinutes = checkIn && checkOut ? computeSessionWorkMinutes(s, rec.date) : 0;
        return {
          round: idx + 1,
          checkIn,
          ...(s.checkInDate ? { checkInDate: s.checkInDate } : {}),
          checkOut,
          ...(s.checkOutDate ? { checkOutDate: s.checkOutDate } : {}),
          ...(s.autoClosed ? { autoClosed: true } : {}),
          ...(s.autoCloseNote ? { autoCloseNote: s.autoCloseNote } : {}),
          workMinutes,
          workDurationText: formatWorkDuration(workMinutes),
          verifiedIp: s.verifiedIp || rec.verifiedIp || '-',
          wifiSsid: s.wifiSsid || rec.wifiSsid || '-'
        };
      });
  }

  // Backward compatibility: synthesize 1-element sessions array from legacy single-pair record
  if (rec.checkIn) {
    const checkIn = rec.checkIn;
    const checkOut = rec.checkOut || null;
    let workMinutes = 0;
    if (checkOut) {
      const inSec = parseClockToSeconds(checkIn);
      const outSec = parseClockToSeconds(checkOut);
      if (outSec < inSec && (!rec.checkOutDate || rec.checkOutDate === rec.date) && typeof rec.workMinutes === 'number' && Number.isFinite(rec.workMinutes)) {
        workMinutes = Math.max(0, Math.round(rec.workMinutes));
      } else {
        workMinutes = computeSessionWorkMinutes({ checkIn, checkOut, checkOutDate: rec.checkOutDate }, rec.date);
      }
    }
    return [
      {
        round: 1,
        checkIn,
        checkOut,
        ...(rec.checkOutDate ? { checkOutDate: rec.checkOutDate } : {}),
        workMinutes,
        workDurationText: formatWorkDuration(workMinutes),
        verifiedIp: rec.verifiedIp || '-',
        wifiSsid: rec.wifiSsid || '-'
      }
    ];
  }

  return [];
}

function computeRecordWorkMinutes(rec) {
  if (Array.isArray(rec.sessions) && rec.sessions.length > 0) {
    return normalizeRecordSessions(rec).reduce(
      (sum, s) => sum + (s.checkIn && s.checkOut ? s.workMinutes : 0),
      0
    );
  }
  if (typeof rec.workMinutes === 'number' && Number.isFinite(rec.workMinutes)) {
    return Math.max(0, Math.round(rec.workMinutes));
  }
  if (rec.checkIn && rec.checkOut) {
    return computeSessionWorkMinutes({ checkIn: rec.checkIn, checkOut: rec.checkOut, checkOutDate: rec.checkOutDate }, rec.date);
  }
  if (typeof rec.workHours === 'number' && rec.workHours > 0) {
    return Math.round(rec.workHours * 60);
  }
  return 0;
}

function enrichAttendanceRecord(rec) {
  const sessions = normalizeRecordSessions(rec);
  const workMinutes = sessions.reduce(
    (sum, s) => sum + (s.checkIn && s.checkOut ? s.workMinutes : 0),
    0
  );
  const workHours = Number((workMinutes / 60).toFixed(2));
  const workDurationText = formatWorkDuration(workMinutes);
  const sessionCount = sessions.length;
  const lastSession = sessionCount > 0 ? sessions[sessionCount - 1] : null;
  const hasOpenSession = Boolean(lastSession && lastSession.checkIn && !lastSession.checkOut);
  const activeCheckIn = hasOpenSession ? lastSession.checkIn : null;
  const checkIn = sessions[0]?.checkIn || null;
  const checkOut = hasOpenSession ? null : (lastSession?.checkOut || null);

  const lateMinutes = Math.max(0, Math.round(Number(rec.lateMinutes) || 0));
  const lateDurationText = formatLateMinutesThai(lateMinutes);
  const otInfo = computeRecordOvertime(sessions, rec.date, getSettings());

  return {
    ...rec,
    checkIn,
    checkOut,
    sessions,
    sessionCount,
    hasOpenSession,
    activeCheckIn,
    lateMinutes,
    lateDurationText,
    workMinutes,
    workHours,
    workDurationText,
    otRawMinutes: otInfo.otRawMinutes,
    otMinutes: otInfo.otMinutes,
    otHours: otInfo.otHours,
    otDurationText: otInfo.otDurationText
  };
}

function readJsonFile(filePath, defaultVal = []) {
  try {
    if (fs.existsSync(filePath)) {
      const data = fs.readFileSync(filePath, 'utf8');
      return JSON.parse(data);
    }
  } catch (e) {
    console.error(`Error reading ${filePath}:`, e);
  }
  return defaultVal;
}

function writeJsonFile(filePath, data) {
  try {
    fs.mkdirSync(path.dirname(filePath), { recursive: true });
    fs.writeFileSync(filePath, JSON.stringify(data, null, 2), 'utf8');
  } catch (e) {
    console.error(`Error writing ${filePath}:`, e);
  }
}

let internetClockOffsetMs = 0;
let clockSource = 'Local CMOS Clock';

function getTrueNow() {
  return new Date(Date.now() + internetClockOffsetMs);
}

function syncInternetClockOffset() {
  const req = https.request('https://www.google.com', { method: 'HEAD', timeout: 4000 }, (res) => {
    const dateHdr = res.headers?.date;
    if (dateHdr) {
      const serverMs = Date.parse(dateHdr);
      if (!Number.isNaN(serverMs)) {
        internetClockOffsetMs = serverMs - Date.now();
        clockSource = 'Internet Time Sync (GMT+7)';
        console.log(`  Time Synced:  ${getLocalISODate()} ${getLocalTimeString()} (GMT+7, offset: ${Math.round(internetClockOffsetMs / 1000)}s)`);
      }
    }
    res.resume();
  });
  req.on('error', () => {});
  req.on('timeout', () => req.destroy());
  req.end();
}

const IS_MAIN_MODULE =
  process.argv[1] && path.resolve(process.argv[1]) === path.resolve(fileURLToPath(import.meta.url));

if (IS_MAIN_MODULE) {
  syncInternetClockOffset();
  setInterval(syncInternetClockOffset, 15 * 60 * 1000);
}

function getBangkokParts(d = getTrueNow()) {
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone: TIMEZONE,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hour12: false
  }).formatToParts(d);
  const map = {};
  for (const p of parts) map[p.type] = p.value;
  return map;
}

function getLocalISODate(d = getTrueNow()) {
  const p = getBangkokParts(d);
  return `${p.year}-${p.month}-${p.day}`;
}

function getLocalTimeString(d = getTrueNow()) {
  const p = getBangkokParts(d);
  return `${p.hour}:${p.minute}:${p.second}`;
}

function addDaysIsoDate(isoDate, days) {
  const ms = Date.parse(`${isoDate}T00:00:00Z`);
  if (!Number.isFinite(ms)) return isoDate;
  const next = new Date(ms + days * 86400000);
  const y = next.getUTCFullYear();
  const m = String(next.getUTCMonth() + 1).padStart(2, '0');
  const d = String(next.getUTCDate()).padStart(2, '0');
  return `${y}-${m}-${d}`;
}

/**
 * Automatically closes any forgotten open shift at 05:00 Thailand time (GMT+7).
 * - If checkIn < 05:00 on checkInDate -> cutoff is 05:00:00 on checkInDate
 * - If checkIn >= 05:00 on checkInDate -> cutoff is 05:00:00 on checkInDate + 1 day
 */
function autoCloseExpiredSessions(now = getTrueNow()) {
  const settings = getSettings();
  const cutoffHhMm = /^\d{2}:\d{2}$/.test(String(settings.autoCheckoutTime || ''))
    ? String(settings.autoCheckoutTime)
    : '05:00';
  const cutoffClock = `${cutoffHhMm}:00`;
  const cutoffSec = parseClockToSeconds(cutoffClock);

  const nowIsoDate = getLocalISODate(now);
  const nowTimeStr = getLocalTimeString(now);
  const nowMs = Date.parse(`${nowIsoDate}T${nowTimeStr}+07:00`);
  if (!Number.isFinite(nowMs)) return 0;

  const attendance = readJsonFile(ATTENDANCE_FILE, []);
  if (!Array.isArray(attendance) || attendance.length === 0) return 0;

  let changedCount = 0;
  let logs = null;

  for (let i = 0; i < attendance.length; i++) {
    const enriched = enrichAttendanceRecord(attendance[i]);
    if (!enriched.hasOpenSession || !enriched.sessions.length) continue;

    const openSession = enriched.sessions[enriched.sessions.length - 1];
    const inDate = openSession.checkInDate || enriched.date;
    if (!inDate || !/^\d{4}-\d{2}-\d{2}$/.test(inDate)) continue;

    const inSec = parseClockToSeconds(openSession.checkIn);
    const cutoffDateIso = inSec < cutoffSec ? inDate : addDaysIsoDate(inDate, 1);
    const cutoffMs = Date.parse(`${cutoffDateIso}T${cutoffClock}+07:00`);
    if (!Number.isFinite(cutoffMs) || nowMs < cutoffMs) continue;

    const note = `ตัดรอบอัตโนมัติ ${cutoffHhMm} น. (ลืมลงเวลาออกงาน)`;
    openSession.checkOut = cutoffClock;
    openSession.checkOutDate = cutoffDateIso;
    openSession.autoClosed = true;
    openSession.autoCloseNote = note;
    openSession.workMinutes = computeSessionWorkMinutes(openSession, enriched.date);
    openSession.workDurationText = formatWorkDuration(openSession.workMinutes);

    enriched.checkOutDate = cutoffDateIso;
    enriched.autoClosed = true;
    enriched.autoCloseNote = note;

    const updated = enrichAttendanceRecord(enriched);
    attendance[i] = updated;
    changedCount++;

    if (!logs) logs = readJsonFile(ATTENDANCE_LOGS_FILE, []);
    logs.unshift({
      id: Date.now() + changedCount,
      empCode: updated.empCode,
      date: cutoffDateIso,
      shiftDate: updated.date,
      action: 'auto_check_out',
      round: openSession.round,
      sessionWorkMinutes: openSession.workMinutes,
      totalWorkMinutes: updated.workMinutes,
      status: 'auto_closed',
      ip: openSession.verifiedIp || updated.verifiedIp || '-',
      network: openSession.wifiSsid || updated.wifiSsid || '-',
      time: cutoffClock,
      note
    });
    console.log(`  [Auto-Checkout ${cutoffHhMm}] ${updated.empCode}: ${updated.date} ${openSession.checkIn} -> ${cutoffDateIso} ${cutoffClock} (${openSession.workDurationText})`);
  }

  if (changedCount > 0) {
    writeJsonFile(ATTENDANCE_FILE, attendance);
    if (logs) writeJsonFile(ATTENDANCE_LOGS_FILE, logs);
  }
  return changedCount;
}

// Ensure database dir and seed wifi_networks.json if not present
function getAuthorizedWifiList() {
  try {
    if (fs.existsSync(WIFI_CONFIG_FILE)) {
      const data = fs.readFileSync(WIFI_CONFIG_FILE, 'utf8');
      return JSON.parse(data);
    }
  } catch (e) {
    console.error('Error reading wifi_networks.json:', e);
  }

  // Default seed reads corporate Wi-Fi config from environment variables (.env)
  const envPrimarySsid = (process.env.PRIMARY_WIFI_SSID || 'YOUR_CORP_WIFI').trim();
  const envPrimaryBssid = (process.env.PRIMARY_WIFI_BSSID || '00:00:00:00:00:00').trim();
  const envPrimarySubnet = (process.env.PRIMARY_WIFI_SUBNET || (process.env.AUTHORIZED_SUBNETS || '').split(',')[0] || '192.168.1.0/24').trim();
  const envPrimaryIp = (process.env.PRIMARY_WIFI_IP || '192.168.1.100').trim();
  const envPrimaryGateway = (process.env.PRIMARY_WIFI_GATEWAY || '192.168.1.1').trim();

  const defaultList = [
    {
      id: 1,
      ssid: envPrimarySsid,
      bssid: envPrimaryBssid,
      subnet: envPrimarySubnet,
      lockedIp: envPrimaryIp,
      gateway: envPrimaryGateway,
      location: 'สำนักงานใหญ่ (จุดลงเวลาหลัก)',
      isActive: true,
      isPrimary: true
    }
  ];

  try {
    fs.mkdirSync(path.join(ROOT, 'database'), { recursive: true });
    fs.writeFileSync(WIFI_CONFIG_FILE, JSON.stringify(defaultList, null, 2), 'utf8');
  } catch (_) {}

  return defaultList;
}

function saveAuthorizedWifiList(list) {
  try {
    fs.mkdirSync(path.join(ROOT, 'database'), { recursive: true });
    fs.writeFileSync(WIFI_CONFIG_FILE, JSON.stringify(list, null, 2), 'utf8');
  } catch (e) {
    console.error('Error saving wifi_networks.json:', e);
  }
}

function ipv4ToInt(ip) {
  const parts = String(ip || '').trim().split('.');
  if (parts.length !== 4) return null;
  let num = 0;
  for (const part of parts) {
    if (!/^\d{1,3}$/.test(part)) return null;
    const octet = Number(part);
    if (octet < 0 || octet > 255) return null;
    num = ((num << 8) | octet) >>> 0;
  }
  return num;
}

function ipInCidr(ip, cidr) {
  const ipInt = ipv4ToInt(ip);
  if (ipInt === null) return false;
  const raw = String(cidr || '').trim();
  if (!raw) return false;
  const slashIdx = raw.indexOf('/');
  if (slashIdx === -1) {
    const targetInt = ipv4ToInt(raw);
    return targetInt !== null && ipInt === targetInt;
  }
  const subnetIp = raw.slice(0, slashIdx).trim();
  const prefixStr = raw.slice(slashIdx + 1).trim();
  if (!/^\d{1,2}$/.test(prefixStr)) return false;
  const prefixLen = Number(prefixStr);
  if (prefixLen < 0 || prefixLen > 32) return false;
  const subnetInt = ipv4ToInt(subnetIp);
  if (subnetInt === null) return false;
  const mask = prefixLen === 0 ? 0 : (0xffffffff << (32 - prefixLen)) >>> 0;
  return ((ipInt & mask) >>> 0) === ((subnetInt & mask) >>> 0);
}

let cachedDarwinWifiDevice = null;

function resolveDarwinWifiDevice() {
  if (cachedDarwinWifiDevice) return cachedDarwinWifiDevice;
  try {
    const out = execFileSync('networksetup', ['-listallhardwareports'], {
      encoding: 'utf8',
      timeout: 3000,
      stdio: ['ignore', 'pipe', 'ignore']
    });
    const blocks = out.split(/\r?\n\r?\n/);
    for (const block of blocks) {
      if (/Hardware Port:\s*(Wi-Fi|AirPort)/i.test(block)) {
        const devMatch = block.match(/Device:\s*(\S+)/);
        if (devMatch) {
          cachedDarwinWifiDevice = devMatch[1].trim();
          return cachedDarwinWifiDevice;
        }
      }
    }
  } catch (_) {
    // Fallback to default macOS Wi-Fi interface below
  }
  return 'en0';
}

function isRedactedValue(value) {
  const v = String(value || '').trim().toLowerCase();
  return !v || v === '<redacted>' || v === 'redacted' || v.includes('<redacted>');
}

function isPlaceholderSsid(value) {
  const v = String(value || '').trim().toLowerCase();
  if (!v) return true;
  if (v === '-' || v === 'unknown' || v === 'none' || v === 'null' || v === 'undefined') return true;
  if (v.includes('redacted')) return true;
  if (v.includes('ไม่ได้เชื่อมต่อ') || v.includes('ไม่พบ') || v.includes('ตรวจสอบเครือข่าย')) return true;
  return false;
}

function matchesIpPattern(ip, pattern) {
  const cleanIp = normalizeIp(ip);
  const raw = String(pattern || '').trim();
  if (!cleanIp || !raw) return false;
  const entries = raw.split(/[,\s]+/).map(s => s.trim()).filter(Boolean);
  const clientV6Prefix = getIpv6Prefix64(cleanIp);
  for (const entry of entries) {
    if (entry.includes('/')) {
      if (ipInCidr(cleanIp, entry)) return true;
    } else {
      const normEntry = normalizeIp(entry);
      if (normEntry && cleanIp === normEntry) return true;
      if (clientV6Prefix && normEntry) {
        const entryV6Prefix = getIpv6Prefix64(normEntry);
        if (entryV6Prefix && entryV6Prefix === clientV6Prefix) return true;
      }
    }
  }
  return false;
}

function findMatchingActiveNetworkByIp(ip, authorizedList) {
  if (!ip || ip === '127.0.0.1' || ip === '::1') return null;
  return authorizedList.find(w => {
    if (w.lockedIp && matchesIpPattern(ip, w.lockedIp)) return true;
    if (w.publicIp && matchesIpPattern(ip, w.publicIp)) return true;
    if (w.subnet && ipInCidr(ip, w.subnet)) return true;
    return false;
  }) || null;
}

function detectLocalIpv4(preferredInterface = null, authorizedSubnets = []) {
  const nets = os.networkInterfaces();

  if (preferredInterface && Array.isArray(nets[preferredInterface])) {
    const preferredAddr = nets[preferredInterface].find(a => a.family === 'IPv4' && !a.internal);
    if (preferredAddr?.address) return preferredAddr.address;
  }

  let fallbackPrivate = null;
  let fallbackAny = null;

  for (const [name, addrs] of Object.entries(nets)) {
    if (!Array.isArray(addrs)) continue;
    const nLower = name.toLowerCase();
    const isVirtual = /^(utun|awdl|llw|bridge|lo|docker|veth|vbox|vmnet|tun|tap)/i.test(nLower);

    for (const a of addrs) {
      if (a.family !== 'IPv4' || a.internal) continue;
      const inAuthorized = authorizedSubnets.some(sub => ipInCidr(a.address, sub));
      const isWifiName =
        nLower.includes('wi-fi') ||
        nLower.includes('wireless') ||
        nLower.startsWith('wl') ||
        (process.platform === 'darwin' && name === 'en0');

      if (!isVirtual && (isWifiName || inAuthorized)) {
        return a.address;
      }
      if (!isVirtual && !fallbackPrivate && (
        ipInCidr(a.address, '192.168.0.0/16') ||
        ipInCidr(a.address, '10.0.0.0/8') ||
        ipInCidr(a.address, '172.16.0.0/12')
      )) {
        fallbackPrivate = a.address;
      }
      if (!isVirtual && !fallbackAny) {
        fallbackAny = a.address;
      }
    }
  }

  return fallbackPrivate || fallbackAny || '127.0.0.1';
}

function detectDarwinWifi(authorizedSubnets) {
  let detectedSsid = null;
  let detectedBssid = null;
  let connectionState = 'disconnected';
  let ssidRedacted = false;
  let detectedGatewayIp = null;
  let detectedIp = null;
  let probeBlocked = false;

  const wifiDevice = resolveDarwinWifiDevice();

  // 1. Primary macOS probe: ipconfig getsummary <wifiDevice> (fast, gives link state, SSID/BSSID, IPv4, Router)
  let ipconfigSucceeded = false;
  try {
    const out = execFileSync('ipconfig', ['getsummary', wifiDevice], {
      encoding: 'utf8',
      timeout: 3000,
      stdio: ['ignore', 'pipe', 'ignore']
    });
    ipconfigSucceeded = true;

    const linkMatch = out.match(/^\s*LinkStatusActive\s*:\s*(\S+)/m);
    const isWifiIface = /^\s*InterfaceType\s*:\s*WiFi\b/im.test(out);
    const isDhcpBound = /^\s*State\s*:\s*BOUND\b/im.test(out);
    if ((linkMatch && linkMatch[1].trim().toUpperCase() === 'TRUE') || (isWifiIface && isDhcpBound)) {
      connectionState = 'connected';
    }

    const ssidMatch = out.match(/^\s*SSID\s*:\s*(.+)$/m);
    if (ssidMatch) {
      const rawSsid = ssidMatch[1].trim();
      if (isRedactedValue(rawSsid)) {
        ssidRedacted = true;
      } else {
        detectedSsid = rawSsid;
        connectionState = 'connected';
      }
    }

    const bssidMatch = out.match(/^\s*BSSID\s*:\s*(.+)$/m);
    if (bssidMatch) {
      const rawBssid = bssidMatch[1].trim();
      if (!isRedactedValue(rawBssid)) {
        detectedBssid = rawBssid.toLowerCase();
      }
    }

    const routerMatch = out.match(/^\s*Router\s*:\s*(\d{1,3}(?:\.\d{1,3}){3})/m);
    if (routerMatch) {
      detectedGatewayIp = routerMatch[1].trim();
    }

    const addrBlockMatch = out.match(/Addresses\s*:\s*<array>\s*\{\s*0\s*:\s*(\d{1,3}(?:\.\d{1,3}){3})/m);
    if (addrBlockMatch) {
      detectedIp = addrBlockMatch[1].trim();
    }
  } catch (_) {
    cachedDarwinWifiDevice = null;
    probeBlocked = true;
  }

  // 2. Secondary check via networksetup -getairportnetwork (works on older macOS without SSID redaction)
  if (!detectedSsid && !ssidRedacted) {
    try {
      const out = execFileSync('networksetup', ['-getairportnetwork', wifiDevice], {
        encoding: 'utf8',
        timeout: 3000,
        stdio: ['ignore', 'pipe', 'ignore']
      });
      const netMatch = out.match(/Current Wi-Fi Network:\s*(.+)$/im);
      if (netMatch) {
        const rawSsid = netMatch[1].trim();
        if (isRedactedValue(rawSsid)) {
          ssidRedacted = true;
          connectionState = 'connected';
        } else {
          detectedSsid = rawSsid;
          connectionState = 'connected';
        }
        probeBlocked = false;
      }
    } catch (_) {
      // Ignore if blocked or unavailable
    }
  }

  // 3. Fallback to system_profiler only if ipconfig failed and SSID is still unknown
  if (!ipconfigSucceeded && !detectedSsid && !ssidRedacted) {
    try {
      const out = execFileSync('system_profiler', ['SPAirPortDataType', '-detailLevel', 'basic'], {
        encoding: 'utf8',
        timeout: 5000,
        stdio: ['ignore', 'pipe', 'ignore']
      });
      const ifaceRegex = new RegExp(`\\b${wifiDevice}:[\\s\\S]*?Status:\\s*Connected([\\s\\S]*?)(?:\\n\\s{8}\\w+:|$)`);
      const ifaceMatch = out.match(ifaceRegex);
      if (ifaceMatch) {
        connectionState = 'connected';
        probeBlocked = false;
        const curNetMatch = ifaceMatch[1].match(/Current Network Information:\s*\r?\n\s+([^\r\n:]+):/);
        if (curNetMatch) {
          const rawSsid = curNetMatch[1].trim();
          if (isRedactedValue(rawSsid)) {
            ssidRedacted = true;
          } else {
            detectedSsid = rawSsid;
          }
        }
      }
    } catch (_) {
      // Ignore if unavailable
    }
  }

  // 4. Default gateway fallback via route -n get default
  if (!detectedGatewayIp) {
    try {
      const out = execFileSync('route', ['-n', 'get', 'default'], {
        encoding: 'utf8',
        timeout: 2000,
        stdio: ['ignore', 'pipe', 'ignore']
      });
      const gwMatch = out.match(/^\s*gateway:\s*(\d{1,3}(?:\.\d{1,3}){3})/m);
      if (gwMatch) detectedGatewayIp = gwMatch[1].trim();
    } catch (_) {
      // Ignore if unavailable
    }
  }

  const clientIp = detectedIp || detectLocalIpv4(wifiDevice, authorizedSubnets);
  return {
    wifiDevice,
    detectedSsid,
    detectedBssid,
    connectionState,
    ssidRedacted,
    probeBlocked,
    clientIp,
    detectedGatewayIp
  };
}

// Inspect Live Hardware Wi-Fi Interface (Cross-Platform: Windows & macOS, Fail-Closed)
function detectLiveWifi() {
  const authorizedList = getAuthorizedWifiList().filter(w => w.isActive);
  const primaryNetwork = authorizedList.find(w => w.isPrimary) || authorizedList[0] || null;
  const authorizedSubnets = authorizedList.map(w => w.subnet).filter(Boolean);

  let detectedSsid = null;
  let detectedBssid = null;
  let connectionState = 'disconnected';
  let ssidRedacted = false;
  let probeBlocked = false;
  let wifiDevice = null;
  let detectedGatewayIp = null;
  let clientIp = '127.0.0.1';

  if (process.platform === 'darwin') {
    const macNet = detectDarwinWifi(authorizedSubnets);
    wifiDevice = macNet.wifiDevice;
    detectedSsid = macNet.detectedSsid;
    detectedBssid = macNet.detectedBssid;
    connectionState = macNet.connectionState;
    ssidRedacted = macNet.ssidRedacted;
    probeBlocked = macNet.probeBlocked;
    clientIp = macNet.clientIp;
    detectedGatewayIp = macNet.detectedGatewayIp;
  } else if (process.platform === 'win32') {
    // 1. Check Wi-Fi state via netsh on Windows
    try {
      const out = execSync('netsh wlan show interfaces', {
        encoding: 'utf8',
        timeout: 3000,
        stdio: ['ignore', 'pipe', 'ignore']
      });
      const ssidMatch = out.match(/^\s*SSID\s*:\s*(.+)$/m);
      const bssidMatch = out.match(/^\s*BSSID\s*:\s*(.+)$/m);
      const stateMatch = out.match(/^\s*State\s*:\s*(.+)$/m);

      if (stateMatch) connectionState = stateMatch[1].trim().toLowerCase();
      if (ssidMatch) detectedSsid = ssidMatch[1].trim();
      if (bssidMatch) detectedBssid = bssidMatch[1].trim().toLowerCase();
    } catch (_) {
      // If netsh fails (e.g. wifi disabled)
    }
    clientIp = detectLocalIpv4(null, authorizedSubnets);
  } else {
    clientIp = detectLocalIpv4(null, authorizedSubnets);
  }

  // Match check:
  // 1) Normal SSID + IP/subnet verification (Windows, or macOS with unredacted SSID)
  // 2) macOS privacy redacted SSID: verify connected Wi-Fi + active corporate subnet/lockedIp + gateway match
  let matchedNetwork = null;
  let verificationMethod = 'fail_closed';
  let isAuthorizedWifi = false;

  if (detectedSsid && !ssidRedacted) {
    matchedNetwork = authorizedList.find(w =>
      w.ssid.toLowerCase() === detectedSsid.toLowerCase()
    ) || null;

    if (matchedNetwork) {
      let isIpAllowed = false;
      if (matchedNetwork.lockedIp && clientIp === matchedNetwork.lockedIp) {
        isIpAllowed = true;
      } else if (matchedNetwork.subnet) {
        isIpAllowed = ipInCidr(clientIp, matchedNetwork.subnet) || clientIp === '127.0.0.1';
      } else {
        isIpAllowed = true;
      }

      if (isIpAllowed && connectionState === 'connected') {
        isAuthorizedWifi = true;
        verificationMethod = 'wifi_ssid_subnet';
      }
    }
  } else if (process.platform === 'darwin' && ssidRedacted && connectionState === 'connected') {
    matchedNetwork = authorizedList.find(w => {
      const ipMatches = (w.lockedIp && clientIp === w.lockedIp) ||
        (w.subnet && ipInCidr(clientIp, w.subnet));
      if (!ipMatches) return false;
      if (w.gateway) {
        return !!detectedGatewayIp && detectedGatewayIp === w.gateway;
      }
      return true;
    }) || null;

    if (matchedNetwork) {
      isAuthorizedWifi = true;
      verificationMethod = 'macos_wifi_subnet_gateway';
    }
  }

  // Fallback for host machine connected to a configured backup Wi-Fi / branch router matched by Public IP
  let matchedHostPublicIp = '';
  if (!isAuthorizedWifi && connectionState === 'connected' && cachedHostPublicIps.size > 0) {
    for (const hostPubIp of cachedHostPublicIps) {
      const backupMatch = authorizedList.find(w => w.publicIp && matchesIpPattern(hostPubIp, w.publicIp));
      if (backupMatch) {
        matchedNetwork = backupMatch;
        matchedHostPublicIp = hostPubIp;
        isAuthorizedWifi = true;
        verificationMethod = 'configured_backup_public_ip';
        break;
      }
    }
  }

  const requiredSsid = primaryNetwork?.ssid || process.env.PRIMARY_WIFI_SSID || 'Corporate Wi-Fi';
  const requiredIp = primaryNetwork?.lockedIp || process.env.PRIMARY_WIFI_IP || '';

  let message = '';
  if (isAuthorizedWifi && verificationMethod === 'configured_backup_public_ip') {
    message = `ยืนยันเครือข่ายสำเร็จผ่าน Wi-Fi "${matchedNetwork.ssid}" (${matchedNetwork.location || 'Wi-Fi สำรอง'}, Public IP: ${matchedHostPublicIp})`;
  } else if (isAuthorizedWifi && verificationMethod === 'macos_wifi_subnet_gateway') {
    message = `ยืนยันเครือข่ายบริษัทสำเร็จผ่าน Wi-Fi Subnet/Gateway (${wifiDevice || 'en0'}, IP: ${clientIp}, Gateway: ${detectedGatewayIp || matchedNetwork.gateway || '-'}) — ${matchedNetwork.ssid} (macOS ซ่อนชื่อ SSID)`;
  } else if (isAuthorizedWifi) {
    message = `เชื่อมต่อเครือข่ายหลักสำเร็จ: ${detectedSsid} (IP: ${clientIp})`;
  } else if (probeBlocked && process.platform === 'darwin') {
    message = `ไม่สามารถเรียกคำสั่งตรวจสอบ Wi-Fi ของ macOS (ipconfig/networksetup) ได้ (เซิร์ฟเวอร์อาจถูกรันใน Sandbox) — กรุณารัน node server.mjs นอก Sandbox (IP เครื่อง: ${clientIp})`;
  } else if (ssidRedacted && connectionState === 'connected') {
    message = `ไม่อนุญาตให้ลงเวลา: เชื่อมต่อเครือข่ายภายนอก (${wifiDevice || 'en0'}, IP: ${clientIp}, Gateway: ${detectedGatewayIp || '-'}) ไม่ตรงกับ Subnet/Gateway ของเครือข่ายบริษัทที่เปิดใช้งาน — ระบบบล็อกแบบ Fail-Closed`;
  } else if (!detectedSsid || connectionState !== 'connected') {
    message = `ไม่พบการเชื่อมต่อ Wi-Fi กรุณาเชื่อมต่อ Wi-Fi "${requiredSsid}" เพื่อลงเวลา`;
  } else {
    message = `ไม่อนุญาตให้ลงเวลา: เชื่อมต่ออยู่กับ Wi-Fi "${detectedSsid}" (IP: ${clientIp}) — ต้องเชื่อมต่อ Wi-Fi "${requiredSsid}" เท่านั้น`;
  }

  const resolvedCurrentSsid =
    (verificationMethod === 'macos_wifi_subnet_gateway' || verificationMethod === 'configured_backup_public_ip') && matchedNetwork
      ? matchedNetwork.ssid
      : (detectedSsid || (ssidRedacted ? 'เครือข่ายภายนอก (ไม่ได้รับอนุญาต)' : 'ไม่ได้เชื่อมต่อ Wi-Fi'));

  return {
    isAuthorizedWifi,
    currentSsid: resolvedCurrentSsid,
    bssid: detectedBssid || '-',
    clientIp,
    subnet: matchedNetwork?.subnet || primaryNetwork?.subnet || process.env.PRIMARY_WIFI_SUBNET || '0.0.0.0/0',
    gatewayIp: detectedGatewayIp || matchedNetwork?.gateway || primaryNetwork?.gateway || '-',
    connectionState,
    ssidRedacted,
    probeBlocked,
    verificationMethod,
    wifiInterface: wifiDevice || undefined,
    location: matchedNetwork?.location || 'ภายนอกเครือข่ายบริษัท (ไม่อนุญาต)',
    requiredSsid,
    requiredIp,
    message
  };
}

// -----------------------------------------------------------------------------
// Office Public Egress IP Cache (for Tailscale Funnel / Reverse Proxy Clients)
// -----------------------------------------------------------------------------
let cachedOfficePublicIps = new Set();
let cachedHostPublicIps = new Set();
let lastPublicIpSyncMs = 0;
let publicIpSyncPromise = null;
const PUBLIC_IP_TTL_MS = 60 * 1000;

function getIpv6Prefix64(ip) {
  if (!ip || !ip.includes(':')) return '';
  const clean = ip.split('%')[0].toLowerCase();
  const halves = clean.split('::');
  if (halves.length > 2) return '';
  const left = halves[0] ? halves[0].split(':').filter(Boolean) : [];
  const right = halves.length === 2 && halves[1] ? halves[1].split(':').filter(Boolean) : [];
  const missing = 8 - (left.length + right.length);
  if (missing < 0) return '';
  const full = [...left, ...Array(missing).fill('0'), ...right].map(h => h.padStart(4, '0'));
  if (full.length !== 8) return '';
  return full.slice(0, 4).join(':');
}

function normalizeIp(raw) {
  let ip = String(raw || '').trim();
  if (!ip) return '';
  // Strip IPv6 brackets and optional port (e.g. [2001:db8::1]:443 or 1.2.3.4:5555)
  if (ip.startsWith('[')) {
    const closeIdx = ip.indexOf(']');
    if (closeIdx > 1) ip = ip.slice(1, closeIdx);
  } else if (/^\d{1,3}(\.\d{1,3}){3}:\d+$/.test(ip)) {
    ip = ip.split(':')[0];
  }
  if (ip.startsWith('::ffff:')) ip = ip.slice(7);
  if (ip === '::1') ip = '127.0.0.1';
  return ip.toLowerCase();
}

function fetchPlainTextHttps(url, timeoutMs = 4000) {
  return new Promise((resolve) => {
    let settled = false;
    let req = null;
    const finish = (val) => {
      if (settled) return;
      settled = true;
      clearTimeout(hardTimer);
      resolve(val);
    };
    // Hard wall-clock timeout (Node https.get timeout only applies after TCP connect; DNS/sleep stalls need a real timer)
    const hardTimer = setTimeout(() => {
      try { if (req) req.destroy(); } catch (_) {}
      finish('');
    }, timeoutMs);
    hardTimer.unref?.();

    try {
      req = https.get(url, { timeout: timeoutMs }, (res) => {
        if (res.statusCode !== 200) {
          res.resume();
          finish('');
          return;
        }
        let data = '';
        res.setEncoding('utf8');
        res.on('data', (chunk) => {
          data += chunk;
          if (data.length > 256) {
            try { req.destroy(); } catch (_) {}
            finish('');
          }
        });
        res.on('end', () => finish(data.trim()));
        res.on('error', () => finish(''));
      });
      req.on('timeout', () => {
        try { req.destroy(); } catch (_) {}
        finish('');
      });
      req.on('error', () => finish(''));
    } catch (_) {
      finish('');
    }
  });
}

async function refreshOfficePublicIps(force = false) {
  const now = Date.now();
  if (!force && (now - lastPublicIpSyncMs < PUBLIC_IP_TTL_MS && cachedOfficePublicIps.size > 0)) {
    return;
  }
  if (publicIpSyncPromise) {
    return publicIpSyncPromise;
  }

  // Always defer via Promise.resolve().then(...) so publicIpSyncPromise is assigned BEFORE
  // any synchronous path can run finally(), preventing a permanently stuck resolved Promise.
  const task = Promise.resolve().then(async () => {
    try {
      const nextSet = new Set();
      const envIps = String(process.env.OFFICE_PUBLIC_IPS || process.env.OFFICE_PUBLIC_IP || '')
        .split(',')
        .map(s => normalizeIp(s))
        .filter(Boolean);
      for (const ip of envIps) nextSet.add(ip);

      // Always probe this host's current egress Public IP so configured backup Wi-Fi Public IPs
      // can authorize the host itself as well as proxied clients.
      const hostSet = new Set();
      const [ipv4, ipv64] = await Promise.all([
        fetchPlainTextHttps('https://api4.ipify.org'),
        fetchPlainTextHttps('https://api64.ipify.org')
      ]);
      const n4 = normalizeIp(ipv4);
      const n64 = normalizeIp(ipv64);
      if (n4 && n4 !== '127.0.0.1') hostSet.add(n4);
      if (n64 && n64 !== '127.0.0.1') hostSet.add(n64);

      if (hostSet.size === 0) {
        const [fb1, fb2] = await Promise.all([
          fetchPlainTextHttps('https://icanhazip.com'),
          fetchPlainTextHttps('https://checkip.amazonaws.com')
        ]);
        const nf1 = normalizeIp(fb1);
        const nf2 = normalizeIp(fb2);
        if (nf1 && nf1 !== '127.0.0.1') hostSet.add(nf1);
        if (nf2 && nf2 !== '127.0.0.1') hostSet.add(nf2);
      }
      if (hostSet.size > 0) {
        cachedHostPublicIps = hostSet;
      }

      // Only auto-trust this host's egress public IP when this host is connected to authorized corporate/backup Wi-Fi
      const liveHostNet = detectLiveWifi();
      if (liveHostNet && liveHostNet.isAuthorizedWifi === true) {
        for (const ip of hostSet) nextSet.add(ip);

        // Preserve previous valid cache on transient lookup failure instead of wiping it empty
        if (nextSet.size > 0) {
          const prevKey = [...cachedOfficePublicIps].sort().join(',');
          const nextKey = [...nextSet].sort().join(',');
          cachedOfficePublicIps = nextSet;
          lastPublicIpSyncMs = Date.now();
          if (prevKey !== nextKey) {
            console.log(`  Office Public IP: ${nextKey}`);
          }
        }
      } else {
        // Host is not currently on authorized Wi-Fi; clear auto-trusted IPs but set lastPublicIpSyncMs = 0
        // so the very next check after Wi-Fi reconnects/wakes from sleep refreshes immediately.
        cachedOfficePublicIps = nextSet;
        lastPublicIpSyncMs = 0;
      }
    } catch (_) {
      // Keep existing cache on transient network error
    }
  }).finally(() => {
    if (publicIpSyncPromise === task) {
      publicIpSyncPromise = null;
    }
  });

  publicIpSyncPromise = task;
  return task;
}

function getClientRequestContext(req) {
  const rawPeerIp = normalizeIp(req.socket?.remoteAddress || '127.0.0.1') || '127.0.0.1';
  const xff = String(req.headers['x-forwarded-for'] || '').trim();
  const cfIp = String(req.headers['cf-connecting-ip'] || '').trim();
  const xRealIp = String(req.headers['x-real-ip'] || '').trim();

  // Only trust proxy forwarding headers when the direct TCP peer is local loopback (Tailscale Funnel / Cloudflare Tunnel / Nginx)
  if (rawPeerIp === '127.0.0.1' && (xff || cfIp || xRealIp)) {
    let forwardedIp = '';
    if (cfIp) {
      forwardedIp = normalizeIp(cfIp);
    } else if (xff) {
      // Use the rightmost entry appended by our trusted local proxy (prevents client X-Forwarded-For spoofing)
      const parts = xff.split(',').map(p => normalizeIp(p)).filter(Boolean);
      forwardedIp = parts.length > 0 ? parts[parts.length - 1] : '';
    } else if (xRealIp) {
      forwardedIp = normalizeIp(xRealIp);
    }

    if (forwardedIp) {
      return {
        clientIp: forwardedIp,
        isProxied: true,
        rawPeerIp
      };
    }
  }

  return {
    clientIp: rawPeerIp,
    isProxied: false,
    rawPeerIp
  };
}

function isLocalHostInterfaceIp(clientIp) {
  const normalized = normalizeIp(clientIp);
  if (!normalized) return false;
  if (normalized === '127.0.0.1') return true;
  const interfaces = os.networkInterfaces();
  for (const addrs of Object.values(interfaces)) {
    if (!Array.isArray(addrs)) continue;
    for (const a of addrs) {
      if (normalizeIp(a.address) === normalized) return true;
    }
  }
  return false;
}

function isMatchingOfficePublicIp(clientIp) {
  const normalized = normalizeIp(clientIp);
  if (!normalized || normalized === '127.0.0.1') return false;
  if (Date.now() - lastPublicIpSyncMs >= PUBLIC_IP_TTL_MS) {
    refreshOfficePublicIps(false);
  }
  if (cachedOfficePublicIps.has(normalized)) return true;
  // Support IPv6 /64 prefix matching when both store host and client use IPv6 on the same router
  const clientV6Prefix = getIpv6Prefix64(normalized);
  if (clientV6Prefix) {
    for (const officeIp of cachedOfficePublicIps) {
      const officeV6Prefix = getIpv6Prefix64(officeIp);
      if (officeV6Prefix && officeV6Prefix === clientV6Prefix) return true;
    }
  }
  return false;
}

function detectNetworkForRequest(req) {
  const { clientIp: remoteIp, isProxied } = getClientRequestContext(req);
  const authorizedList = getAuthorizedWifiList().filter(w => w.isActive);
  const allowedSsids = authorizedList.map(w => String(w.ssid || '').trim()).filter(Boolean);
  const primaryNetwork = authorizedList.find(w => w.isPrimary) || authorizedList[0] || null;
  const requiredSsid = primaryNetwork?.ssid || process.env.PRIMARY_WIFI_SSID || 'Corporate Wi-Fi';
  const allowedSsidsLabel = allowedSsids.length > 0 ? allowedSsids.join(', ') : requiredSsid;
  const requiredIp = primaryNetwork?.lockedIp || process.env.PRIMARY_WIFI_IP || '';

  if ((!isProxied && remoteIp === '127.0.0.1') || (isProxied && isLocalHostInterfaceIp(remoteIp))) {
    return {
      ...detectLiveWifi(),
      allowedSsids
    };
  }

  const matchedNetwork = findMatchingActiveNetworkByIp(remoteIp, authorizedList);

  if (matchedNetwork) {
    const viaPublicIp = Boolean(matchedNetwork.publicIp && matchesIpPattern(remoteIp, matchedNetwork.publicIp));
    return {
      isAuthorizedWifi: true,
      currentSsid: matchedNetwork.ssid,
      bssid: matchedNetwork.bssid || '-',
      clientIp: remoteIp,
      subnet: matchedNetwork.subnet || primaryNetwork?.subnet || process.env.PRIMARY_WIFI_SUBNET || '0.0.0.0/0',
      gatewayIp: matchedNetwork.gateway || primaryNetwork?.gateway || '-',
      connectionState: 'connected',
      ssidRedacted: false,
      probeBlocked: false,
      verificationMethod: viaPublicIp ? 'configured_backup_public_ip' : 'corporate_lan_subnet',
      location: matchedNetwork.location || 'เครือข่ายบริษัท',
      requiredSsid,
      allowedSsids,
      requiredIp,
      message: viaPublicIp
        ? `ยืนยันเครือข่ายสำเร็จผ่าน Wi-Fi "${matchedNetwork.ssid}" (${matchedNetwork.location || 'Wi-Fi ที่อนุญาต'}, Public IP: ${remoteIp})`
        : `ยืนยันเครือข่ายบริษัทสำเร็จผ่าน Corporate LAN Subnet (${matchedNetwork.subnet || remoteIp}) — ${matchedNetwork.ssid} (IP: ${remoteIp})`
    };
  }

  if (isProxied && isMatchingOfficePublicIp(remoteIp)) {
    return {
      isAuthorizedWifi: true,
      currentSsid: requiredSsid,
      bssid: primaryNetwork?.bssid || '-',
      clientIp: remoteIp,
      subnet: primaryNetwork?.subnet || process.env.PRIMARY_WIFI_SUBNET || '0.0.0.0/0',
      gatewayIp: primaryNetwork?.gateway || '-',
      connectionState: 'connected',
      ssidRedacted: false,
      probeBlocked: false,
      verificationMethod: 'corporate_public_egress_ip',
      location: primaryNetwork?.location || 'เครือข่ายบริษัท',
      requiredSsid,
      allowedSsids,
      requiredIp,
      message: `ยืนยันเครือข่ายบริษัทสำเร็จผ่าน Wi-Fi ร้าน (${requiredSsid}, Public IP: ${remoteIp})`
    };
  }

  return {
    isAuthorizedWifi: false,
    currentSsid: 'เครือข่ายภายนอก (ไม่ได้รับอนุญาต)',
    bssid: '-',
    clientIp: remoteIp,
    subnet: primaryNetwork?.subnet || process.env.PRIMARY_WIFI_SUBNET || '0.0.0.0/0',
    gatewayIp: primaryNetwork?.gateway || '-',
    connectionState: 'unauthorized',
    ssidRedacted: false,
    probeBlocked: false,
    verificationMethod: isProxied ? 'fail_closed_proxy' : 'fail_closed',
    location: 'ภายนอกเครือข่ายบริษัท (ไม่ได้รับอนุญาต)',
    requiredSsid,
    allowedSsids,
    requiredIp,
    message: `ไม่อนุญาตให้ลงเวลา: เครือข่ายภายนอก (IP: ${remoteIp}) ไม่ตรงกับ Wi-Fi ที่อนุญาต (${allowedSsidsLabel})`
  };
}

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.webmanifest': 'application/manifest+json',
  '.apk': 'application/vnd.android.package-archive',
  '.mobileconfig': 'application/x-apple-aspen-config',
  '.zip': 'application/zip'
};

function getClientRemoteIp(req) {
  return getClientRequestContext(req).clientIp;
}

function isRequestFromOfficeLan(req, payload) {
  const { clientIp: remoteIp, isProxied } = getClientRequestContext(req);
  const authorizedList = getAuthorizedWifiList().filter(w => w.isActive);
  const allowedSsids = authorizedList.map(w => String(w.ssid || '').trim()).filter(Boolean);
  const primaryNetwork = authorizedList.find(w => w.isPrimary) || authorizedList[0] || null;
  const requiredSsid = primaryNetwork?.ssid || process.env.PRIMARY_WIFI_SSID || 'chitholebrewing';
  const allowedSsidsLabel = allowedSsids.length > 0 ? allowedSsids.join(', ') : requiredSsid;

  const rawClientSsid = String(payload?.wifi_ssid || '').trim();
  const hasExplicitSsid = !isPlaceholderSsid(rawClientSsid);
  const explicitSsidAllowed = !hasExplicitSsid ||
    authorizedList.some(w => w.ssid.toLowerCase() === rawClientSsid.toLowerCase());

  if ((!isProxied && remoteIp === '127.0.0.1') || (isProxied && isLocalHostInterfaceIp(remoteIp))) {
    const liveNet = detectLiveWifi();
    const allowed = liveNet.isAuthorizedWifi === true && explicitSsidAllowed;
    return {
      allowed,
      clientIp: liveNet.clientIp,
      ssid: hasExplicitSsid ? rawClientSsid : liveNet.currentSsid,
      verificationMethod: allowed ? liveNet.verificationMethod : 'fail_closed',
      message: allowed
        ? liveNet.message
        : (!explicitSsidAllowed
          ? `ไม่อนุญาตให้ลงเวลา: เชื่อมต่ออยู่กับ Wi-Fi "${rawClientSsid}" — ต้องเชื่อมต่อ Wi-Fi "${requiredSsid}" เท่านั้น`
          : liveNet.message)
    };
  }

  // Proxied (Tailscale Funnel / Reverse Proxy) or Non-loopback LAN client:
  // Validate strictly against active corporate LAN subnet OR live corporate Public Egress IP.
  // If client reports an explicit non-placeholder SSID (e.g. Flutter native mobile), it must ALSO match an active SSID.
  const matchedSubnetNet = findMatchingActiveNetworkByIp(remoteIp, authorizedList);
  const matchedByConfiguredPublicIp = Boolean(
    matchedSubnetNet && matchedSubnetNet.publicIp && matchesIpPattern(remoteIp, matchedSubnetNet.publicIp)
  );
  const matchedPublicIp = isProxied && isMatchingOfficePublicIp(remoteIp);
  const inOfficeNetwork = !!matchedSubnetNet || matchedPublicIp;
  const allowed = inOfficeNetwork && (explicitSsidAllowed || matchedByConfiguredPublicIp);
  const resolvedSsid = matchedByConfiguredPublicIp
    ? matchedSubnetNet.ssid
    : (hasExplicitSsid
      ? rawClientSsid
      : (matchedSubnetNet?.ssid || (matchedPublicIp ? requiredSsid : 'เครือข่ายภายนอก (ไม่ได้รับอนุญาต)')));

  return {
    allowed,
    clientIp: remoteIp,
    ssid: resolvedSsid,
    verificationMethod: allowed
      ? (matchedSubnetNet ? 'corporate_lan_subnet' : 'corporate_public_egress_ip')
      : (isProxied ? 'fail_closed_proxy' : 'fail_closed'),
    message: allowed
      ? (matchedSubnetNet
        ? `ยืนยันเครือข่ายบริษัทสำเร็จผ่าน Corporate LAN Subnet (${matchedSubnetNet.subnet || remoteIp}) — ${resolvedSsid} (IP: ${remoteIp})`
        : `ยืนยันเครือข่ายบริษัทสำเร็จผ่าน Wi-Fi ร้าน (${resolvedSsid}, Public IP: ${remoteIp})`)
      : (!inOfficeNetwork
        ? `ไม่อนุญาตให้ลงเวลา: เครือข่ายภายนอก (IP: ${remoteIp}) ไม่ตรงกับ Wi-Fi ที่อนุญาต (${allowedSsidsLabel})`
        : `ไม่อนุญาตให้ลงเวลา: เชื่อมต่ออยู่กับ Wi-Fi "${rawClientSsid}" — ต้องเชื่อมต่อ Wi-Fi ที่อนุญาต (${allowedSsidsLabel}) เท่านั้น (IP: ${remoteIp})`)
  };
}

const server = http.createServer((req, res) => {
  const parsedUrl = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
  let pathname;
  try {
    pathname = decodeURIComponent(parsedUrl.pathname);
  } catch (_) {
    res.writeHead(400, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end('Bad Request');
    return;
  }

  // CORS Headers for API endpoints
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, PUT, DELETE, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization, Idempotency-Key');

  if (req.method === 'OPTIONS') {
    res.writeHead(204);
    res.end();
    return;
  }

  // API Route: App Version Manifest (Public — In-App Auto-Updater for iOS PWA & Android APK)
  if (pathname === '/api/app/version' && req.method === 'GET') {
    const versionFile = path.join(ROOT, 'app_version.json');
    let manifest = {
      version: '1.0.1',
      buildNumber: 2,
      changelog: '',
      androidApkUrl: '/downloads/CHITHOLE-v1.0.0.apk',
      forceUpdate: false
    };
    try {
      if (fs.existsSync(versionFile)) {
        const parsed = JSON.parse(fs.readFileSync(versionFile, 'utf8'));
        if (parsed && typeof parsed === 'object') {
          manifest = { ...manifest, ...parsed };
        }
      }
    } catch (e) {
      console.error('Error reading app_version.json:', e.message);
    }
    let androidApkSizeBytes = 0;
    try {
      const apkRel = String(manifest.androidApkUrl || '/downloads/CHITHOLE-v1.0.0.apk').replace(/^\/+/, '');
      const apkAbs = path.resolve(ROOT, apkRel);
      if (apkAbs.startsWith(ROOT + path.sep) && fs.existsSync(apkAbs)) {
        androidApkSizeBytes = fs.statSync(apkAbs).size;
      }
    } catch (_) {}
    const ua = String(req.headers['user-agent'] || '');
    const isFlutterAndroid = /^Dart\//i.test(ua);
    const effectiveVersion = (isFlutterAndroid && manifest.androidVersion) ? manifest.androidVersion : manifest.version;
    const effectiveBuild = (isFlutterAndroid && Number.isFinite(Number(manifest.androidBuildNumber)))
      ? Number(manifest.androidBuildNumber)
      : manifest.buildNumber;
    sendJson(res, 200, {
      ...manifest,
      version: effectiveVersion,
      buildNumber: effectiveBuild,
      androidApkSizeBytes,
      serverTime: new Date().toISOString()
    });
    return;
  }

  // API Route: Authentication Login (Public — Admin & Employee)
  if (pathname === '/api/auth/login' && req.method === 'POST') {
    let body = '';
    req.on('data', chunk => { body += chunk; });
    req.on('end', () => {
      try {
        const { username = '', password = '' } = JSON.parse(body || '{}');
        const userTrim = String(username).trim();
        const passTrim = String(password).trim();
        const userLower = userTrim.toLowerCase();

        if (!userTrim || !passTrim) {
          sendJson(res, 400, { success: false, message: 'กรุณากรอกชื่อผู้ใช้และรหัสผ่านให้ครบถ้วน' });
          return;
        }

        const users = getUsersList();
        const employees = readJsonFile(EMPLOYEES_FILE, []);

        // Unified Login: 1) Check database/users.json (Admin, HR & User accounts)
        const matchedUserIdx = users.findIndex(u =>
          (u.username && String(u.username).trim().toLowerCase() === userLower) ||
          (u.email && String(u.email).trim().toLowerCase() === userLower) ||
          (u.empCode && String(u.empCode).trim().toLowerCase() === userLower)
        );

        if (matchedUserIdx !== -1) {
          const matchedUser = users[matchedUserIdx];
          if (matchedUser.status === 'suspended') {
            sendJson(res, 403, { success: false, message: 'บัญชีผู้ใช้นี้ถูกระงับการใช้งาน' });
            return;
          }

          const passResult = verifyPassword(passTrim, matchedUser.password);
          const envAdminPass = process.env.ADMIN_PASSWORD;
          const matchedEnvPass =
            !passResult.valid &&
            matchedUser.role === 'admin' &&
            matchedUser.username &&
            matchedUser.username.toLowerCase() === 'admin' &&
            envAdminPass &&
            safeCompareStrings(passTrim, envAdminPass);

          if (!passResult.valid && !matchedEnvPass) {
            sendJson(res, 401, { success: false, message: 'ชื่อผู้ใช้หรือรหัสผ่านไม่ถูกต้อง' });
            return;
          }

          if (passResult.needsRehash) {
            users[matchedUserIdx] = { ...matchedUser, password: hashPassword(passTrim) };
            writeJsonFile(USERS_FILE, users);
          }

          const publicUser = buildPublicUserFromUserRecord(matchedUser);
          const { token, expiresAt } = signAuthToken(publicUser);
          sendJson(res, 200, { success: true, token, expiresAt, user: publicUser });
          return;
        }

        // Unified Login: 2) Check database/employees.json (Employee accounts)
        const matchedEmpIdx = employees.findIndex(e =>
          (e.code && String(e.code).trim().toLowerCase() === userLower) ||
          (e.email && String(e.email).trim().toLowerCase() === userLower)
        );

        if (matchedEmpIdx !== -1) {
          const matchedEmp = employees[matchedEmpIdx];
          if (matchedEmp.status === 'suspended' || matchedEmp.status === 'inactive') {
            sendJson(res, 403, { success: false, message: 'บัญชีพนักงานนี้ถูกระงับการใช้งาน' });
            return;
          }

          const storedEmpPass = (matchedEmp.password && String(matchedEmp.password).trim())
            ? String(matchedEmp.password).trim()
            : matchedEmp.code;

          const passResult = verifyPassword(passTrim, storedEmpPass);
          if (!passResult.valid) {
            sendJson(res, 401, { success: false, message: 'ชื่อผู้ใช้หรือรหัสผ่านไม่ถูกต้อง' });
            return;
          }

          if (passResult.needsRehash || !isScryptHash(matchedEmp.password)) {
            employees[matchedEmpIdx] = { ...matchedEmp, password: hashPassword(passTrim) };
            writeJsonFile(EMPLOYEES_FILE, employees);
          }

          const publicUser = buildPublicUserFromEmployeeRecord(matchedEmp);
          const { token, expiresAt } = signAuthToken(publicUser);
          sendJson(res, 200, { success: true, token, expiresAt, user: publicUser });
          return;
        }

        sendJson(res, 401, {
          success: false,
          message: 'ชื่อผู้ใช้หรือรหัสผ่านไม่ถูกต้อง'
        });
      } catch (e) {
        sendJson(res, 400, { success: false, message: e.message });
      }
    });
    return;
  }

  // API Route: Validate Current Session (Authenticated)
  if (pathname === '/api/auth/me' && req.method === 'GET') {
    const auth = requireAuth(req, res);
    if (!auth) return;
    sendJson(res, 200, { success: true, user: auth.user });
    return;
  }

  // API Route: Get Working Time Settings (Authenticated)
  if (pathname === '/api/settings' && req.method === 'GET') {
    const auth = requireAuth(req, res);
    if (!auth) return;
    const settings = getSettings();
    sendJson(res, 200, settings, true);
    return;
  }

  // API Route: Save / Update Working Time Settings (Admin only)
  if (pathname === '/api/settings' && (req.method === 'POST' || req.method === 'PUT')) {
    const auth = requireAdmin(req, res);
    if (!auth) return;
    let body = '';
    req.on('data', chunk => { body += chunk; });
    req.on('end', () => {
      try {
        const data = JSON.parse(body || '{}');
        const current = getSettings();
        const updated = {
          shiftStartTime: /^\d{2}:\d{2}$/.test(String(data.shiftStartTime || '')) ? String(data.shiftStartTime) : current.shiftStartTime,
          shiftEndTime: /^\d{2}:\d{2}$/.test(String(data.shiftEndTime || '')) ? String(data.shiftEndTime) : current.shiftEndTime,
          otStartTime: /^\d{2}:\d{2}$/.test(String(data.otStartTime || '')) ? String(data.otStartTime) : (current.otStartTime || current.shiftEndTime || '00:30'),
          otStepMinutes: data.otStepMinutes !== undefined
            ? Math.max(15, parseInt(data.otStepMinutes, 10) || 30)
            : (current.otStepMinutes || 30),
          autoCheckoutTime: /^\d{2}:\d{2}$/.test(String(data.autoCheckoutTime || ''))
            ? String(data.autoCheckoutTime)
            : (current.autoCheckoutTime || '05:00'),
          gracePeriodMinutes: data.gracePeriodMinutes !== undefined
            ? Math.max(0, parseInt(data.gracePeriodMinutes, 10) || 0)
            : current.gracePeriodMinutes,
          workDays: Array.isArray(data.workDays) ? data.workDays.map(String) : current.workDays,
          requireWifiStrict: typeof data.requireWifiStrict === 'boolean' ? data.requireWifiStrict : current.requireWifiStrict
        };
        writeJsonFile(SETTINGS_FILE, updated);
        sendJson(res, 200, { success: true, settings: updated, message: 'บันทึกการตั้งค่าเวลาทำงานสำเร็จ' });
      } catch (e) {
        sendJson(res, 400, { success: false, message: e.message });
      }
    });
    return;
  }

  // API Route: Get Users & Permissions (Admin only, sanitized)
  if (pathname === '/api/users' && req.method === 'GET') {
    const auth = requireAdmin(req, res);
    if (!auth) return;
    const users = getUsersList().map(sanitizeUser);
    sendJson(res, 200, users, true);
    return;
  }

  // API Route: Create User Account (Admin only)
  if (pathname === '/api/users' && req.method === 'POST') {
    const auth = requireAdmin(req, res);
    if (!auth) return;
    let body = '';
    req.on('data', chunk => { body += chunk; });
    req.on('end', () => {
      try {
        const data = JSON.parse(body || '{}');
        const username = String(data.username || '').trim();
        if (!username) {
          sendJson(res, 400, { success: false, message: 'กรุณาระบุชื่อผู้ใช้ (username)' });
          return;
        }
        const users = getUsersList();
        if (users.some(u => u.username.toLowerCase() === username.toLowerCase())) {
          sendJson(res, 409, { success: false, message: `ชื่อผู้ใช้ "${username}" มีอยู่ในระบบแล้ว` });
          return;
        }
        const role = data.role === 'admin' ? 'admin' : 'employee';
        const status = data.status === 'suspended' ? 'suspended' : 'active';
        const deptId = Number(data.departmentId ?? data.deptId) || 1;
        const rawPass = String(data.password || '').trim() || username;
        const newUser = {
          id: typeof data.id === 'number' ? data.id : Date.now(),
          username,
          password: isScryptHash(rawPass) ? rawPass : hashPassword(rawPass),
          empCode: String(data.empCode || '').trim() || username.toUpperCase(),
          nameTh: String(data.nameTh || '').trim() || username,
          nameEn: String(data.nameEn || '').trim() || String(data.nameTh || username).trim(),
          role,
          departmentId: deptId,
          departmentName: data.departmentName || (role === 'admin' ? 'ฝ่ายบริหารระบบ' : (DEPT_NAMES[deptId] || 'พนักงานประจำ')),
          position: data.position || (role === 'admin' ? 'System Administrator' : 'พนักงาน'),
          email: String(data.email || '').trim(),
          status,
          createdAt: getLocalISODate()
        };
        users.push(newUser);
        writeJsonFile(USERS_FILE, users);
        sendJson(res, 201, { success: true, user: sanitizeUser(newUser) });
      } catch (e) {
        sendJson(res, 400, { success: false, message: e.message });
      }
    });
    return;
  }

  // API Route: Update User Account (Admin only)
  if (pathname.startsWith('/api/users/') && req.method === 'PUT') {
    const auth = requireAdmin(req, res);
    if (!auth) return;
    const id = parseInt(pathname.split('/').pop(), 10);
    let body = '';
    req.on('data', chunk => { body += chunk; });
    req.on('end', () => {
      try {
        const data = JSON.parse(body || '{}');
        const users = getUsersList();
        const idx = users.findIndex(u => u.id === id);
        if (idx === -1) {
          sendJson(res, 404, { success: false, message: 'ไม่พบบัญชีผู้ใช้' });
          return;
        }
        const nextUsername = data.username !== undefined ? String(data.username).trim() : users[idx].username;
        if (!nextUsername) {
          sendJson(res, 400, { success: false, message: 'ชื่อผู้ใช้ไม่สามารถเป็นค่าว่างได้' });
          return;
        }
        if (users.some((u, i) => i !== idx && u.username.toLowerCase() === nextUsername.toLowerCase())) {
          sendJson(res, 409, { success: false, message: `ชื่อผู้ใช้ "${nextUsername}" มีอยู่ในระบบแล้ว` });
          return;
        }
        const nextRole = data.role !== undefined ? (data.role === 'admin' ? 'admin' : 'employee') : users[idx].role;
        const nextStatus = data.status !== undefined ? (data.status === 'suspended' ? 'suspended' : 'active') : users[idx].status;
        const nextDeptId = data.departmentId !== undefined ? Number(data.departmentId) : users[idx].departmentId;
        const incomingPass = data.password !== undefined ? String(data.password).trim() : '';
        const nextPassword = incomingPass
          ? (isScryptHash(incomingPass) ? incomingPass : hashPassword(incomingPass))
          : users[idx].password;

        users[idx] = {
          ...users[idx],
          username: nextUsername,
          password: nextPassword,
          empCode: data.empCode !== undefined ? String(data.empCode).trim() : users[idx].empCode,
          nameTh: data.nameTh !== undefined ? String(data.nameTh).trim() : users[idx].nameTh,
          nameEn: data.nameEn !== undefined ? String(data.nameEn).trim() : users[idx].nameEn,
          role: nextRole,
          departmentId: nextDeptId,
          departmentName: data.departmentName !== undefined ? data.departmentName : users[idx].departmentName,
          position: data.position !== undefined ? data.position : users[idx].position,
          email: data.email !== undefined ? String(data.email).trim() : users[idx].email,
          status: nextStatus
        };
        writeJsonFile(USERS_FILE, users);
        sendJson(res, 200, { success: true, user: sanitizeUser(users[idx]) });
      } catch (e) {
        sendJson(res, 400, { success: false, message: e.message });
      }
    });
    return;
  }

  // API Route: Delete User Account (Admin only)
  if (pathname.startsWith('/api/users/') && req.method === 'DELETE') {
    const auth = requireAdmin(req, res);
    if (!auth) return;
    const id = parseInt(pathname.split('/').pop(), 10);
    const users = getUsersList();
    const target = users.find(u => u.id === id);
    if (!target) {
      sendJson(res, 404, { success: false, message: 'ไม่พบบัญชีผู้ใช้' });
      return;
    }
    if (target.id === 1 || target.username.toLowerCase() === 'admin') {
      sendJson(res, 400, { success: false, message: 'ไม่สามารถลบบัญชีผู้ดูแลระบบหลักได้' });
      return;
    }
    const nextUsers = users.filter(u => u.id !== id);
    writeJsonFile(USERS_FILE, nextUsers);
    sendJson(res, 200, { success: true, deleted: true });
    return;
  }

  // API Route: Server Time (Public — GMT+7 Asia/Bangkok)
  if (pathname === '/api/time' && req.method === 'GET') {
    const now = getTrueNow();
    sendJson(res, 200, {
      timezone: TIMEZONE,
      offset: 'GMT+7',
      source: clockSource,
      date: getLocalISODate(now),
      time: getLocalTimeString(now),
      timestamp: now.getTime()
    });
    return;
  }

  // API Route: Live Network Detection (Public — evaluates requesting client's LAN IP or local host Wi-Fi)
  if (pathname === '/api/network/detect' && req.method === 'GET') {
    const forceRefresh = parsedUrl.searchParams.get('force') === '1';
    const needsSync = forceRefresh || cachedOfficePublicIps.size === 0 || (Date.now() - lastPublicIpSyncMs >= PUBLIC_IP_TTL_MS);
    const respondDetect = () => {
      const result = detectNetworkForRequest(req);
      // Force Connection: close so iOS Safari / Tailscale Funnel drops any stale keep-alive socket from a previous Wi-Fi/cellular interface
      res.writeHead(200, {
        'Content-Type': 'application/json; charset=utf-8',
        'Cache-Control': 'no-store, no-cache, must-revalidate, proxy-revalidate',
        'Pragma': 'no-cache',
        'Expires': '0',
        'Connection': 'close'
      });
      res.end(JSON.stringify(result, null, 2));
    };
    if (needsSync) {
      refreshOfficePublicIps(forceRefresh).finally(respondDetect);
    } else {
      respondDetect();
    }
    return;
  }

  // API Route: Get Authorized Wi-Fi Networks (Authenticated)
  if (pathname === '/api/wifi/networks' && req.method === 'GET') {
    const auth = requireAuth(req, res);
    if (!auth) return;
    const networks = getAuthorizedWifiList();
    sendJson(res, 200, networks, true);
    return;
  }

  // API Route: Save / Update Authorized Wi-Fi Networks (Admin only, primary network protected)
  if (pathname === '/api/wifi/networks' && req.method === 'POST') {
    const auth = requireAdmin(req, res);
    if (!auth) return;
    let body = '';
    req.on('data', chunk => { body += chunk; });
    req.on('end', () => {
      try {
        const payload = JSON.parse(body);
        if (!Array.isArray(payload)) {
          sendJson(res, 400, { success: false, message: 'Invalid payload format' });
          return;
        }
        const existingList = getAuthorizedWifiList();
        const existingPrimary = existingList.find(w => w.isPrimary) ||
          existingList.find(w => String(w.ssid || '').toLowerCase() === 'chitholebrewing');
        if (existingPrimary) {
          const primaryStillPresent = payload.some(w =>
            w && (
              (w.id !== undefined && w.id === existingPrimary.id) ||
              (w.ssid && String(w.ssid).toLowerCase() === String(existingPrimary.ssid).toLowerCase())
            )
          );
          if (!primaryStillPresent) {
            sendJson(res, 400, { success: false, message: `ไม่สามารถลบเครือข่าย Wi-Fi หลัก (${existingPrimary.ssid}) ออกจากระบบได้` });
            return;
          }
        }
        saveAuthorizedWifiList(payload);
        sendJson(res, 200, { success: true, message: 'บันทึกรายการ Wi-Fi สำเร็จ' });
      } catch (e) {
        sendJson(res, 400, { success: false, message: e.message });
      }
    });
    return;
  }

  // API Route: Get Employees (Admin only, sanitized)
  if (pathname === '/api/employees' && req.method === 'GET') {
    const auth = requireAdmin(req, res);
    if (!auth) return;
    const employees = readJsonFile(EMPLOYEES_FILE, []).map(sanitizeEmployee);
    sendJson(res, 200, employees, true);
    return;
  }

  // API Route: Add Employee (Admin only)
  if (pathname === '/api/employees' && req.method === 'POST') {
    const auth = requireAdmin(req, res);
    if (!auth) return;
    let body = '';
    req.on('data', chunk => { body += chunk; });
    req.on('end', () => {
      try {
        const data = JSON.parse(body);
        const employees = readJsonFile(EMPLOYEES_FILE, []);
        const code = String(data.code || '').trim() || `WT-${String(employees.length + 1).padStart(3, '0')}`;
        const rawPass = String(data.password || '').trim() || code;
        const newEmployee = {
          id: typeof data.id === 'number' ? data.id : Date.now(),
          code,
          nameTh: data.nameTh || '',
          nameEn: data.nameEn || '',
          deptId: Number(data.deptId) || 1,
          position: data.position || 'พนักงาน',
          email: data.email || '',
          password: isScryptHash(rawPass) ? rawPass : hashPassword(rawPass),
          phone: String(data.phone || '').trim(),
          status: data.status || 'active',
          joinDate: data.joinDate || getLocalISODate()
        };
        employees.push(newEmployee);
        writeJsonFile(EMPLOYEES_FILE, employees);
        sendJson(res, 201, { success: true, employee: sanitizeEmployee(newEmployee) });
      } catch (e) {
        sendJson(res, 400, { success: false, message: e.message });
      }
    });
    return;
  }

  // API Route: Update Employee (Admin only)
  if (pathname.startsWith('/api/employees/') && req.method === 'PUT') {
    const auth = requireAdmin(req, res);
    if (!auth) return;
    const id = parseInt(pathname.split('/').pop(), 10);
    let body = '';
    req.on('data', chunk => { body += chunk; });
    req.on('end', () => {
      try {
        const data = JSON.parse(body);
        const employees = readJsonFile(EMPLOYEES_FILE, []);
        const idx = employees.findIndex(e => e.id === id);
        if (idx === -1) {
          sendJson(res, 404, { success: false, message: 'ไม่พบข้อมูลพนักงาน' });
          return;
        }
        const nextCode = data.code ? String(data.code).trim() : employees[idx].code;
        const incomingPass = data.password !== undefined ? String(data.password).trim() : '';
        const existingPass = employees[idx].password && String(employees[idx].password).trim();
        const nextPassword = incomingPass
          ? (isScryptHash(incomingPass) ? incomingPass : hashPassword(incomingPass))
          : (existingPass || hashPassword(nextCode));

        employees[idx] = {
          ...employees[idx],
          code: nextCode,
          nameTh: data.nameTh || employees[idx].nameTh,
          nameEn: data.nameEn !== undefined ? data.nameEn : employees[idx].nameEn,
          deptId: data.deptId !== undefined ? Number(data.deptId) : employees[idx].deptId,
          position: data.position || employees[idx].position,
          email: data.email !== undefined ? data.email : employees[idx].email,
          phone: data.phone !== undefined ? String(data.phone || '').trim() : employees[idx].phone,
          status: data.status !== undefined ? data.status : (employees[idx].status || 'active'),
          joinDate: data.joinDate !== undefined ? data.joinDate : employees[idx].joinDate,
          password: nextPassword
        };
        writeJsonFile(EMPLOYEES_FILE, employees);
        sendJson(res, 200, { success: true, employee: sanitizeEmployee(employees[idx]) });
      } catch (e) {
        sendJson(res, 400, { success: false, message: e.message });
      }
    });
    return;
  }

  // API Route: Delete Employee (Admin only)
  if (pathname.startsWith('/api/employees/') && req.method === 'DELETE') {
    const auth = requireAdmin(req, res);
    if (!auth) return;
    const id = parseInt(pathname.split('/').pop(), 10);
    let employees = readJsonFile(EMPLOYEES_FILE, []);
    const initialLen = employees.length;
    employees = employees.filter(e => e.id !== id);
    writeJsonFile(EMPLOYEES_FILE, employees);
    sendJson(res, 200, { success: true, deleted: employees.length < initialLen });
    return;
  }

  // API Route: Get Attendance Records (Authenticated; employees scoped to own empCode)
  if (pathname === '/api/attendance' && req.method === 'GET') {
    const auth = requireAuth(req, res);
    if (!auth) return;
    autoCloseExpiredSessions();
    let records = readJsonFile(ATTENDANCE_FILE, []).map(enrichAttendanceRecord);
    const dateFilter = (parsedUrl.searchParams.get('date') || '').trim();
    const monthFilter = (parsedUrl.searchParams.get('month') || '').trim();
    const empCodeFilter = auth.user.role === 'admin'
      ? (parsedUrl.searchParams.get('empCode') || '').trim()
      : String(auth.user.empCode || '').trim();

    if (dateFilter) {
      records = records.filter(r => r.date === dateFilter);
    } else if (monthFilter) {
      records = records.filter(r => r.date && r.date.startsWith(monthFilter));
    }
    if (empCodeFilter) {
      records = records.filter(r => r.empCode && r.empCode.toLowerCase() === empCodeFilter.toLowerCase());
    }

    sendJson(res, 200, records, true);
    return;
  }

  // API Route: Summary Reports (Admin only, supports optional ?month=YYYY-MM)
  if (pathname === '/api/reports/summary' && req.method === 'GET') {
    const auth = requireAdmin(req, res);
    if (!auth) return;
    autoCloseExpiredSessions();
    const monthFilter = (parsedUrl.searchParams.get('month') || '').trim();
    const employees = readJsonFile(EMPLOYEES_FILE, []);
    const users = getUsersList();
    let records = readJsonFile(ATTENDANCE_FILE, []).map(enrichAttendanceRecord);

    if (monthFilter) {
      records = records.filter(r => r.date && r.date.startsWith(monthFilter));
    }

    const summaryMap = new Map();

    // Seed with all real employees so 0-day employees still appear in summary
    for (const emp of employees) {
      if (!emp.code) continue;
      summaryMap.set(emp.code, {
        empCode: emp.code,
        nameTh: emp.nameTh || emp.code,
        deptId: Number(emp.deptId) || 1,
        totalDays: 0,
        normalDays: 0,
        lateDays: 0,
        totalSessions: 0,
        totalLateMinutes: 0,
        totalLateText: formatLateMinutesThai(0),
        totalWorkMinutes: 0,
        totalWorkText: formatWorkDuration(0)
      });
    }

    for (const rec of records) {
      const code = rec.empCode || 'UNKNOWN';
      if (!summaryMap.has(code)) {
        const matchedUser = users.find(u => u.empCode === code || u.username === code);
        summaryMap.set(code, {
          empCode: code,
          nameTh: matchedUser?.nameTh || code,
          deptId: Number(matchedUser?.departmentId) || 1,
          totalDays: 0,
          normalDays: 0,
          lateDays: 0,
          totalSessions: 0,
          totalLateMinutes: 0,
          totalLateText: formatLateMinutesThai(0),
          totalWorkMinutes: 0,
          totalWorkText: formatWorkDuration(0)
        });
      }
      const entry = summaryMap.get(code);
      entry.totalDays += 1;
      entry.totalSessions += Math.max(0, Number(rec.sessionCount) || 0);
      if (rec.status === 'late') {
        entry.lateDays += 1;
      } else {
        entry.normalDays += 1;
      }
      entry.totalLateMinutes += Math.max(0, Number(rec.lateMinutes) || 0);
      entry.totalWorkMinutes += Math.max(0, Number(rec.workMinutes) || 0);
    }

    const summary = Array.from(summaryMap.values()).map(item => ({
      ...item,
      totalLateText: formatLateMinutesThai(item.totalLateMinutes),
      totalWorkText: formatWorkDuration(item.totalWorkMinutes)
    }));

    sendJson(res, 200, {
      month: monthFilter || 'all',
      summary
    }, true);
    return;
  }

  // API Route: Check-in (Multi-Session Daily Rounds + Auth + Strict Server-side Wi-Fi & Late Enforcement)
  if (pathname === '/api/attendance/checkin' && req.method === 'POST') {
    const auth = requireAuth(req, res);
    if (!auth) return;
    let body = '';
    req.on('data', chunk => { body += chunk; });
    req.on('end', async () => {
      try {
        const payload = JSON.parse(body || '{}');
        if (cachedOfficePublicIps.size === 0 || (Date.now() - lastPublicIpSyncMs >= PUBLIC_IP_TTL_MS)) {
          await refreshOfficePublicIps(false);
        }
        const now = getTrueNow();
        const today = getLocalISODate(now);
        const nowTime = getLocalTimeString(now);

        const empCode = auth.user.role === 'admin'
          ? (String(payload.empCode || '').trim() || auth.user.empCode)
          : auth.user.empCode;

        const netCheck = isRequestFromOfficeLan(req, payload);
        if (!netCheck.allowed) {
          const logs = readJsonFile(ATTENDANCE_LOGS_FILE, []);
          logs.unshift({
            id: Date.now(),
            empCode,
            date: today,
            action: 'check_in',
            status: 'rejected_wifi',
            ip: netCheck.clientIp,
            network: netCheck.ssid,
            time: nowTime,
            reason: netCheck.message
          });
          writeJsonFile(ATTENDANCE_LOGS_FILE, logs);

          sendJson(res, 403, {
            success: false,
            isAuthorizedWifi: false,
            message: netCheck.message
          });
          return;
        }

        const settings = getSettings();
        const shiftStartMin = parseTimeToMinutes(settings.shiftStartTime, 9 * 60);
        const graceMin = Math.max(0, Number(settings.gracePeriodMinutes) || 0);
        const graceLimitMin = shiftStartMin + graceMin;

        autoCloseExpiredSessions(now);
        const attendance = readJsonFile(ATTENDANCE_FILE, []);
        const logs = readJsonFile(ATTENDANCE_LOGS_FILE, []);

        const existingIdx = attendance.findIndex(r => r.empCode === empCode && r.date === today);
        let updatedRecord;
        let newSession;
        let round = 1;

        if (existingIdx !== -1) {
          const existing = enrichAttendanceRecord(attendance[existingIdx]);
          if (existing.hasOpenSession) {
            sendJson(res, 400, {
              success: false,
              message: 'คุณลงเวลาเข้างานรอบปัจจุบันไว้แล้ว กรุณาลงเวลาออกงานก่อนเริ่มรอบใหม่'
            });
            return;
          }

          round = existing.sessions.length + 1;
          newSession = {
            round,
            checkIn: nowTime,
            checkInDate: today,
            checkOut: null,
            workMinutes: 0,
            workDurationText: formatWorkDuration(0),
            verifiedIp: netCheck.clientIp,
            wifiSsid: netCheck.ssid
          };
          existing.sessions.push(newSession);
          existing.verifiedIp = netCheck.clientIp;
          existing.wifiSsid = netCheck.ssid;
          updatedRecord = enrichAttendanceRecord(existing);
          attendance[existingIdx] = updatedRecord;
        } else {
          // Always compute Round 1 status and lateMinutes server-side (ignore client-supplied values)
          const parts = getBangkokParts(now);
          const currentMin = Number(parts.hour) * 60 + Number(parts.minute);
          const computedStatus = currentMin > graceLimitMin ? 'late' : 'normal';
          const computedLate = currentMin > graceLimitMin ? (currentMin - shiftStartMin) : 0;

          round = 1;
          newSession = {
            round: 1,
            checkIn: nowTime,
            checkInDate: today,
            checkOut: null,
            workMinutes: 0,
            workDurationText: formatWorkDuration(0),
            verifiedIp: netCheck.clientIp,
            wifiSsid: netCheck.ssid
          };
          updatedRecord = enrichAttendanceRecord({
            id: Date.now(),
            empCode,
            date: today,
            checkIn: nowTime,
            checkOut: null,
            checkOutDate: null,
            status: computedStatus,
            lateMinutes: computedLate,
            sessions: [newSession],
            verifiedIp: netCheck.clientIp,
            wifiSsid: netCheck.ssid
          });
          attendance.unshift(updatedRecord);
        }

        const action = round > 1 ? 'check_in_round' : 'check_in';
        const isNewRound = round > 1;
        const activeSession = updatedRecord.sessions[updatedRecord.sessions.length - 1];

        logs.unshift({
          id: Date.now(),
          empCode,
          date: today,
          action,
          round,
          status: 'verified',
          ip: netCheck.clientIp,
          network: netCheck.ssid,
          time: nowTime
        });

        writeJsonFile(ATTENDANCE_FILE, attendance);
        writeJsonFile(ATTENDANCE_LOGS_FILE, logs);

        sendJson(res, 200, {
          success: true,
          action,
          round,
          isNewRound,
          session: activeSession,
          record: updatedRecord,
          network: netCheck
        });
      } catch (e) {
        sendJson(res, 400, { success: false, message: e.message });
      }
    });
    return;
  }

  // API Route: Check-out (Closes Active Open Session & Sums Cumulative Daily Duration + Overnight Support)
  if (pathname === '/api/attendance/checkout' && req.method === 'POST') {
    const auth = requireAuth(req, res);
    if (!auth) return;
    let body = '';
    req.on('data', chunk => { body += chunk; });
    req.on('end', async () => {
      try {
        const payload = JSON.parse(body || '{}');
        if (cachedOfficePublicIps.size === 0 || (Date.now() - lastPublicIpSyncMs >= PUBLIC_IP_TTL_MS)) {
          await refreshOfficePublicIps(false);
        }
        const now = getTrueNow();
        const today = getLocalISODate(now);
        const nowTime = getLocalTimeString(now);

        const empCode = auth.user.role === 'admin'
          ? (String(payload.empCode || '').trim() || auth.user.empCode)
          : auth.user.empCode;

        const netCheck = isRequestFromOfficeLan(req, payload);
        if (!netCheck.allowed) {
          const logs = readJsonFile(ATTENDANCE_LOGS_FILE, []);
          logs.unshift({
            id: Date.now(),
            empCode,
            date: today,
            action: 'check_out',
            status: 'rejected_wifi',
            ip: netCheck.clientIp,
            network: netCheck.ssid,
            time: nowTime,
            reason: netCheck.message
          });
          writeJsonFile(ATTENDANCE_LOGS_FILE, logs);

          sendJson(res, 403, {
            success: false,
            isAuthorizedWifi: false,
            message: netCheck.message
          });
          return;
        }

        autoCloseExpiredSessions(now);
        const attendance = readJsonFile(ATTENDANCE_FILE, []);
        const logs = readJsonFile(ATTENDANCE_LOGS_FILE, []);

        // 1) Look for an open session on today's record
        let targetIdx = attendance.findIndex(r =>
          r.empCode === empCode && r.date === today && enrichAttendanceRecord(r).hasOpenSession
        );

        // 2) Overnight shift support: if no open session today, look for yesterday's open session
        if (targetIdx === -1) {
          const yesterday = getPreviousLocalISODate(now);
          targetIdx = attendance.findIndex(r =>
            r.empCode === empCode && r.date === yesterday && enrichAttendanceRecord(r).hasOpenSession
          );
        }

        if (targetIdx === -1) {
          sendJson(res, 400, {
            success: false,
            message: 'ยังไม่ได้ลงเวลาเข้างานในรอบปัจจุบัน กรุณาลงเวลาเข้างานก่อน'
          });
          return;
        }

        const existing = enrichAttendanceRecord(attendance[targetIdx]);
        const openSession = existing.sessions[existing.sessions.length - 1];
        openSession.checkOut = nowTime;
        openSession.checkOutDate = today;
        openSession.verifiedIp = netCheck.clientIp;
        openSession.wifiSsid = netCheck.ssid;
        openSession.workMinutes = computeSessionWorkMinutes(openSession, existing.date);
        openSession.workDurationText = formatWorkDuration(openSession.workMinutes);

        existing.checkOutDate = today;
        existing.verifiedIp = netCheck.clientIp;
        existing.wifiSsid = netCheck.ssid;

        const updatedRecord = enrichAttendanceRecord(existing);
        attendance[targetIdx] = updatedRecord;

        const closedSession = updatedRecord.sessions[updatedRecord.sessions.length - 1];
        const round = closedSession.round;

        const logEntry = {
          id: Date.now(),
          empCode,
          date: today,
          action: 'check_out',
          round,
          sessionWorkMinutes: closedSession.workMinutes,
          totalWorkMinutes: updatedRecord.workMinutes,
          status: 'verified',
          ip: netCheck.clientIp,
          network: netCheck.ssid,
          time: nowTime
        };
        if (updatedRecord.date !== today) {
          logEntry.shiftDate = updatedRecord.date;
        }
        logs.unshift(logEntry);

        writeJsonFile(ATTENDANCE_FILE, attendance);
        writeJsonFile(ATTENDANCE_LOGS_FILE, logs);

        sendJson(res, 200, {
          success: true,
          action: 'check_out',
          round,
          session: closedSession,
          record: updatedRecord,
          network: netCheck
        });
      } catch (e) {
        sendJson(res, 400, { success: false, message: e.message });
      }
    });
    return;
  }

  // API Route: Get Attendance Audit Logs (Admin only)
  if (pathname === '/api/attendance/logs' && req.method === 'GET') {
    const auth = requireAdmin(req, res);
    if (!auth) return;
    const logs = readJsonFile(ATTENDANCE_LOGS_FILE, []);
    sendJson(res, 200, logs, true);
    return;
  }

  // Reject any unknown /api/* route (never fall through to static file server)
  if (pathname === '/api' || pathname.startsWith('/api/')) {
    sendJson(res, 404, { success: false, message: 'API endpoint not found' });
    return;
  }

  // Mobile App Download Landing Page & Root Mapping
  if (pathname === '/') pathname = '/index.html';
  if (pathname === '/download') pathname = '/download.html';

  // Strict Public Static Allowlist & Directory Traversal Protection
  if (!isPublicStaticPath(pathname)) {
    res.writeHead(403, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end('Forbidden');
    return;
  }

  const filePath = path.resolve(ROOT, '.' + pathname);
  if (!filePath.startsWith(ROOT + path.sep)) {
    res.writeHead(403, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end('Forbidden');
    return;
  }

  fs.realpath(filePath, (realErr, realFilePath) => {
    if (realErr || !realFilePath.startsWith(ROOT + path.sep)) {
      res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
      res.end('404 Not Found');
      return;
    }

    fs.stat(realFilePath, (err, stats) => {
      if (err || !stats.isFile()) {
        res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
        res.end('404 Not Found');
        return;
      }

      const ext = path.extname(realFilePath).toLowerCase();
      const contentType = MIME_TYPES[ext] || 'application/octet-stream';

      if (ext === '.mobileconfig') {
        try {
          let xml = fs.readFileSync(realFilePath, 'utf8');
          const forwardedProto = String(req.headers['x-forwarded-proto'] || '').split(',')[0].trim();
          const proto = forwardedProto === 'https' ? 'https' : 'http';
          const rawHost = String(req.headers.host || '').trim();
          let targetHost = rawHost;
          if (!targetHost || /^localhost(?::|$)|^127\.0\.0\.1(?::|$)/i.test(targetHost)) {
            const preferredIface = process.platform === 'darwin' ? resolveDarwinWifiDevice() : null;
            const authorizedSubnets = getAuthorizedWifiList().filter(w => w.isActive).map(w => w.subnet).filter(Boolean);
            const liveLanIp = detectLocalIpv4(preferredIface, authorizedSubnets);
            targetHost = `${liveLanIp}:${PORT}`;
          }
          const dynamicUrl = `${proto}://${targetHost}/`;
          xml = xml.replace(
            /(<key>URL<\/key>\s*<string>)[^<]*(<\/string>)/i,
            `$1${dynamicUrl}$2`
          );
          res.writeHead(200, {
            'Content-Type': contentType,
            'Content-Disposition': 'attachment; filename="CHITHOLE-iOS-App.mobileconfig"',
            'Cache-Control': 'no-store, no-cache, must-revalidate, proxy-revalidate',
            'Pragma': 'no-cache',
            'Expires': '0'
          });
          res.end(xml, 'utf8');
          return;
        } catch (e) {
          console.error('Error serving dynamic mobileconfig:', e.message);
        }
      }

      res.writeHead(200, {
        'Content-Type': contentType,
        'Content-Length': stats.size,
        'Accept-Ranges': 'bytes',
        'Cache-Control': 'no-store, no-cache, must-revalidate, proxy-revalidate',
        'Pragma': 'no-cache',
        'Expires': '0'
      });

      if (req.method === 'HEAD') {
        res.end();
        return;
      }

      fs.createReadStream(realFilePath).pipe(res);
    });
  });
});

if (IS_MAIN_MODULE) {
  server.listen(PORT, () => {
    getSettings();
    getUsersList();
    getAuthSecret();
    autoCloseExpiredSessions();
    setInterval(() => { autoCloseExpiredSessions(); }, 60 * 1000).unref();
    refreshOfficePublicIps(true);
    setInterval(() => { refreshOfficePublicIps(false); }, PUBLIC_IP_TTL_MS).unref();
    const preferredIface = process.platform === 'darwin' ? resolveDarwinWifiDevice() : null;
    const authorizedSubnets = getAuthorizedWifiList().filter(w => w.isActive).map(w => w.subnet).filter(Boolean);
    const lanIp = detectLocalIpv4(preferredIface, authorizedSubnets);
    console.log('================================================================');
    console.log('  WORKTIME Web Application Server is RUNNING');
    console.log(`  Platform:     ${process.platform} (${os.arch()})`);
    console.log(`  Local URL:    http://localhost:${PORT}`);
    console.log(`  Network URL:  http://${lanIp}:${PORT}`);
    console.log(`  Wi-Fi Policy: Active (${authorizedSubnets.length} authorized subnet(s))`);
    console.log('================================================================');
  });
}

export {
  server,
  loadDotEnv,
  ipInCidr,
  detectLocalIpv4,
  resolveDarwinWifiDevice,
  detectLiveWifi,
  detectNetworkForRequest,
  isRequestFromOfficeLan,
  isPlaceholderSsid,
  hashPassword,
  verifyPassword,
  signAuthToken,
  verifyAuthToken,
  isPublicStaticPath,
  isOvernightShift,
  computeSessionWorkMinutes,
  normalizeRecordSessions,
  computeRecordWorkMinutes,
  enrichAttendanceRecord,
  formatLateMinutesThai
};
