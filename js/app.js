/**
 * =============================================================================
 * WORKTIME — Employee Attendance Management Web Application
 * Core Client Application, Calendar & State Engine (v5 Redesign)
 * =============================================================================
 */

(function () {
  'use strict';

  // ---------------------------------------------------------------------------
  // 1. Initial State & Seed Data Store
  // ---------------------------------------------------------------------------
  const INITIAL_STATE = {
    currentUser: {
      id: 1,
      empCode: 'ADMIN-01',
      nameTh: 'ผู้ดูแลระบบ',
      nameEn: 'System Administrator',
      role: 'admin',
      position: 'System Administrator',
      email: 'admin@worktime.corp',
      phone: '-'
    },

    // Wi-Fi Verification & Network State (Fail-closed to false by default)
    network: {
      isAuthorizedWifi: false,
      currentSsid: 'กำลังตรวจหาเครือข่าย...',
      clientIp: '0.0.0.0',
      gatewayIp: '-',
      subnet: '-',
      lockedRequiredIp: '',
      requiredSsid: '',
      location: 'กำลังตรวจสอบสถานะเครือข่าย...'
    },

    // Work Schedules & Grace Period Rules (synced with /api/settings)
    settings: {
      shiftStartTime: '09:00',
      shiftEndTime: '18:00',
      gracePeriodMinutes: 15,
      minWorkHours: 8,
      workDays: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'],
      requireWifiStrict: true
    },

    employees: [],

    wifiNetworks: [],

    attendance: [],
    attendanceLogs: [],
    userAccounts: [
      { id: 1, username: 'admin', empCode: 'ADMIN-01', nameTh: 'ผู้ดูแลระบบ', role: 'admin', status: 'active', lastLogin: '-' }
    ],
    reportSummary: []
  };

  let appState = JSON.parse(JSON.stringify(INITIAL_STATE));

  // Modern Date Range Picker State across 4 views (admin, emp, reports, export)
  const calState = {
    scopes: {
      admin: { preset: 'all', start: null, end: null, viewYear: 0, viewMonth: 0 },
      emp: { preset: 'all', start: null, end: null, viewYear: 0, viewMonth: 0 },
      reports: { preset: 'this_month', start: null, end: null, viewYear: 0, viewMonth: 0 },
      export: { preset: 'this_month', start: null, end: null, viewYear: 0, viewMonth: 0, draftStart: null, draftEnd: null, draftPreset: 'this_month', pickingEnd: false, hoverDate: null }
    },
    activePopoverScope: null,
    draftStart: null,
    draftEnd: null,
    draftPreset: 'custom',
    draftYear: 0,
    draftMonth: 0,
    pickingEnd: false,
    hoverDate: null
  };

  const scheduleState = {
    weekOffset: 0,
    selectedDate: null
  };

  // Editing Modal IDs & Auth Token State
  let editingEmployeeId = null;
  let editingUserId = null;
  const WORKTIME_SESSION_KEY = 'worktime_auth_session';
  const WORKTIME_ACTIVE_VIEW_KEY = 'worktime_active_view';
  let authToken = null;
  let handlingUnauthorized = false;

  function saveSession(token, user) {
    authToken = token || null;
    appState.isAuthenticated = Boolean(authToken && user);
    if (appState.isAuthenticated && user.role) {
      document.documentElement.classList.remove('pre-auth-locked');
      document.documentElement.setAttribute('data-auth-role', user.role === 'admin' ? 'admin' : 'employee');
    }
    try {
      if (authToken && user) {
        localStorage.setItem(WORKTIME_SESSION_KEY, JSON.stringify({ token: authToken, user }));
      }
    } catch (_) {}
  }

  function clearSession() {
    authToken = null;
    appState.isAuthenticated = false;
    document.documentElement.removeAttribute('data-auth-role');
    document.documentElement.classList.remove('auth-hydrating');
    try { localStorage.removeItem(WORKTIME_SESSION_KEY); } catch (_) {}
    try { sessionStorage.removeItem(WORKTIME_ACTIVE_VIEW_KEY); } catch (_) {}
    appState.currentUser = JSON.parse(JSON.stringify(INITIAL_STATE.currentUser));
    appState.employees = [];
    appState.attendance = [];
    appState.attendanceLogs = [];
    appState.userAccounts = [];
    appState.reportSummary = [];
    scheduleState.weekOffset = 0;
    scheduleState.selectedDate = null;
  }

  function loadStoredSession() {
    try {
      const raw = localStorage.getItem(WORKTIME_SESSION_KEY);
      if (!raw) return null;
      const parsed = JSON.parse(raw);
      if (parsed && typeof parsed.token === 'string' && parsed.token.trim() && parsed.user && parsed.user.role) {
        return { token: parsed.token.trim(), user: parsed.user };
      }
      // Backward-compat: legacy plain user session without signed token -> clear and require login
      localStorage.removeItem(WORKTIME_SESSION_KEY);
    } catch (_) {
      try { localStorage.removeItem(WORKTIME_SESSION_KEY); } catch (_) {}
    }
    return null;
  }

  function requireAdmin() {
    if (appState.currentUser.role !== 'admin') {
      showToast('สิทธิ์ไม่เพียงพอ: เฉพาะผู้ดูแลระบบ (Admin) เท่านั้น', 'error');
      return false;
    }
    return true;
  }

  async function apiFetch(url, options = {}) {
    const headers = new Headers(options.headers || {});
    if (authToken && typeof url === 'string' && url.startsWith('/api/')) {
      headers.set('Authorization', `Bearer ${authToken}`);
    }
    const res = await fetch(url, {
      ...options,
      headers,
      cache: options.cache || 'no-store'
    });
    if (res.status === 401 && typeof url === 'string' && !url.includes('/api/auth/login')) {
      const hadToken = Boolean(authToken);
      clearSession();
      applyAuthLayout(false);
      const passInput = document.getElementById('login-password');
      if (passInput) passInput.value = '';
      if (hadToken && !handlingUnauthorized) {
        handlingUnauthorized = true;
        showToast('เซสชันหมดอายุหรือไม่ถูกต้อง กรุณาเข้าสู่ระบบใหม่', 'warning');
        setTimeout(() => { handlingUnauthorized = false; }, 1500);
      }
    }
    return res;
  }

  // ---------------------------------------------------------------------------
  // 2. Date, Time & Duration Formatting Helpers (GMT+7 Asia/Bangkok)
  // ---------------------------------------------------------------------------
  const APP_TIMEZONE = 'Asia/Bangkok';
  const THAI_MONTHS = [
    'มกราคม', 'กุมภาพันธ์', 'มีนาคม', 'เมษายน', 'พฤษภาคม', 'มิถุนายน',
    'กรกฎาคม', 'สิงหาคม', 'กันยายน', 'ตุลาคม', 'พฤศจิกายน', 'ธันวาคม'
  ];
  const THAI_MONTHS_SHORT = ['ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.', 'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.'];
  let serverTimeOffsetMs = 0;

  function isHttpOrigin() {
    return window.location.protocol.startsWith('http');
  }

  function getServerNow() {
    return new Date(Date.now() + serverTimeOffsetMs);
  }

  function getBangkokDateParts(dateObj = getServerNow()) {
    const parts = new Intl.DateTimeFormat('en-GB', {
      timeZone: APP_TIMEZONE,
      weekday: 'short',
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
      hour: '2-digit',
      minute: '2-digit',
      second: '2-digit',
      hour12: false
    }).formatToParts(dateObj);
    const map = {};
    parts.forEach(p => { map[p.type] = p.value; });
    return map;
  }

  async function syncServerClock() {
    if (!isHttpOrigin()) return;
    try {
      const before = Date.now();
      const res = await fetch('/api/time', { cache: 'no-store' });
      if (res.ok) {
        const data = await res.json();
        const after = Date.now();
        if (typeof data.timestamp === 'number') {
          const rtt = Math.round((after - before) / 2);
          serverTimeOffsetMs = (data.timestamp + rtt) - after;
        }
      }
    } catch (_) {}
  }

  function getFormattedCurrentDate() {
    const map = getBangkokDateParts();
    const dayMap = { Sun: 'อาทิตย์', Mon: 'จันทร์', Tue: 'อังคาร', Wed: 'พุธ', Thu: 'พฤหัสบดี', Fri: 'ศุกร์', Sat: 'เสาร์' };
    const thaiYear = Number(map.year) + 543;
    return `วัน${dayMap[map.weekday] || ''}ที่ ${Number(map.day)} ${THAI_MONTHS_SHORT[Number(map.month) - 1]} ${thaiYear} (GMT+7)`;
  }

  function getFormattedCurrentTime() {
    const map = getBangkokDateParts();
    return `${map.hour}:${map.minute}:${map.second}`;
  }

  function getISODate() {
    const map = getBangkokDateParts();
    return `${map.year}-${map.month}-${map.day}`;
  }

  function getCurrentMonthISO() {
    const map = getBangkokDateParts();
    return `${map.year}-${map.month}`;
  }

  function formatThaiDateLabel(isoDate) {
    if (!isoDate) return 'ทุกวัน';
    const [y, m, d] = isoDate.split('-').map(Number);
    if (!y || !m || !d) return isoDate;
    return `${d} ${THAI_MONTHS[m - 1]} ${y + 543}`;
  }

  function formatMinutesToThaiDuration(totalMinutes) {
    const safeMin = Math.max(0, Math.round(Number(totalMinutes) || 0));
    const hrs = Math.floor(safeMin / 60);
    const mins = safeMin % 60;
    return `${hrs} ชม. ${mins} นาที`;
  }

  function formatLateMinutesThai(mins, compact = false) {
    const m = Math.max(0, Math.round(Number(mins) || 0));
    if (m <= 0) return '';
    if (m < 60) return compact ? `${m} น.` : `${m} นาที`;
    const h = Math.floor(m / 60);
    const rem = m % 60;
    if (rem === 0) return `${h} ชม.`;
    return compact ? `${h} ชม. ${rem} น.` : `${h} ชม. ${rem} นาที`;
  }

  function computeClockDiffMinutes(checkIn, checkOut, inDate = null, outDate = null) {
    if (!checkIn || !checkOut) return 0;
    const [hIn, mIn, sIn = 0] = String(checkIn).split(':').map(Number);
    const [hOut, mOut, sOut = 0] = String(checkOut).split(':').map(Number);
    if (![hIn, mIn, hOut, mOut].every(Number.isFinite)) return 0;
    let dayDiff = 0;
    if (inDate && outDate && /^\d{4}-\d{2}-\d{2}$/.test(inDate) && /^\d{4}-\d{2}-\d{2}$/.test(outDate)) {
      const tIn = Date.parse(`${inDate}T00:00:00Z`);
      const tOut = Date.parse(`${outDate}T00:00:00Z`);
      if (Number.isFinite(tIn) && Number.isFinite(tOut) && tOut > tIn) {
        dayDiff = Math.round((tOut - tIn) / 86400000);
      }
    }
    let diffSec = (dayDiff * 86400) + ((hOut * 3600 + mOut * 60 + sOut) - (hIn * 3600 + mIn * 60 + sIn));
    if (diffSec < 0) diffSec += 86400;
    return diffSec > 0 ? Math.floor(diffSec / 60) : 0;
  }

  function normalizeSessions(record) {
    if (!record) return [];
    if (Array.isArray(record.sessions) && record.sessions.length > 0) {
      return record.sessions.map((s, idx) => {
        const checkIn = s.checkIn || null;
        const checkOut = s.checkOut || null;
        let mins = 0;
        if (checkIn && checkOut) {
          mins = typeof s.workMinutes === 'number' && s.workMinutes >= 0
            ? Math.round(s.workMinutes)
            : computeClockDiffMinutes(checkIn, checkOut, s.checkInDate || record.date, s.checkOutDate || null);
        }
        return {
          round: Number(s.round) || (idx + 1),
          checkIn,
          checkInDate: s.checkInDate || record.date || null,
          checkOut,
          checkOutDate: s.checkOutDate || null,
          workMinutes: mins,
          workDurationText: checkOut
            ? (s.workDurationText || formatMinutesToThaiDuration(mins))
            : 'กำลังทำงาน',
          verifiedIp: s.verifiedIp || record.verifiedIp || '-',
          wifiSsid: s.wifiSsid || record.wifiSsid || '-'
        };
      });
    }
    if (record.checkIn) {
      const checkOut = record.checkOut || null;
      let mins = 0;
      if (checkOut) {
        if (typeof record.workMinutes === 'number' && record.workMinutes >= 0) {
          mins = Math.round(record.workMinutes);
        } else {
          mins = computeClockDiffMinutes(record.checkIn, checkOut);
          if (mins <= 0 && typeof record.workHours === 'number' && record.workHours > 0) {
            mins = Math.round(record.workHours * 60);
          }
        }
      }
      return [{
        round: 1,
        checkIn: record.checkIn,
        checkOut,
        checkOutDate: record.checkOutDate || null,
        workMinutes: mins,
        workDurationText: checkOut
          ? (record.workDurationText || formatMinutesToThaiDuration(mins))
          : 'กำลังทำงาน',
        verifiedIp: record.verifiedIp || '-',
        wifiSsid: record.wifiSsid || '-'
      }];
    }
    return [];
  }

  function getRecordSessionMeta(record) {
    const sessions = normalizeSessions(record);
    const sessionCount = sessions.length;
    const lastSession = sessionCount > 0 ? sessions[sessionCount - 1] : null;
    const hasOpenSession = Boolean(lastSession && lastSession.checkIn && !lastSession.checkOut);
    const openSession = hasOpenSession ? lastSession : null;
    const completedSessions = sessions.filter(s => s.checkIn && s.checkOut);
    const completedMinutes = completedSessions.reduce((acc, s) => acc + (Number(s.workMinutes) || 0), 0);
    const lastCompleted = completedSessions.length > 0 ? completedSessions[completedSessions.length - 1] : null;

    let liveElapsedMinutes = 0;
    if (hasOpenSession && openSession.checkIn) {
      liveElapsedMinutes = computeClockDiffMinutes(
        openSession.checkIn,
        getFormattedCurrentTime(),
        openSession.checkInDate || record?.date || null,
        getISODate()
      );
    }

    return {
      sessions,
      sessionCount,
      hasOpenSession,
      openSession,
      activeCheckIn: hasOpenSession ? openSession.checkIn : null,
      firstCheckIn: sessions[0]?.checkIn || record?.checkIn || null,
      lastCompletedCheckOut: lastCompleted?.checkOut || (!hasOpenSession ? (record?.checkOut || null) : null),
      completedMinutes,
      liveElapsedMinutes,
      liveTotalMinutes: completedMinutes + liveElapsedMinutes
    };
  }

  function computeRecordWorkMinutes(record) {
    if (!record) return 0;
    const sessions = normalizeSessions(record);
    if (sessions.length > 0) {
      const summed = sessions.reduce((acc, s) => acc + (s.checkOut ? (Number(s.workMinutes) || 0) : 0), 0);
      if (summed > 0) return summed;
    }
    if (typeof record.workMinutes === 'number' && record.workMinutes >= 0) {
      return Math.round(record.workMinutes);
    }
    if (record.checkIn && record.checkOut) {
      return computeClockDiffMinutes(record.checkIn, record.checkOut);
    }
    if (typeof record.workHours === 'number' && record.workHours > 0) {
      return Math.round(record.workHours * 60);
    }
    return 0;
  }

  function formatRecordDuration(record) {
    if (!record) return '-';
    const meta = getRecordSessionMeta(record);
    if (meta.hasOpenSession) {
      if (meta.completedMinutes > 0) {
        return `${formatMinutesToThaiDuration(meta.completedMinutes)} (+รอบ ${meta.openSession.round})`;
      }
      return 'กำลังทำงาน';
    }
    const mins = computeRecordWorkMinutes(record);
    if (mins <= 0 && !meta.lastCompletedCheckOut) return '-';
    if (record.workDurationText && record.workDurationText !== '-') return record.workDurationText;
    return formatMinutesToThaiDuration(mins);
  }

  function shortClock(t) {
    if (!t) return '-';
    const parts = String(t).split(':');
    return parts.length >= 2 ? `${parts[0]}:${parts[1]}` : String(t);
  }

  function formatRoundsBreakdownText(record) {
    const sessions = normalizeSessions(record);
    if (sessions.length === 0) return '-';
    return sessions.map(s => {
      const range = s.checkOut
        ? `${shortClock(s.checkIn)}–${shortClock(s.checkOut)}`
        : `${shortClock(s.checkIn)}–กำลังทำงาน`;
      const dur = s.checkOut ? ` (${formatMinutesToThaiDuration(s.workMinutes)})` : '';
      return `รอบ ${s.round}: ${range}${dur}`;
    }).join(' · ');
  }

  function formatOtDurationThai(totalMinutes) {
    const mins = Math.max(0, Math.round(Number(totalMinutes) || 0));
    if (mins <= 0) return '-';
    const hours = Math.floor(mins / 60);
    const remMinutes = mins % 60;
    if (hours === 0) return `${remMinutes} นาที`;
    return remMinutes === 0 ? `${hours} ชม.` : `${hours} ชม. ${remMinutes} นาที`;
  }

  function computeRecordOtMinutes(record) {
    if (!record) return 0;
    if (typeof record.otMinutes === 'number' && Number.isFinite(record.otMinutes)) {
      return Math.max(0, Math.round(record.otMinutes));
    }
    const s = appState.settings || {};
    const parseHm = (hhmm, fallback) => {
      const [h, m] = String(hhmm || '').split(':').map(Number);
      return Number.isFinite(h) && Number.isFinite(m) ? (h * 60 + m) : fallback;
    };
    const shiftStartMin = parseHm(s.shiftStartTime, 16 * 60 + 30);
    const otStartMin = parseHm(s.otStartTime || s.shiftEndTime, 30);
    const step = Math.max(15, Math.round(Number(s.otStepMinutes) || 30));
    const overnight = otStartMin < shiftStartMin;
    const sessions = normalizeSessions(record);
    let rawOt = 0;
    sessions.forEach(sess => {
      if (!sess.checkIn || !sess.checkOut) return;
      const inMin = parseClockToSeconds(sess.checkIn) / 60;
      const outMin = parseClockToSeconds(sess.checkOut) / 60;
      let outAbs = outMin;
      let threshold = otStartMin;
      if (overnight) {
        if (inMin >= Math.max(0, shiftStartMin - 240)) {
          threshold = otStartMin + 1440;
          if (outMin < inMin || (sess.checkOutDate && record.date && sess.checkOutDate > record.date)) {
            outAbs = outMin + 1440;
          }
        } else if (outMin < inMin) {
          outAbs = outMin + 1440;
        }
      } else if (outMin < inMin) {
        outAbs = outMin + 1440;
      }
      rawOt += Math.max(0, Math.floor(outAbs - Math.max(inMin, threshold)));
    });
    return Math.floor(rawOt / step) * step;
  }

  function renderDurationCellHtml(record) {
    const meta = getRecordSessionMeta(record);
    const totalText = escapeHtml(formatRecordDuration(record));
    const otMins = computeRecordOtMinutes(record);
    const otBadgeHtml = otMins > 0
      ? `<span class="badge" style="margin-left:6px; background:rgba(139,92,246,0.14); color:#7C3AED; border:1px solid rgba(139,92,246,0.32); font-size:11px; padding:1px 7px;">OT ${escapeHtml(formatOtDurationThai(otMins))}</span>`
      : '';
    const autoClosedBadgeHtml = record?.autoClosed
      ? `<span class="badge badge-absent" style="margin-left:6px; font-size:10.5px; padding:1px 6px;" title="${escapeHtml(record.autoCloseNote || 'ตัดรอบอัตโนมัติ 05:00 น.')}">ตัดรอบ 05:00</span>`
      : '';
    if (meta.sessionCount <= 1) {
      return `<strong>${totalText}</strong>${otBadgeHtml}${autoClosedBadgeHtml}`;
    }
    const breakdown = meta.sessions.map(s => {
      const range = s.checkOut
        ? `${shortClock(s.checkIn)}–${shortClock(s.checkOut)}`
        : `${shortClock(s.checkIn)}–กำลังทำงาน`;
      return `รอบ ${s.round}: ${range}`;
    }).join(' · ');
    return `
      <div><strong>${totalText}</strong><span class="rounds-chip">${meta.sessionCount} รอบ</span>${otBadgeHtml}${autoClosedBadgeHtml}</div>
      <div class="rounds-breakdown-line">${escapeHtml(breakdown)}</div>
    `;
  }

  function escapeHtml(str) {
    return String(str ?? '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  function computeLateLimitText() {
    const [h, m] = (appState.settings.shiftStartTime || '09:00').split(':').map(Number);
    const total = (h || 9) * 60 + (m || 0) + (Number(appState.settings.gracePeriodMinutes) || 0);
    const hh = String(Math.floor(total / 60) % 24).padStart(2, '0');
    const mm = String(total % 60).padStart(2, '0');
    return `${hh}:${mm}`;
  }

  // ---------------------------------------------------------------------------
  // 3. Toast Notification System
  // ---------------------------------------------------------------------------
  function showToast(message, type = 'info') {
    const container = document.getElementById('toast-container');
    if (!container) return;

    const toast = document.createElement('div');
    toast.className = `toast toast-${type}`;

    let iconSvg = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5"><circle cx="12" cy="12" r="10"/><line x1="12" y1="16" x2="12" y2="12"/><line x1="12" y1="8" x2="12.01" y2="8"/></svg>';
    if (type === 'success') {
      iconSvg = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5"><polyline points="20 6 9 17 4 12"/></svg>';
    } else if (type === 'error') {
      iconSvg = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5"><circle cx="12" cy="12" r="10"/><line x1="12" y1="8" x2="12" y2="12"/><line x1="12" y1="16" x2="12.01" y2="16"/></svg>';
    }

    toast.innerHTML = `${iconSvg}<span>${escapeHtml(message)}</span>`;
    container.appendChild(toast);

    setTimeout(() => {
      toast.style.opacity = '0';
      toast.style.transform = 'translateY(10px)';
      toast.style.transition = 'all 0.18s ease';
      setTimeout(() => toast.remove(), 200);
    }, 3600);
  }

  // ---------------------------------------------------------------------------
  // 4. Live Wi-Fi Verification Handler (Real Hardware Detection Only)
  // ---------------------------------------------------------------------------
  let networkDetectSeq = 0;
  let preferredPunchCredentials = 'same-origin';
  let activePriorityDetect = false;

  async function refreshLiveNetwork(notify = false, options = {}) {
    const retryIfUnauthorized = options.retryIfUnauthorized === true || notify === true;
    // Never let a background poll cancel an in-flight high-priority Wi-Fi verification
    if (!retryIfUnauthorized && activePriorityDetect) {
      return null;
    }
    if (!isHttpOrigin()) {
      appState.network.isAuthorizedWifi = false;
      appState.network.message = 'กำลังเปิดไฟล์แบบ file:// กรุณาเปิดผ่าน http://localhost:3000 เพื่อตรวจสอบ Wi-Fi สดจากเซิร์ฟเวอร์';
      updateWifiUI();
      updateCheckinButtonState();
      return null;
    }
    const reqSeq = ++networkDetectSeq;
    if (retryIfUnauthorized) activePriorityDetect = true;
    const fetchDetectOnce = async (forceFlag, credMode) => {
      const url = `/api/network/detect?_t=${Date.now()}${forceFlag ? '&force=1' : ''}`;
      return fetch(url, {
        cache: 'no-store',
        credentials: credMode,
        headers: { 'Cache-Control': 'no-cache', 'Pragma': 'no-cache' }
      });
    };
    try {
      let activeCreds = preferredPunchCredentials;
      let res = await fetchDetectOnce(retryIfUnauthorized, activeCreds);
      if (reqSeq !== networkDetectSeq) return null;
      if (res.ok) {
        let data = await res.json();
        if (reqSeq !== networkDetectSeq) return null;
        // On iOS Safari/PWA over HTTP/2 (Tailscale Funnel), switching from Cellular/other Wi-Fi back to store Wi-Fi
        // can keep reusing the old HTTP/2 socket in WebKit's NSURLSession pool. WebKit strictly partitions HTTP/2
        // connection pools between credentials:'same-origin' and credentials:'omit', so probing the opposite pool
        // forces a brand-new TCP connection on the active Wi-Fi interface without needing to swipe-close the app.
        if (data && data.isAuthorizedWifi !== true) {
          const altCreds = activeCreds === 'omit' ? 'same-origin' : 'omit';
          const altRes = await fetchDetectOnce(true, altCreds).catch(() => null);
          if (reqSeq !== networkDetectSeq) return null;
          if (altRes && altRes.ok) {
            const altData = await altRes.json().catch(() => null);
            if (reqSeq !== networkDetectSeq) return null;
            if (altData && altData.isAuthorizedWifi === true) {
              res = altRes;
              data = altData;
              activeCreds = altCreds;
              preferredPunchCredentials = altCreds;
            } else if (retryIfUnauthorized) {
              await new Promise(r => setTimeout(r, 350));
              if (reqSeq !== networkDetectSeq) return null;
              const retryRes = await fetchDetectOnce(true, altCreds).catch(() => null);
              if (reqSeq !== networkDetectSeq) return null;
              if (retryRes && retryRes.ok) {
                const retryData = await retryRes.json().catch(() => null);
                if (reqSeq !== networkDetectSeq) return null;
                if (retryData) {
                  res = retryRes;
                  data = retryData;
                  if (retryData.isAuthorizedWifi === true) {
                    preferredPunchCredentials = altCreds;
                  }
                }
              }
            }
          }
        }
        const rawSsid = String(data.currentSsid || '').trim();
        const isRedactedSsid = data.ssidRedacted === true || /redacted|macos privacy/i.test(rawSsid);
        const cleanCurrentSsid = data.isAuthorizedWifi === true
          ? (rawSsid || data.requiredSsid || 'chitholebrewing')
          : ((!rawSsid || isRedactedSsid) ? 'เครือข่ายภายนอก (ไม่ได้รับอนุญาต)' : rawSsid);
        const cleanMessage = String(data.message || '')
          .replace(/แต่ macOS ซ่อนชื่อ SSID \(<redacted>\) และ/gi, '')
          .replace(/<redacted>\s*\(macOS Privacy\)/gi, 'เครือข่ายภายนอก (ไม่ได้รับอนุญาต)');
        appState.network = {
          isAuthorizedWifi: data.isAuthorizedWifi === true,
          currentSsid: cleanCurrentSsid,
          clientIp: data.clientIp || '0.0.0.0',
          gatewayIp: data.gatewayIp || '-',
          subnet: data.subnet || '-',
          lockedRequiredIp: data.requiredIp || '',
          requiredSsid: data.requiredSsid || '',
          allowedSsids: Array.isArray(data.allowedSsids) ? data.allowedSsids : [],
          location: data.location || 'เครือข่ายไม่อนุญาต',
          connectionState: data.connectionState || 'unknown',
          verificationMethod: data.verificationMethod || 'fail_closed',
          ssidRedacted: data.ssidRedacted === true,
          wifiInterface: data.wifiInterface || '',
          message: cleanMessage
        };
        updateWifiUI();
        updateCheckinButtonState();
        if (notify) {
          if (appState.network.isAuthorizedWifi) {
            showToast(appState.network.message || `ตรวจพบ Wi-Fi "${appState.network.currentSsid}" (IP: ${appState.network.clientIp}) — พร้อมลงเวลา`, 'success');
          } else {
            showToast(appState.network.message || `ตรวจพบ Wi-Fi "${appState.network.currentSsid}" (IP: ${appState.network.clientIp}) — ไม่อนุญาตให้ลงเวลา`, 'error');
          }
        }
        return data;
      }
      appState.network.isAuthorizedWifi = false;
      appState.network.currentSsid = 'ตรวจสอบเครือข่ายไม่สำเร็จ';
      appState.network.clientIp = '0.0.0.0';
      appState.network.verificationMethod = 'fail_closed';
      appState.network.message = `เซิร์ฟเวอร์ตรวจสอบ Wi-Fi ตอบกลับผิดพลาด (HTTP ${res.status}) — ระบบบล็อกแบบ Fail-Closed`;
      if (notify) showToast(appState.network.message, 'error');
    } catch (_) {
      if (reqSeq !== networkDetectSeq) return null;
      appState.network.isAuthorizedWifi = false;
      appState.network.currentSsid = 'ไม่สามารถติดต่อเซิร์ฟเวอร์ได้';
      appState.network.clientIp = '0.0.0.0';
      appState.network.verificationMethod = 'fail_closed';
      appState.network.message = 'ไม่สามารถติดต่อเซิร์ฟเวอร์ตรวจสอบเครือข่าย (/api/network/detect) ได้ — กรุณาตรวจสอบว่าเซิร์ฟเวอร์กำลังทำงาน';
      if (notify) showToast(appState.network.message, 'error');
    } finally {
      if (retryIfUnauthorized && reqSeq === networkDetectSeq) {
        activePriorityDetect = false;
      }
    }
    updateWifiUI();
    updateCheckinButtonState();
    return null;
  }

  function openConfirmCheckoutModal(meta) {
    const detailEl = document.getElementById('confirm-checkout-detail');
    if (detailEl && meta && meta.openSession) {
      const nowTime = getFormattedCurrentTime();
      const roundNum = meta.openSession.round || 1;
      const inTime = meta.openSession.checkIn || '-';
      const liveMins = meta.liveTotalMinutes || 0;
      detailEl.innerHTML =
        `<div><strong>รอบการทำงาน:</strong> รอบที่ ${roundNum}</div>` +
        `<div><strong>เวลาเข้างาน:</strong> <span class="tabular-nums">${escapeHtml(inTime)} น.</span></div>` +
        `<div><strong>เวลาออกงานปัจจุบัน:</strong> <span class="tabular-nums">${escapeHtml(nowTime)} น.</span></div>` +
        `<div><strong>รวมเวลาทำงานวันนี้:</strong> ${escapeHtml(formatMinutesToThaiDuration(liveMins))}</div>`;
    }
    openModal('modal-confirm-checkout');
  }

  async function confirmCheckoutPunch() {
    closeModal('modal-confirm-checkout');
    await performCheckoutPunch();
  }

  function updateWifiUI() {
    const isAuth = appState.network.isAuthorizedWifi;
    const headerPill = document.getElementById('header-wifi-pill');
    const heroBanner = document.getElementById('hero-network-banner');
    const profileNetworkCard = document.getElementById('profile-network-info');

    if (headerPill) {
      headerPill.className = `wifi-status-pill ${isAuth ? 'verified' : 'unauthorized'}`;
      headerPill.innerHTML = isAuth
        ? `<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5"><path d="M5 12.55a11 11 0 0 1 14.08 0"/><path d="M1.42 9a16 16 0 0 1 21.16 0"/><path d="M8.53 16.11a6 6 0 0 1 6.95 0"/><line x1="12" y1="20" x2="12.01" y2="20"/></svg> Wi-Fi: ${escapeHtml(appState.network.currentSsid)}`
        : `<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5"><line x1="1" y1="1" x2="23" y2="23"/><path d="M16.72 11.06A10.94 10.94 0 0 1 19 12.55"/><path d="M5 12.55a10.94 10.94 0 0 1 5.17-2.39"/><path d="M8.53 16.11a6 6 0 0 1 6.95 0"/><line x1="12" y1="20" x2="12.01" y2="20"/></svg> ไม่อนุญาต (${escapeHtml(appState.network.clientIp)})`;
    }

    if (heroBanner) {
      heroBanner.className = `checkin-network-banner ${isAuth ? 'verified' : 'unauthorized'}`;
      heroBanner.innerHTML = isAuth
        ? `<span class="badge-dot" style="background:var(--status-normal)"></span> เชื่อมต่อ Wi-Fi บริษัท: <strong>${escapeHtml(appState.network.currentSsid)}</strong> (IP: ${escapeHtml(appState.network.clientIp)})`
        : `<span class="badge-dot" style="background:var(--status-absent)"></span> ไม่อยู่ในเครือข่าย Wi-Fi ที่อนุญาต (IP: ${escapeHtml(appState.network.clientIp)})`;
    }

    const sidebarSsid = document.getElementById('sidebar-live-ssid');
    const sidebarIp = document.getElementById('sidebar-live-ip');
    const sidebarDot = document.getElementById('sidebar-live-dot');
    const sidebarBadge = document.getElementById('sidebar-live-badge');

    if (sidebarSsid) sidebarSsid.textContent = appState.network.currentSsid;
    if (sidebarIp) sidebarIp.textContent = `IP: ${appState.network.clientIp}`;
    if (sidebarDot) sidebarDot.style.background = isAuth ? 'var(--status-normal)' : 'var(--status-absent)';
    if (sidebarBadge) {
      sidebarBadge.className = `badge ${isAuth ? 'badge-normal' : 'badge-absent'}`;
      sidebarBadge.textContent = isAuth ? 'VERIFIED' : 'BLOCKED';
    }

    const loginWifiText = document.getElementById('login-wifi-status-text');
    if (loginWifiText) {
      loginWifiText.innerHTML = isAuth
        ? `<span class="badge badge-normal"><span class="badge-dot"></span>Wi-Fi: ${escapeHtml(appState.network.currentSsid)}</span>`
        : `<span class="badge badge-absent"><span class="badge-dot"></span>เครือข่ายภายนอก</span>`;
    }

    if (profileNetworkCard) {
      const ifaceLine = appState.network.wifiInterface
        ? `<div><strong>Interface:</strong> <code>${escapeHtml(appState.network.wifiInterface)}</code></div>`
        : '';
      const methodLine = appState.network.verificationMethod
        ? `<div><strong>วิธีตรวจสอบ:</strong> <code>${escapeHtml(appState.network.verificationMethod)}</code></div>`
        : '';
      const msgLine = appState.network.message
        ? `<div style="margin-top:6px; font-size:12px; color:var(--text-muted);">${escapeHtml(appState.network.message)}</div>`
        : '';
      profileNetworkCard.innerHTML = `
        <div style="font-size:13px; line-height:1.8;">
          <div><strong>SSID:</strong> ${escapeHtml(appState.network.currentSsid)}</div>
          <div><strong>IP Address:</strong> <code>${escapeHtml(appState.network.clientIp)}</code></div>
          <div><strong>Subnet:</strong> <code>${escapeHtml(appState.network.subnet)}</code></div>
          <div><strong>Gateway:</strong> <code>${escapeHtml(appState.network.gatewayIp)}</code></div>
          ${ifaceLine}
          ${methodLine}
          <div><strong>ตำแหน่ง:</strong> ${escapeHtml(appState.network.location)}</div>
          ${msgLine}
          <div style="margin-top:8px;"><span class="badge ${isAuth ? 'badge-normal' : 'badge-absent'}"><span class="badge-dot"></span>${isAuth ? 'ได้รับอนุญาตให้ลงเวลา' : 'ถูกระงับการลงเวลา'}</span></div>
        </div>
      `;
    }
  }

  // ---------------------------------------------------------------------------
  // 5. Clock Engine
  // ---------------------------------------------------------------------------
  function startClock() {
    function tick() {
      const timeStr = getFormattedCurrentTime();
      const dateStr = getFormattedCurrentDate();

      const heroClock = document.getElementById('hero-clock');
      const heroDate = document.getElementById('hero-date');
      const headerTime = document.getElementById('header-server-time');

      if (heroClock) heroClock.textContent = timeStr;
      if (heroDate) heroDate.textContent = dateStr;
      if (headerTime) headerTime.textContent = timeStr;

      const checkinView = document.getElementById('view-checkin');
      if (checkinView && checkinView.classList.contains('active-view')) {
        const rec = getTodayRecordForCurrentUser();
        const meta = getRecordSessionMeta(rec);
        if (meta.hasOpenSession) {
          renderTodaySessionsBreakdown(rec, meta);
          const summaryDur = document.getElementById('summary-work-duration');
          if (summaryDur) summaryDur.textContent = formatMinutesToThaiDuration(meta.liveTotalMinutes);
        }
      }
    }
    tick();
    setInterval(tick, 1000);
  }

  // ---------------------------------------------------------------------------
  // 6. Check-in / Check-out Logic (Single Cycling Button + Multi-Session Rounds)
  // ---------------------------------------------------------------------------
  let isPunchSubmitting = false;

  function getTodayRecordForCurrentUser() {
    const today = getISODate();
    const empCode = appState.currentUser.empCode;
    const todayRec = appState.attendance.find(r => r.empCode === empCode && r.date === today);
    if (todayRec) return todayRec;
    // Overnight shift support: if no record today, check yesterday's open session
    const yMap = getBangkokDateParts(new Date(getServerNow().getTime() - 86400000));
    const yesterday = `${yMap.year}-${yMap.month}-${yMap.day}`;
    return appState.attendance.find(r => {
      if (r.empCode !== empCode || r.date !== yesterday) return false;
      return getRecordSessionMeta(r).hasOpenSession;
    }) || null;
  }

  function renderTodaySessionsBreakdown(record, metaOverride) {
    const listEl = document.getElementById('today-sessions-list');
    const pillEl = document.getElementById('today-sessions-total-pill');
    if (!listEl && !pillEl) return;

    const meta = metaOverride || getRecordSessionMeta(record);

    if (pillEl) {
      const displayMins = meta.hasOpenSession ? meta.liveTotalMinutes : meta.completedMinutes;
      const suffix = meta.hasOpenSession ? ' (กำลังนับต่อ)' : '';
      pillEl.textContent = `รวมเวลาทำงานวันนี้ (${meta.sessionCount} รอบ): ${formatMinutesToThaiDuration(displayMins)}${suffix}`;
      pillEl.classList.toggle('has-time', displayMins > 0 || meta.sessionCount > 0);
    }

    if (!listEl) return;

    if (meta.sessionCount === 0) {
      listEl.innerHTML = '<div class="sessions-empty-note">ยังไม่มีรายการลงเวลาสำหรับวันนี้ — กดปุ่มด้านบนเพื่อเริ่มรอบที่ 1</div>';
      return;
    }

    listEl.innerHTML = meta.sessions.map(s => {
      const isOpen = Boolean(s.checkIn && !s.checkOut);
      const durText = isOpen
        ? `${formatMinutesToThaiDuration(computeClockDiffMinutes(s.checkIn, getFormattedCurrentTime()))}`
        : formatMinutesToThaiDuration(s.workMinutes);
      const timeRangeHtml = isOpen
        ? `<span class="session-round-times">${escapeHtml(s.checkIn)} – </span><span class="session-round-live-tag"><span class="clock-live-dot"></span>กำลังทำงาน...</span>`
        : `<span class="session-round-times">${escapeHtml(s.checkIn)} – ${escapeHtml(s.checkOut)}</span>`;

      return `
        <div class="session-round-row ${isOpen ? 'active-round' : ''}">
          <div class="session-round-left">
            <span class="session-round-badge">ครั้งที่ ${s.round}</span>
            ${timeRangeHtml}
          </div>
          <span class="session-round-duration">${escapeHtml(durText)}</span>
        </div>
      `;
    }).join('');
  }

  function updateCheckinButtonState() {
    const btn = document.getElementById('btn-main-checkin');
    const roundBadge = document.getElementById('btn-checkin-round-badge');
    const labelTitle = document.getElementById('btn-checkin-title');
    const labelSub = document.getElementById('btn-checkin-subtitle');
    const hintEl = document.getElementById('btn-checkin-hint');
    const summaryIn = document.getElementById('summary-checkin-time');
    const summaryOut = document.getElementById('summary-checkout-time');
    const summaryDur = document.getElementById('summary-work-duration');
    const summaryStatus = document.getElementById('summary-status-badge');

    if (!btn) return;

    const record = getTodayRecordForCurrentUser();
    const meta = getRecordSessionMeta(record);
    const isAuth = appState.network.isAuthorizedWifi;

    // Keep today's summary ledger & rounds breakdown accurate
    if (summaryIn) summaryIn.textContent = meta.firstCheckIn || '--:--:--';
    if (summaryOut) summaryOut.textContent = meta.lastCompletedCheckOut || '--:--:--';
    if (summaryDur) {
      const displayMins = meta.hasOpenSession ? meta.liveTotalMinutes : meta.completedMinutes;
      summaryDur.textContent = formatMinutesToThaiDuration(displayMins);
    }
    if (summaryStatus) {
      if (meta.sessionCount === 0) {
        summaryStatus.innerHTML = '<span class="badge badge-normal">ยังไม่ได้ลงเวลา</span>';
      } else if (meta.hasOpenSession) {
        const lateStr = formatLateMinutesThai(record?.lateMinutes, true);
        const lateNote = record?.status === 'late' ? (lateStr ? ` · สาย +${lateStr}` : ' · มาสาย') : '';
        summaryStatus.innerHTML = `<span class="badge badge-late"><span class="badge-dot"></span>กำลังทำงาน (รอบที่ ${meta.openSession.round}${lateNote})</span>`;
      } else if (record?.status === 'late') {
        const lateStr = formatLateMinutesThai(record.lateMinutes, true);
        summaryStatus.innerHTML = `<span class="badge badge-late">ครบ ${meta.sessionCount} รอบ (${lateStr ? `สาย +${lateStr}` : 'มาสาย'})</span>`;
      } else {
        summaryStatus.innerHTML = `<span class="badge badge-normal">ครบ ${meta.sessionCount} รอบ · ปกติ</span>`;
      }
    }

    renderTodaySessionsBreakdown(record, meta);

    if (!isAuth) {
      btn.disabled = false;
      btn.className = 'btn-checkin-main btn-blocked-unauthorized';
      if (roundBadge) roundBadge.textContent = 'ล็อกเครือข่าย';
      if (labelTitle) labelTitle.textContent = 'บล็อกการลงเวลา';
      if (labelSub) labelSub.textContent = `ต้องต่อ Wi-Fi ${appState.network.requiredSsid || 'chitholebrewing'}`;
      if (hintEl) hintEl.textContent = 'เชื่อมต่อ Wi-Fi บริษัทเพื่อปลดล็อกการลงเวลา';
      return;
    }

    btn.disabled = isPunchSubmitting;

    if (meta.sessionCount === 0) {
      btn.className = 'btn-checkin-main';
      if (roundBadge) roundBadge.textContent = 'รอบที่ 1';
      if (labelTitle) labelTitle.textContent = 'ลงเวลาเข้างาน';
      if (labelSub) labelSub.textContent = 'เริ่มบันทึกเวลาเข้างาน';
      if (hintEl) hintEl.textContent = 'กดเพื่อเริ่มบันทึกเวลาเข้างาน (รอบที่ 1)';
    } else if (meta.hasOpenSession) {
      const activeRound = meta.openSession.round;
      btn.className = 'btn-checkin-main btn-checkout-active';
      if (roundBadge) roundBadge.textContent = `รอบที่ ${activeRound}`;
      if (labelTitle) labelTitle.textContent = 'ลงเวลาออกงาน';
      if (labelSub) labelSub.textContent = `เข้างาน ${meta.activeCheckIn}`;
      if (hintEl) {
        hintEl.textContent = meta.completedMinutes > 0
          ? `สะสมก่อนหน้าแล้ว ${formatMinutesToThaiDuration(meta.completedMinutes)} · กดเพื่อสิ้นสุดรอบที่ ${activeRound}`
          : `กำลังทำงานรอบที่ ${activeRound} · กดเพื่อลงเวลาออกงาน`;
      }
    } else {
      const nextRound = meta.sessionCount + 1;
      btn.className = 'btn-checkin-main btn-next-round';
      if (roundBadge) roundBadge.textContent = `รอบที่ ${nextRound}`;
      if (labelTitle) labelTitle.textContent = 'ลงเวลาเข้างาน';
      if (labelSub) labelSub.textContent = `เริ่มรอบที่ ${nextRound}`;
      if (hintEl) {
        hintEl.textContent = `รวมวันนี้แล้ว ${formatMinutesToThaiDuration(meta.completedMinutes)} (${meta.sessionCount} รอบ) · กดเพื่อลงเวลาเข้างานรอบถัดไป`;
      }
    }
  }

  function showWifiUnauthorizedModal(reasonMessage = '') {
    const net = appState.network;
    const modalDetectedIp = document.getElementById('modal-detected-ip');
    const modalRequiredSsid = document.getElementById('modal-required-ssid');
    const modalReason = document.getElementById('modal-wifi-reason');

    if (modalDetectedIp) {
      const iface = net.wifiInterface ? `, ${net.wifiInterface}` : '';
      const gw = net.gatewayIp && net.gatewayIp !== '-' ? `, Gateway: ${net.gatewayIp}` : '';
      modalDetectedIp.textContent = `${net.currentSsid} (IP: ${net.clientIp}${gw}${iface})`;
    }
    if (modalRequiredSsid) {
      const list = Array.isArray(net.allowedSsids) && net.allowedSsids.length > 0
        ? net.allowedSsids.join(', ')
        : (net.requiredSsid || 'chitholebrewing');
      modalRequiredSsid.textContent = list;
    }
    if (modalReason) {
      const detail = reasonMessage || net.message || (
        !isHttpOrigin()
          ? 'กำลังเปิดไฟล์แบบ file:// กรุณาเปิดผ่าน http://localhost:3000 เพื่อตรวจสอบ Wi-Fi สด'
          : `ไม่ผ่านการตรวจสอบ Wi-Fi บริษัท (สถานะ: ${net.connectionState || 'unknown'})`
      );
      modalReason.textContent = `รายละเอียดจากระบบ: ${detail}`;
    }
    openModal('modal-wifi-unauthorized');
  }

  function buildPunchPayload() {
    const payload = { empCode: appState.currentUser.empCode };
    const ssid = (appState.network.currentSsid || '').trim();
    if (appState.network.isAuthorizedWifi === true && ssid && !ssid.startsWith('<')) {
      payload.wifi_ssid = ssid;
    }
    return payload;
  }

  async function verifyLiveWifiForPunch() {
    try { await refreshLiveNetwork(false, { retryIfUnauthorized: true }); } catch (_) {}

    const isAuthorized = appState.network.isAuthorizedWifi === true;

    if (!isAuthorized) {
      showWifiUnauthorizedModal(appState.network.message);
      showToast(appState.network.message || `ไม่อนุญาตให้ลงเวลา: ตรวจพบเครือข่าย "${appState.network.currentSsid}" — ต้องเชื่อมต่อ Wi-Fi บริษัทเท่านั้น`, 'error');
      return false;
    }
    return true;
  }

  async function postPunchWithRetry(endpoint) {
    const makeOpts = (credMode) => ({
      method: 'POST',
      credentials: credMode,
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(buildPunchPayload())
    });
    const firstCreds = preferredPunchCredentials;
    const altCreds = firstCreds === 'omit' ? 'same-origin' : 'omit';
    try {
      const res = await apiFetch(endpoint, makeOpts(firstCreds));
      // If iOS WebKit reused a stale Cellular/other-WiFi HTTP/2 socket and got 403, immediately retry on the opposite credential pool
      if (res.status === 403) {
        const retryRes = await apiFetch(endpoint, makeOpts(altCreds));
        if (retryRes.ok) {
          preferredPunchCredentials = altCreds;
        }
        return retryRes;
      }
      return res;
    } catch (_) {
      // On iOS right after switching Wi-Fi, the first POST can fail on a dropped keep-alive socket; retry once on the opposite pool.
      await new Promise(r => setTimeout(r, 300));
      const retryRes = await apiFetch(endpoint, makeOpts(altCreds));
      if (retryRes.ok) {
        preferredPunchCredentials = altCreds;
      }
      return retryRes;
    }
  }

  async function performCheckinPunch() {
    if (isPunchSubmitting) return;
    isPunchSubmitting = true;
    updateCheckinButtonState();

    try {
      if (!(await verifyLiveWifiForPunch())) return;

      const today = getISODate();
      const nowTime = getFormattedCurrentTime();
      const [hNow, mNow] = nowTime.split(':').map(Number);
      const [hShift, mShift] = (appState.settings.shiftStartTime || '09:00').split(':').map(Number);
      const parsedGrace = Number(appState.settings.gracePeriodMinutes);
      const graceMinutes = Number.isFinite(parsedGrace) ? parsedGrace : 15;
      const currentTotalMin = hNow * 60 + mNow;
      const shiftGraceTotalMin = hShift * 60 + mShift + graceMinutes;
      const status = currentTotalMin > shiftGraceTotalMin ? 'late' : 'normal';
      const lateMinutes = currentTotalMin > shiftGraceTotalMin ? (currentTotalMin - (hShift * 60 + mShift)) : 0;

      let record = null;
      let roundNum = 1;
      let sessionTime = nowTime;

      if (isHttpOrigin()) {
        try {
          const res = await postPunchWithRetry('/api/attendance/checkin');
          const data = await res.json().catch(() => ({}));
          if (!res.ok || !data.success) {
            if (res.status !== 401) {
              showToast(data.message || 'ไม่อนุญาตให้ลงเวลาจากเครือข่ายนี้', 'error');
            }
            if (res.status === 403) showWifiUnauthorizedModal(data.message);
            return;
          }
          if (data.record) record = data.record;
          if (data.round) roundNum = Number(data.round);
          if (data.session?.checkIn) sessionTime = data.session.checkIn;
        } catch (_) {
          showToast('ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์ลงเวลาได้', 'error');
          return;
        }
      } else {
        // Offline / file:// multi-session fallback
        const existing = appState.attendance.find(r => r.empCode === appState.currentUser.empCode && r.date === today);
        const existingSessions = normalizeSessions(existing);
        roundNum = existingSessions.length + 1;
        const newSession = {
          round: roundNum,
          checkIn: nowTime,
          checkOut: null,
          workMinutes: 0,
          workDurationText: '0 ชม. 0 นาที',
          verifiedIp: appState.network.clientIp,
          wifiSsid: appState.network.currentSsid
        };
        const sessions = [...existingSessions, newSession];
        const completedMins = existingSessions.reduce((acc, s) => acc + (s.checkOut ? s.workMinutes : 0), 0);
        record = existing ? {
          ...existing,
          sessions,
          sessionCount: sessions.length,
          hasOpenSession: true,
          activeCheckIn: nowTime,
          checkIn: sessions[0].checkIn,
          checkOut: null,
          workMinutes: completedMins,
          workHours: Number((completedMins / 60).toFixed(2)),
          workDurationText: formatMinutesToThaiDuration(completedMins)
        } : {
          id: Date.now(),
          empCode: appState.currentUser.empCode,
          date: today,
          checkIn: nowTime,
          checkOut: null,
          status,
          lateMinutes,
          workMinutes: 0,
          workHours: 0,
          workDurationText: '0 ชม. 0 นาที',
          sessionCount: 1,
          hasOpenSession: true,
          activeCheckIn: nowTime,
          sessions,
          verifiedIp: appState.network.clientIp,
          wifiSsid: appState.network.currentSsid
        };
      }

      if (!record) return;
      const idx = appState.attendance.findIndex(r => r.empCode === record.empCode && r.date === record.date);
      if (idx >= 0) appState.attendance[idx] = record;
      else appState.attendance.unshift(record);

      const meta = getRecordSessionMeta(record);
      const effectiveRound = roundNum || meta.sessionCount || 1;
      const effectiveTime = sessionTime || meta.activeCheckIn || record.checkIn;

      if (effectiveRound > 1) {
        showToast(`ลงเวลาเข้างานรอบที่ ${effectiveRound} สำเร็จ (${effectiveTime})`, 'success');
      } else {
        const lateFull = formatLateMinutesThai(record.lateMinutes, false);
        showToast(
          record.status === 'late'
            ? `ลงเวลาเข้างานรอบที่ 1 สำเร็จ (${effectiveTime}): มาสาย${lateFull ? ` ${lateFull}` : ''}`
            : `ลงเวลาเข้างานรอบที่ 1 สำเร็จ (${effectiveTime}): เข้างานตรงเวลา`,
          record.status === 'late' ? 'warning' : 'success'
        );
      }
      renderAllViews();
    } finally {
      isPunchSubmitting = false;
      updateCheckinButtonState();
    }
  }

  async function performCheckoutPunch() {
    if (isPunchSubmitting) return;
    isPunchSubmitting = true;
    updateCheckinButtonState();

    try {
      if (!(await verifyLiveWifiForPunch())) return;

      const record = getTodayRecordForCurrentUser();
      const metaBefore = getRecordSessionMeta(record);
      if (!record || !metaBefore.hasOpenSession) {
        showToast('กรุณาลงเวลาเข้างานก่อนลงเวลาออกงาน', 'warning');
        return;
      }

      const nowTime = getFormattedCurrentTime();
      let roundNum = metaBefore.openSession.round;
      let sessionDurationText = '';
      let updatedRecord = record;

      if (isHttpOrigin()) {
        try {
          const res = await postPunchWithRetry('/api/attendance/checkout');
          const data = await res.json().catch(() => ({}));
          if (!res.ok || !data.success) {
            if (res.status !== 401) {
              showToast(data.message || 'ไม่อนุญาตให้ออกงานจากเครือข่ายนี้', 'error');
            }
            if (res.status === 403) showWifiUnauthorizedModal(data.message);
            return;
          }
          if (data.record) {
            const idx = appState.attendance.findIndex(r => r.empCode === data.record.empCode && r.date === data.record.date);
            if (idx >= 0) appState.attendance[idx] = data.record;
            else appState.attendance.unshift(data.record);
            updatedRecord = data.record;
          }
          if (data.round) roundNum = Number(data.round);
          if (data.session?.workDurationText) sessionDurationText = data.session.workDurationText;
        } catch (_) {
          showToast('ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์ลงเวลาได้', 'error');
          return;
        }
      } else {
        const sessions = normalizeSessions(record);
        const last = sessions[sessions.length - 1];
        last.checkOut = nowTime;
        last.workMinutes = computeClockDiffMinutes(last.checkIn, nowTime);
        last.workDurationText = formatMinutesToThaiDuration(last.workMinutes);
        const totalMins = sessions.reduce((acc, s) => acc + (s.checkOut ? s.workMinutes : 0), 0);
        record.sessions = sessions;
        record.sessionCount = sessions.length;
        record.hasOpenSession = false;
        record.activeCheckIn = null;
        record.checkIn = sessions[0].checkIn;
        record.checkOut = nowTime;
        record.workMinutes = totalMins;
        record.workHours = Number((totalMins / 60).toFixed(2));
        record.workDurationText = formatMinutesToThaiDuration(totalMins);
        sessionDurationText = last.workDurationText;
      }

      const metaAfter = getRecordSessionMeta(updatedRecord);
      const totalDur = formatMinutesToThaiDuration(metaAfter.completedMinutes);
      const outTime = metaAfter.lastCompletedCheckOut || updatedRecord.checkOut || nowTime;
      const roundMsg = sessionDurationText ? ` รอบนี้ ${sessionDurationText} ·` : '';
      const otMinsAfter = computeRecordOtMinutes(updatedRecord);
      const otMsg = otMinsAfter > 0 ? ` · ล่วงเวลา (OT) ${formatOtDurationThai(otMinsAfter)}` : '';
      showToast(`ลงเวลาออกงานรอบที่ ${roundNum} สำเร็จ (${outTime})!${roundMsg} รวมวันนี้ ${totalDur}${otMsg}`, 'success');
      renderAllViews();
    } finally {
      isPunchSubmitting = false;
      updateCheckinButtonState();
    }
  }

  async function handleCheckinButtonClick() {
    if (isPunchSubmitting) return;
    const record = getTodayRecordForCurrentUser();
    const meta = getRecordSessionMeta(record);
    if (meta.hasOpenSession) {
      if (!appState.network.isAuthorizedWifi) {
        isPunchSubmitting = true;
        updateCheckinButtonState();
        let wifiOk = false;
        try {
          wifiOk = await verifyLiveWifiForPunch();
        } finally {
          isPunchSubmitting = false;
          updateCheckinButtonState();
        }
        if (!wifiOk) return;
      }
      openConfirmCheckoutModal(getRecordSessionMeta(getTodayRecordForCurrentUser()));
    } else {
      await performCheckinPunch();
    }
  }

  // ---------------------------------------------------------------------------
  // 7. Modern Date Range Picker & Dual-Month Calendar Engine (All 4 Views)
  // ---------------------------------------------------------------------------
  const THAI_SHORT_MONTHS = ['ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.', 'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.'];
  const DRP_WEEKDAYS_MON = ['จ', 'อ', 'พ', 'พฤ', 'ศ', 'ส', 'อา'];

  function toIsoYmd(d) {
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
  }

  function parseIsoLocal(iso) {
    if (!iso || typeof iso !== 'string') return null;
    const [y, m, d] = iso.split('-').map(Number);
    if (!y || !m || !d) return null;
    return new Date(y, m - 1, d);
  }

  function formatShortThaiDate(iso, includeYear = true) {
    const dt = parseIsoLocal(iso);
    if (!dt) return '-';
    const day = dt.getDate();
    const mon = THAI_SHORT_MONTHS[dt.getMonth()] || '';
    const yr = dt.getFullYear() + 543;
    return includeYear ? `${day} ${mon} ${yr}` : `${day} ${mon}`;
  }

  function formatRangeDisplayText(start, end, preset) {
    if (preset === 'all' || (!start && !end)) return 'ทั้งหมด (ทุกวัน)';
    if (start && (!end || start === end)) return formatShortThaiDate(start, true);
    if (start && end) {
      const sDt = parseIsoLocal(start);
      const eDt = parseIsoLocal(end);
      const sameYear = sDt && eDt && sDt.getFullYear() === eDt.getFullYear();
      return `${formatShortThaiDate(start, !sameYear)} – ${formatShortThaiDate(end, true)}`;
    }
    return formatShortThaiDate(start || end, true);
  }

  function computeDrpPresets() {
    const todayIso = getISODate();
    const todayDt = parseIsoLocal(todayIso) || new Date();
    const y = todayDt.getFullYear();
    const m = todayDt.getMonth();
    const d = todayDt.getDate();

    const yestDt = new Date(y, m, d - 1);
    // Monday-based week (Mon=0..Sun=6)
    const dowMon = (todayDt.getDay() + 6) % 7;
    const thisWeekStart = new Date(y, m, d - dowMon);
    const thisWeekEnd = new Date(thisWeekStart.getFullYear(), thisWeekStart.getMonth(), thisWeekStart.getDate() + 6);
    const lastWeekStart = new Date(thisWeekStart.getFullYear(), thisWeekStart.getMonth(), thisWeekStart.getDate() - 7);
    const lastWeekEnd = new Date(thisWeekStart.getFullYear(), thisWeekStart.getMonth(), thisWeekStart.getDate() - 1);

    const thisMonthStart = new Date(y, m, 1);
    const thisMonthEnd = new Date(y, m + 1, 0);
    const lastMonthStart = new Date(y, m - 1, 1);
    const lastMonthEnd = new Date(y, m, 0);

    const thisYearStart = new Date(y, 0, 1);
    const thisYearEnd = new Date(y, 11, 31);
    const lastYearStart = new Date(y - 1, 0, 1);
    const lastYearEnd = new Date(y - 1, 11, 31);

    const mk = (id, label, shortLabel, sDt, eDt) => {
      const s = sDt ? toIsoYmd(sDt) : null;
      const e = eDt ? toIsoYmd(eDt) : null;
      return {
        id,
        label,
        shortLabel,
        start: s,
        end: e,
        preview: id === 'all' ? 'ทุกช่วงเวลา' : formatRangeDisplayText(s, e, id)
      };
    };

    return [
      mk('today', 'วันนี้', 'วันนี้', todayDt, todayDt),
      mk('yesterday', 'เมื่อวาน', 'เมื่อวาน', yestDt, yestDt),
      mk('this_week', 'สัปดาห์นี้', 'สัปดาห์นี้', thisWeekStart, thisWeekEnd),
      mk('last_week', 'สัปดาห์ที่แล้ว', 'สัปดาห์ที่แล้ว', lastWeekStart, lastWeekEnd),
      mk('this_month', 'เดือนนี้', 'เดือนนี้', thisMonthStart, thisMonthEnd),
      mk('last_month', 'เดือนที่แล้ว', 'เดือนที่แล้ว', lastMonthStart, lastMonthEnd),
      mk('this_year', 'ปีนี้', 'ปีนี้', thisYearStart, thisYearEnd),
      mk('last_year', 'ปีที่แล้ว', 'ปีที่แล้ว', lastYearStart, lastYearEnd),
      mk('all', 'ทั้งหมด', 'ทั้งหมด', null, null)
    ];
  }

  function isDateInScopeRange(dateIso, scopeKey) {
    const sc = calState.scopes[scopeKey];
    if (!sc || sc.preset === 'all' || (!sc.start && !sc.end)) return true;
    if (!dateIso) return false;
    if (sc.start && dateIso < sc.start) return false;
    if (sc.end && dateIso > sc.end) return false;
    return true;
  }

  function initCalendarDates() {
    const map = getBangkokDateParts();
    const yr = Number(map.year);
    const mo = Number(map.month) - 1;
    const presets = computeDrpPresets();
    const thisMonthPreset = presets.find(p => p.id === 'this_month');

    Object.keys(calState.scopes).forEach(k => {
      const sc = calState.scopes[k];
      sc.viewYear = yr;
      sc.viewMonth = mo;
      if (sc.preset === 'this_month' && thisMonthPreset) {
        sc.start = thisMonthPreset.start;
        sc.end = thisMonthPreset.end;
      }
      if (k === 'export') {
        sc.draftStart = sc.start;
        sc.draftEnd = sc.end;
        sc.draftPreset = sc.preset;
      }
    });
    syncExportHiddenInputs();
  }

  function syncExportHiddenInputs() {
    const sc = calState.scopes.export;
    const elFrom = document.getElementById('export-date-from');
    const elTo = document.getElementById('export-date-to');
    if (elFrom) elFrom.value = sc.start || '';
    if (elTo) elTo.value = sc.end || '';
    updateExportMatchCountNote();
  }

  function updateExportMatchCountNote() {
    const note = document.getElementById('export-match-count-note');
    if (!note) return;
    const typeSel = document.getElementById('export-type-select')?.value || 'all';
    const matched = appState.attendance.filter(r => {
      if (typeSel === 'late' && r.status !== 'late') return false;
      return isDateInScopeRange(r.date, 'export');
    });
    const sc = calState.scopes.export;
    note.textContent = `พบข้อมูลตรงตามเงื่อนไข ${matched.length} รายการ (${formatRangeDisplayText(sc.start, sc.end, sc.preset)})`;
  }

  function applyScopeRange(scopeKey, start, end, presetId = 'custom') {
    const sc = calState.scopes[scopeKey];
    if (!sc) return;
    let s = start || null;
    let e = end || null;
    if (s && e && s > e) {
      const tmp = s; s = e; e = tmp;
    }
    sc.start = s;
    sc.end = e;
    sc.preset = presetId;
    if (s) {
      const dt = parseIsoLocal(s);
      if (dt) {
        sc.viewYear = dt.getFullYear();
        sc.viewMonth = dt.getMonth();
      }
    }
    if (scopeKey === 'export') {
      sc.draftStart = s;
      sc.draftEnd = e;
      sc.draftPreset = presetId;
      sc.pickingEnd = false;
      syncExportHiddenInputs();
      renderExportDatePickerSection();
    } else if (scopeKey === 'admin') {
      renderAdminAttendanceCalendarAndTable();
    } else if (scopeKey === 'emp') {
      renderEmployeeHistoryCalendarAndTable();
    } else if (scopeKey === 'reports') {
      renderReportsSummary();
    }
  }

  function renderDrpToolbar(containerId, scopeKey) {
    const el = document.getElementById(containerId);
    if (!el) return;
    const sc = calState.scopes[scopeKey];
    const presets = computeDrpPresets();
    const quickIds = ['today', 'yesterday', 'this_week', 'last_week', 'this_month', 'last_month', 'all'];
    const isPopoverOpen = calState.activePopoverScope === scopeKey;
    const labelText = formatRangeDisplayText(sc.start, sc.end, sc.preset);

    const quickHtml = quickIds.map(id => {
      const p = presets.find(x => x.id === id);
      if (!p) return '';
      const active = sc.preset === id ? 'active' : '';
      return `<button type="button" class="drp-quick-link ${active}" data-drp-quick="${id}">${escapeHtml(p.shortLabel)}</button>`;
    }).join('');

    const showTrigger = scopeKey !== 'export';

    el.innerHTML = `
      <div class="drp-quick-links" role="group" aria-label="ตัวเลือกช่วงวันที่ด่วน">${quickHtml}</div>
      ${showTrigger ? `
        <div class="drp-trigger-wrap">
          <button type="button" class="drp-input-trigger ${isPopoverOpen ? 'open' : ''}" data-drp-open="${scopeKey}" aria-label="เปิดปฏิทินเลือกช่วงวันที่">
            <svg class="drp-cal-icon" width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="4" width="18" height="18" rx="2" ry="2"/><line x1="16" y1="2" x2="16" y2="6"/><line x1="8" y1="2" x2="8" y2="6"/><line x1="3" y1="10" x2="21" y2="10"/></svg>
            <span>${escapeHtml(labelText)}</span>
            <svg class="drp-chevron" width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><polyline points="6 9 12 15 18 9"/></svg>
          </button>
        </div>
      ` : ''}
    `;

    el.querySelectorAll('button[data-drp-quick]').forEach(btn => {
      btn.addEventListener('click', () => {
        const pid = btn.getAttribute('data-drp-quick');
        const p = presets.find(x => x.id === pid);
        if (p) applyScopeRange(scopeKey, p.start, p.end, p.id);
      });
    });

    const openBtn = el.querySelector('button[data-drp-open]');
    if (openBtn) {
      openBtn.addEventListener('click', () => openDrpPopover(scopeKey));
    }
  }

  function buildSingleMonthGridHtml(year, month, effStart, effEnd, todayIso, recordsByDate, paneIndex) {
    const firstDt = new Date(year, month, 1);
    const daysInMonth = new Date(year, month + 1, 0).getDate();
    // Monday = 0 .. Sunday = 6
    const leading = (firstDt.getDay() + 6) % 7;
    const prevMonthLastDate = new Date(year, month, 0).getDate();
    const cells = [];

    for (let i = 0; i < 42; i++) {
      let cellDate;
      let isOutside = false;
      if (i < leading) {
        const dayNum = prevMonthLastDate - leading + 1 + i;
        cellDate = new Date(year, month - 1, dayNum);
        isOutside = true;
      } else if (i >= leading + daysInMonth) {
        const dayNum = i - (leading + daysInMonth) + 1;
        cellDate = new Date(year, month + 1, dayNum);
        isOutside = true;
      } else {
        const dayNum = i - leading + 1;
        cellDate = new Date(year, month, dayNum);
      }

      const iso = toIsoYmd(cellDate);
      const dayNum = cellDate.getDate();
      const isToday = iso === todayIso;
      const isStart = Boolean(effStart && iso === effStart);
      const isEnd = Boolean(effEnd && iso === effEnd);
      const inRange = Boolean(effStart && effEnd && iso > effStart && iso < effEnd);

      const classes = ['drp-day-cell'];
      if (isOutside) classes.push('outside');
      if (isToday) classes.push('is-today');
      if (isStart) classes.push('range-start');
      if (isEnd) classes.push('range-end');
      if (inRange) classes.push('in-range');

      const dayRecs = !isOutside ? (recordsByDate[iso] || []) : [];
      let dotHtml = '';
      if (dayRecs.length > 0) {
        const hasLate = dayRecs.some(r => r.status === 'late');
        dotHtml = `<span class="drp-day-dot ${hasLate ? 'late' : 'normal'}"></span>`;
      }

      cells.push(`
        <div class="${classes.join(' ')}" data-drp-date="${iso}">
          <button type="button" class="drp-day-btn" aria-label="${formatShortThaiDate(iso, true)}">
            <span>${dayNum}</span>
            ${dotHtml}
          </button>
        </div>
      `);
    }

    const monthTitle = `${THAI_MONTHS[month]} ${year + 543}`;
    const weekdaysHtml = DRP_WEEKDAYS_MON.map(w => `<span>${w}</span>`).join('');
    const secondClass = paneIndex === 1 ? 'drp-second-month' : '';

    return `
      <div class="drp-month-pane ${secondClass}">
        <div class="drp-month-header">
          <button type="button" class="drp-nav-circle" data-drp-nav="-1" aria-label="เดือนก่อนหน้า" title="เดือนก่อนหน้า">&lsaquo;</button>
          <span class="drp-month-title">${escapeHtml(monthTitle)}</span>
          <button type="button" class="drp-nav-circle" data-drp-nav="1" aria-label="เดือนถัดไป" title="เดือนถัดไป">&rsaquo;</button>
        </div>
        <div class="drp-weekdays">${weekdaysHtml}</div>
        <div class="drp-days-grid">${cells.join('')}</div>
      </div>
    `;
  }

  function syncDrpSelectionDom(mountEl, effStart, effEnd, draftPreset, pickingEnd) {
    if (!mountEl) return;
    mountEl.querySelectorAll('[data-drp-date]').forEach(c => {
      const dIso = c.getAttribute('data-drp-date');
      c.classList.toggle('range-start', Boolean(effStart && dIso === effStart));
      c.classList.toggle('range-end', Boolean(effEnd && dIso === effEnd));
      c.classList.toggle('in-range', Boolean(effStart && effEnd && dIso > effStart && dIso < effEnd));
    });
    mountEl.querySelectorAll('button[data-drp-preset]').forEach(btn => {
      btn.classList.toggle('active', btn.getAttribute('data-drp-preset') === draftPreset);
    });
    const boxes = mountEl.querySelectorAll('.drp-date-box');
    if (boxes.length >= 2) {
      boxes[0].textContent = draftPreset === 'all' && !effStart ? 'ทั้งหมด' : (effStart ? formatShortThaiDate(effStart, true) : 'วันเริ่มต้น');
      boxes[1].textContent = draftPreset === 'all' && !effEnd ? 'ทั้งหมด' : (effEnd ? formatShortThaiDate(effEnd, true) : 'วันสิ้นสุด');
      boxes[0].classList.toggle('active-pick', Boolean(!pickingEnd && effStart));
      boxes[1].classList.toggle('active-pick', Boolean(pickingEnd));
    }
  }

  function renderDrpPanelInto(mountEl, opts) {
    if (!mountEl) return;
    const {
      isInline,
      viewYear,
      viewMonth,
      draftStart,
      draftEnd,
      draftPreset,
      pickingEnd,
      hoverDate,
      records,
      getState,
      onPickPreset,
      onNavMonth,
      onClickDate,
      onHoverDate,
      onCancel,
      onConfirm
    } = opts;

    const presets = computeDrpPresets();
    const todayIso = getISODate();

    let effStart = draftStart;
    let effEnd = draftEnd;
    if (pickingEnd && draftStart && hoverDate) {
      if (hoverDate < draftStart) {
        effStart = hoverDate;
        effEnd = draftStart;
      } else {
        effStart = draftStart;
        effEnd = hoverDate;
      }
    }

    const recordsByDate = {};
    (records || []).forEach(r => {
      if (!r.date) return;
      if (!recordsByDate[r.date]) recordsByDate[r.date] = [];
      recordsByDate[r.date].push(r);
    });

    const nextMonthDt = new Date(viewYear, viewMonth + 1, 1);
    const pane1 = buildSingleMonthGridHtml(viewYear, viewMonth, effStart, effEnd, todayIso, recordsByDate, 0);
    const pane2 = buildSingleMonthGridHtml(nextMonthDt.getFullYear(), nextMonthDt.getMonth(), effStart, effEnd, todayIso, recordsByDate, 1);

    const presetsHtml = presets.map(p => `
      <button type="button" class="drp-preset-btn ${draftPreset === p.id ? 'active' : ''}" data-drp-preset="${p.id}">
        <span>${escapeHtml(p.label)}</span>
        <span class="drp-preset-preview">${escapeHtml(p.preview)}</span>
      </button>
    `).join('');

    const startBoxLabel = draftPreset === 'all' && !effStart ? 'ทั้งหมด' : (effStart ? formatShortThaiDate(effStart, true) : 'วันเริ่มต้น');
    const endBoxLabel = draftPreset === 'all' && !effEnd ? 'ทั้งหมด' : (effEnd ? formatShortThaiDate(effEnd, true) : 'วันสิ้นสุด');

    mountEl.innerHTML = `
      <div class="drp-panel ${isInline ? 'drp-inline' : ''}">
        <div class="drp-presets-col">
          ${presetsHtml}
        </div>
        <div class="drp-main-col">
          <div class="drp-months-wrap">
            ${pane1}
            ${pane2}
          </div>
          <div class="drp-footer">
            <div class="drp-range-boxes">
              <div class="drp-date-box ${!pickingEnd && effStart ? 'active-pick' : ''}">${escapeHtml(startBoxLabel)}</div>
              <span class="drp-range-sep">&ndash;</span>
              <div class="drp-date-box ${pickingEnd ? 'active-pick' : ''}">${escapeHtml(endBoxLabel)}</div>
            </div>
            <div class="drp-footer-actions">
              ${!isInline ? `<button type="button" class="drp-btn-cancel" data-drp-cancel="1">ยกเลิก</button>` : `<button type="button" class="drp-btn-cancel" data-drp-reset="1">รีเซ็ตเดือนนี้</button>`}
              <button type="button" class="drp-btn-confirm" data-drp-confirm="1">${isInline ? 'ใช้ช่วงเวลานี้' : 'ยืนยัน'}</button>
            </div>
          </div>
        </div>
      </div>
    `;

    mountEl.querySelectorAll('button[data-drp-preset]').forEach(btn => {
      btn.addEventListener('click', () => {
        const pid = btn.getAttribute('data-drp-preset');
        const found = presets.find(x => x.id === pid);
        if (found) onPickPreset(found);
      });
    });

    mountEl.querySelectorAll('button[data-drp-nav]').forEach(btn => {
      btn.addEventListener('click', () => {
        const delta = Number(btn.getAttribute('data-drp-nav') || 0);
        onNavMonth(delta);
      });
    });

    const canHover = window.matchMedia && window.matchMedia('(hover: hover)').matches;
    mountEl.querySelectorAll('[data-drp-date]').forEach(cell => {
      const iso = cell.getAttribute('data-drp-date');
      cell.addEventListener('click', () => onClickDate(iso));
      if (canHover) {
        cell.addEventListener('mouseenter', () => {
          const st = typeof getState === 'function' ? getState() : { draftStart, draftEnd, draftPreset, pickingEnd };
          if (st.pickingEnd && st.draftStart && onHoverDate) {
            onHoverDate(iso);
            let hStart = st.draftStart;
            let hEnd = iso;
            if (hEnd < hStart) {
              const tmp = hStart; hStart = hEnd; hEnd = tmp;
            }
            syncDrpSelectionDom(mountEl, hStart, hEnd, st.draftPreset, true);
          }
        });
      }
    });

    const cancelBtn = mountEl.querySelector('[data-drp-cancel]');
    if (cancelBtn && onCancel) cancelBtn.addEventListener('click', onCancel);

    const resetBtn = mountEl.querySelector('[data-drp-reset]');
    if (resetBtn) {
      resetBtn.addEventListener('click', () => {
        const tm = presets.find(x => x.id === 'this_month');
        if (tm) onPickPreset(tm);
      });
    }

    const confirmBtn = mountEl.querySelector('[data-drp-confirm]');
    if (confirmBtn && onConfirm) confirmBtn.addEventListener('click', onConfirm);
  }

  function openDrpPopover(scopeKey) {
    const sc = calState.scopes[scopeKey];
    if (!sc) return;
    calState.activePopoverScope = scopeKey;
    calState.draftStart = sc.start;
    calState.draftEnd = sc.end;
    calState.draftPreset = sc.preset || 'custom';
    calState.draftYear = sc.viewYear;
    calState.draftMonth = sc.viewMonth;
    calState.pickingEnd = false;
    calState.hoverDate = null;

    const backdrop = document.getElementById('drp-popover-backdrop');
    if (backdrop) backdrop.classList.add('active');
    renderActiveDrpPopover();
    renderAllDrpToolbars();
  }

  function closeDrpPopover() {
    calState.activePopoverScope = null;
    calState.pickingEnd = false;
    calState.hoverDate = null;
    const backdrop = document.getElementById('drp-popover-backdrop');
    if (backdrop) backdrop.classList.remove('active');
    renderAllDrpToolbars();
  }

  function renderAllDrpToolbars() {
    renderDrpToolbar('drp-toolbar-admin', 'admin');
    renderDrpToolbar('drp-toolbar-emp', 'emp');
    renderDrpToolbar('drp-toolbar-reports', 'reports');
    renderDrpToolbar('drp-toolbar-export', 'export');
  }

  function renderActiveDrpPopover() {
    const scopeKey = calState.activePopoverScope;
    const mount = document.getElementById('drp-popover-mount');
    if (!scopeKey || !mount) return;

    const records = scopeKey === 'emp'
      ? appState.attendance.filter(r => r.empCode === appState.currentUser.empCode)
      : appState.attendance;

    renderDrpPanelInto(mount, {
      isInline: false,
      viewYear: calState.draftYear,
      viewMonth: calState.draftMonth,
      draftStart: calState.draftStart,
      draftEnd: calState.draftEnd,
      draftPreset: calState.draftPreset,
      pickingEnd: calState.pickingEnd,
      hoverDate: calState.hoverDate,
      records,
      getState: () => ({
        draftStart: calState.draftStart,
        draftEnd: calState.draftEnd,
        draftPreset: calState.draftPreset,
        pickingEnd: calState.pickingEnd
      }),
      onPickPreset: (p) => {
        const prevY = calState.draftYear;
        const prevM = calState.draftMonth;
        calState.draftStart = p.start;
        calState.draftEnd = p.end;
        calState.draftPreset = p.id;
        calState.pickingEnd = false;
        calState.hoverDate = null;
        if (p.start) {
          const dt = parseIsoLocal(p.start);
          if (dt) {
            calState.draftYear = dt.getFullYear();
            calState.draftMonth = dt.getMonth();
          }
        }
        if (calState.draftYear !== prevY || calState.draftMonth !== prevM) {
          renderActiveDrpPopover();
        } else {
          syncDrpSelectionDom(mount, calState.draftStart, calState.draftEnd, calState.draftPreset, false);
        }
      },
      onNavMonth: (delta) => {
        const dt = new Date(calState.draftYear, calState.draftMonth + delta, 1);
        calState.draftYear = dt.getFullYear();
        calState.draftMonth = dt.getMonth();
        renderActiveDrpPopover();
      },
      onClickDate: (iso) => {
        if (!calState.pickingEnd || !calState.draftStart) {
          calState.draftStart = iso;
          calState.draftEnd = iso;
          calState.draftPreset = 'custom';
          calState.pickingEnd = true;
          calState.hoverDate = iso;
        } else {
          if (iso < calState.draftStart) {
            calState.draftEnd = calState.draftStart;
            calState.draftStart = iso;
          } else {
            calState.draftEnd = iso;
          }
          calState.draftPreset = 'custom';
          calState.pickingEnd = false;
          calState.hoverDate = null;
        }
        // Update classes & footer in-place without rebuilding DOM (zero flicker)
        syncDrpSelectionDom(mount, calState.draftStart, calState.draftEnd, calState.draftPreset, calState.pickingEnd);
      },
      onHoverDate: (iso) => {
        calState.hoverDate = iso;
      },
      onCancel: () => closeDrpPopover(),
      onConfirm: () => {
        const targetScope = calState.activePopoverScope;
        closeDrpPopover();
        applyScopeRange(targetScope, calState.draftStart, calState.draftEnd, calState.draftPreset);
      }
    });
  }

  function renderExportDatePickerSection() {
    renderDrpToolbar('drp-toolbar-export', 'export');
    const mount = document.getElementById('drp-inline-export');
    if (!mount) return;
    const sc = calState.scopes.export;

    renderDrpPanelInto(mount, {
      isInline: true,
      viewYear: sc.viewYear,
      viewMonth: sc.viewMonth,
      draftStart: sc.draftStart,
      draftEnd: sc.draftEnd,
      draftPreset: sc.draftPreset,
      pickingEnd: sc.pickingEnd,
      hoverDate: sc.hoverDate,
      records: appState.attendance,
      getState: () => ({
        draftStart: sc.draftStart,
        draftEnd: sc.draftEnd,
        draftPreset: sc.draftPreset,
        pickingEnd: sc.pickingEnd
      }),
      onPickPreset: (p) => {
        applyScopeRange('export', p.start, p.end, p.id);
      },
      onNavMonth: (delta) => {
        const dt = new Date(sc.viewYear, sc.viewMonth + delta, 1);
        sc.viewYear = dt.getFullYear();
        sc.viewMonth = dt.getMonth();
        renderExportDatePickerSection();
      },
      onClickDate: (iso) => {
        if (!sc.pickingEnd || !sc.draftStart) {
          sc.draftStart = iso;
          sc.draftEnd = iso;
          sc.draftPreset = 'custom';
          sc.pickingEnd = true;
          sc.hoverDate = iso;
          sc.start = iso;
          sc.end = iso;
          sc.preset = 'custom';
          syncExportHiddenInputs();
        } else {
          if (iso < sc.draftStart) {
            sc.draftEnd = sc.draftStart;
            sc.draftStart = iso;
          } else {
            sc.draftEnd = iso;
          }
          sc.draftPreset = 'custom';
          sc.pickingEnd = false;
          sc.hoverDate = null;
          sc.start = sc.draftStart;
          sc.end = sc.draftEnd;
          sc.preset = 'custom';
          syncExportHiddenInputs();
        }
        renderDrpToolbar('drp-toolbar-export', 'export');
        syncDrpSelectionDom(mount, sc.draftStart, sc.draftEnd, sc.draftPreset, sc.pickingEnd);
      },
      onHoverDate: (iso) => {
        sc.hoverDate = iso;
      },
      onConfirm: () => {
        applyScopeRange('export', sc.draftStart, sc.draftEnd, sc.draftPreset);
        showToast(`ตั้งค่าช่วงวันส่งออก: ${formatRangeDisplayText(sc.draftStart, sc.draftEnd, sc.draftPreset)}`, 'info');
      }
    });
    updateExportMatchCountNote();
  }

  function renderAdminAttendanceCalendarAndTable() {
    renderDrpToolbar('drp-toolbar-admin', 'admin');
    const sc = calState.scopes.admin;
    const banner = document.getElementById('admin-selected-date-banner');
    if (banner) {
      if (sc.preset !== 'all' && (sc.start || sc.end)) {
        banner.innerHTML = `
          <span>กำลังแสดงข้อมูลช่วงวันที่ <strong>${escapeHtml(formatRangeDisplayText(sc.start, sc.end, sc.preset))}</strong></span>
          <span class="badge badge-normal">กรองตามช่วงวันที่</span>
        `;
      } else {
        banner.innerHTML = `
          <span>กำลังแสดงบันทึกการลงเวลา <strong>ทั้งหมด (${appState.attendance.length} รายการ)</strong></span>
        `;
      }
    }
    renderAttendanceRecordsTable();
  }

  function renderEmployeeHistoryCalendarAndTable() {
    renderDrpToolbar('drp-toolbar-emp', 'emp');
    const sc = calState.scopes.emp;
    const empCode = appState.currentUser.empCode;
    const myRecords = appState.attendance.filter(r => r.empCode === empCode);
    const filtered = myRecords.filter(r => isDateInScopeRange(r.date, 'emp'));

    const banner = document.getElementById('emp-selected-date-banner');
    if (banner) {
      if (sc.preset !== 'all' && (sc.start || sc.end)) {
        banner.innerHTML = `
          <span>ประวัติการลงเวลาช่วงวันที่ <strong>${escapeHtml(formatRangeDisplayText(sc.start, sc.end, sc.preset))}</strong> (${filtered.length} รายการ)</span>
          <span class="badge badge-normal">กรองตามช่วงวันที่</span>
        `;
      } else {
        banner.innerHTML = `
          <span>บันทึกเวลาการทำงานย้อนหลังทั้งหมดของฉัน <strong>(${myRecords.length} รายการ)</strong></span>
        `;
      }
    }

    const tbody = document.getElementById('table-emp-full-history-tbody');
    if (!tbody) return;

    if (filtered.length === 0) {
      tbody.innerHTML = `<tr><td colspan="6" style="text-align:center; padding:36px; color:var(--text-muted);">${sc.preset !== 'all' ? 'ไม่พบรายการลงเวลาในช่วงวันที่เลือก' : 'ยังไม่มีประวัติการลงเวลาส่วนตัว'}</td></tr>`;
      return;
    }

    tbody.innerHTML = filtered.map(r => {
      const meta = getRecordSessionMeta(r);
      const lateFull = formatLateMinutesThai(r.lateMinutes, false);
      return `
        <tr>
          <td><strong>${escapeHtml(r.date)}</strong></td>
          <td><strong>${escapeHtml(meta.firstCheckIn || '-')}</strong></td>
          <td>${escapeHtml(meta.lastCompletedCheckOut || (meta.hasOpenSession ? 'กำลังทำงาน' : '-'))}</td>
          <td>${renderDurationCellHtml(r)}</td>
          <td>
            <span class="badge ${r.status === 'normal' ? 'badge-normal' : (r.status === 'late' ? 'badge-late' : 'badge-absent')}">
              <span class="badge-dot"></span>${r.status === 'normal' ? 'เข้างานปกติ' : (r.status === 'late' ? (lateFull ? `มาสาย (+${lateFull})` : 'มาสาย') : 'ขาดงาน')}
            </span>
          </td>
          <td><code>${escapeHtml(r.wifiSsid || '-')}</code></td>
        </tr>
      `;
    }).join('');
  }

  // ---------------------------------------------------------------------------
  // 8. Dashboards & Analytics Rendering
  // ---------------------------------------------------------------------------
  function calculateDashboardKPIs() {
    const today = getISODate();
    const todayRecords = appState.attendance.filter(r => r.date === today);
    const totalEmployees = appState.employees.length;

    if (totalEmployees === 0) {
      return { totalEmployees: 0, checkedIn: 0, late: 0, absent: 0, onLeave: 0, rate: 0 };
    }

    let checkedIn = 0;
    let late = 0;
    let absent = 0;
    let onLeave = 0;

    todayRecords.forEach(r => {
      if (r.checkIn) {
        checkedIn++;
        if (r.status === 'late') late++;
      } else if (r.status === 'leave') {
        onLeave++;
      } else if (r.status === 'absent') {
        absent++;
      }
    });

    const pending = totalEmployees - (checkedIn + onLeave + absent);
    if (pending > 0) absent += pending;

    const rate = totalEmployees > 0 ? Math.min(100, Math.round((checkedIn / totalEmployees) * 100)) : 0;
    return { totalEmployees, checkedIn, late, absent, onLeave, rate };
  }

  function renderAdminDashboard() {
    const kpis = calculateDashboardKPIs();

    const setTxt = (id, val) => { const el = document.getElementById(id); if (el) el.textContent = val; };
    setTxt('stat-total-emp', kpis.totalEmployees);
    setTxt('stat-checked-in', kpis.checkedIn);
    setTxt('stat-late-today', kpis.late);
    setTxt('stat-absent-today', kpis.absent);
    setTxt('stat-leave-today', kpis.onLeave);
    setTxt('gauge-rate-text', `${kpis.rate}%`);
    setTxt('stat-late-threshold-hint', `เกินเกณฑ์อนุโลม ${computeLateLimitText()} น.`);
    setTxt(
      'dashboard-shift-policy-note',
      `เกณฑ์เริ่มงาน: ${appState.settings.shiftStartTime} น. | เลิกงาน: ${appState.settings.shiftEndTime} น. | อนุโลมสาย: ${appState.settings.gracePeriodMinutes} นาที`
    );

    const elGaugeCircle = document.getElementById('gauge-progress-bar');
    if (elGaugeCircle) {
      const circumference = 427.25;
      elGaugeCircle.style.strokeDashoffset = circumference - (kpis.rate / 100) * circumference;
    }

    renderRecentCheckinsTable();
    renderAttendanceChart('daily');
  }

  function renderRecentCheckinsTable() {
    const tbody = document.getElementById('table-recent-checkins');
    if (!tbody) return;

    const today = getISODate();
    const records = appState.attendance.filter(r => r.date === today && r.checkIn).slice(0, 8);

    if (records.length === 0) {
      tbody.innerHTML = '<tr><td colspan="6" style="text-align:center; padding:28px; color:var(--text-muted);">ยังไม่มีรายการลงเวลาสำหรับวันนี้</td></tr>';
      return;
    }

    tbody.innerHTML = records.map(r => {
      const emp = appState.employees.find(e => e.code === r.empCode) || { nameTh: r.empCode, position: '-' };
      const lateFull = formatLateMinutesThai(r.lateMinutes, false);
      const badgeHtml = r.status === 'late'
        ? `<span class="badge badge-late"><span class="badge-dot"></span>${lateFull ? `สาย (+${lateFull})` : 'มาสาย'}</span>`
        : '<span class="badge badge-normal"><span class="badge-dot"></span>เข้างานปกติ</span>';

      const meta = getRecordSessionMeta(r);
      return `
        <tr>
          <td>
            <div class="table-user-cell">
              <div class="table-avatar">${escapeHtml(r.empCode.slice(-3))}</div>
              <div>
                <div class="table-user-title">${escapeHtml(emp.nameTh)}</div>
                <div class="table-user-sub">${escapeHtml(r.empCode)} • ${escapeHtml(emp.position)}</div>
              </div>
            </div>
          </td>
          <td><strong>${escapeHtml(meta.firstCheckIn || '-')}</strong></td>
          <td>${escapeHtml(meta.lastCompletedCheckOut || (meta.hasOpenSession ? 'กำลังทำงาน' : '-'))}</td>
          <td>${renderDurationCellHtml(r)}</td>
          <td>${badgeHtml}</td>
          <td><code>${escapeHtml(r.verifiedIp || '-')}</code></td>
        </tr>
      `;
    }).join('');
  }

  function renderAttendanceChart(type = 'daily') {
    const container = document.getElementById('chart-visual-container');
    if (!container) return;

    if (type === 'daily') {
      container.innerHTML = `
        <svg viewBox="0 0 600 200" style="width:100%; height:100%;" preserveAspectRatio="none">
          <defs>
            <linearGradient id="areaGradient" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stop-color="currentColor" stop-opacity="0.16"/>
              <stop offset="100%" stop-color="currentColor" stop-opacity="0.0"/>
            </linearGradient>
          </defs>
          <line x1="40" y1="30" x2="580" y2="30" stroke="var(--border-subtle)" stroke-dasharray="3 3"/>
          <line x1="40" y1="80" x2="580" y2="80" stroke="var(--border-subtle)" stroke-dasharray="3 3"/>
          <line x1="40" y1="130" x2="580" y2="130" stroke="var(--border-subtle)" stroke-dasharray="3 3"/>
          <line x1="40" y1="180" x2="580" y2="180" stroke="var(--border-strong)"/>
          <path d="M40,180 L40,160 Q120,140 200,90 T360,40 T480,75 T580,180 Z" fill="url(#areaGradient)"/>
          <path d="M40,160 Q120,140 200,90 T360,40 T480,75 T580,180" fill="none" stroke="var(--text-primary)" stroke-width="2.5"/>
          <circle cx="40" cy="160" r="4" fill="var(--text-primary)"/>
          <circle cx="200" cy="90" r="4" fill="var(--text-primary)"/>
          <circle cx="360" cy="40" r="5" fill="#10B981" stroke="var(--bg-surface)" stroke-width="2"/>
          <circle cx="480" cy="75" r="4" fill="#F59E0B"/>
          <text x="40" y="196" font-size="10" fill="var(--text-muted)" text-anchor="middle">08:00</text>
          <text x="200" y="196" font-size="10" fill="var(--text-muted)" text-anchor="middle">08:30</text>
          <text x="360" y="196" font-size="10" fill="var(--text-muted)" text-anchor="middle">${escapeHtml(appState.settings.shiftStartTime)} (เริ่มงาน)</text>
          <text x="480" y="196" font-size="10" fill="var(--text-muted)" text-anchor="middle">${escapeHtml(computeLateLimitText())} (เกณฑ์สาย)</text>
          <text x="580" y="196" font-size="10" fill="var(--text-muted)" text-anchor="middle">10:00+</text>
        </svg>
      `;
    } else {
      container.innerHTML = `
        <svg viewBox="0 0 600 200" style="width:100%; height:100%;" preserveAspectRatio="none">
          <g transform="translate(60, 20)">
            <rect x="0" y="30" width="36" height="130" fill="var(--text-primary)" rx="4" opacity="0.75"/>
            <rect x="55" y="42" width="36" height="118" fill="var(--text-primary)" rx="4" opacity="0.75"/>
            <rect x="110" y="20" width="36" height="140" fill="var(--text-primary)" rx="4" opacity="0.85"/>
            <rect x="165" y="48" width="36" height="112" fill="var(--text-primary)" rx="4" opacity="0.75"/>
            <rect x="220" y="12" width="36" height="148" fill="#10B981" rx="4"/>
            <rect x="275" y="32" width="36" height="128" fill="var(--text-primary)" rx="4" opacity="0.8"/>
            <rect x="330" y="24" width="36" height="136" fill="var(--text-primary)" rx="4" opacity="0.85"/>
            <rect x="385" y="38" width="36" height="122" fill="#F59E0B" rx="4"/>
          </g>
          <line x1="40" y1="180" x2="560" y2="180" stroke="var(--border-strong)"/>
          <text x="78" y="196" font-size="10" fill="var(--text-muted)" text-anchor="middle">พ.ค.</text>
          <text x="188" y="196" font-size="10" fill="var(--text-muted)" text-anchor="middle">ก.ค.</text>
          <text x="298" y="196" font-size="10" fill="var(--text-muted)" text-anchor="middle">ก.ย.</text>
          <text x="463" y="196" font-size="10" fill="var(--text-muted)" text-anchor="middle">เดือนปัจจุบัน</text>
        </svg>
      `;
    }
  }

  function getWeekDaysForOffset(weekOffset = 0) {
    const todayIso = getISODate();
    const [ty, tm, td] = todayIso.split('-').map(Number);
    const todayUtcMs = Date.UTC(ty, tm - 1, td);
    const dow = new Date(todayUtcMs).getUTCDay(); // 0=Sun..6=Sat
    const mondayDelta = dow === 0 ? -6 : 1 - dow;
    const mondayUtcMs = todayUtcMs + (mondayDelta + weekOffset * 7) * 86400000;

    const defs = [
      { key: 'Mon', shortTh: 'จ.', fullTh: 'จันทร์' },
      { key: 'Tue', shortTh: 'อ.', fullTh: 'อังคาร' },
      { key: 'Wed', shortTh: 'พ.', fullTh: 'พุธ' },
      { key: 'Thu', shortTh: 'พฤ.', fullTh: 'พฤหัสบดี' },
      { key: 'Fri', shortTh: 'ศ.', fullTh: 'ศุกร์' },
      { key: 'Sat', shortTh: 'ส.', fullTh: 'เสาร์' },
      { key: 'Sun', shortTh: 'อา.', fullTh: 'อาทิตย์' }
    ];

    return defs.map((def, idx) => {
      const dt = new Date(mondayUtcMs + idx * 86400000);
      const y = dt.getUTCFullYear();
      const mIdx = dt.getUTCMonth();
      const d = dt.getUTCDate();
      const iso = `${y}-${String(mIdx + 1).padStart(2, '0')}-${String(d).padStart(2, '0')}`;
      return {
        ...def,
        iso,
        year: y,
        monthIdx: mIdx,
        dayNum: d,
        shortDateLabel: `${d} ${THAI_MONTHS_SHORT[mIdx]}`,
        fullDateLabel: `วัน${def.fullTh}ที่ ${d} ${THAI_MONTHS[mIdx]} ${y + 543}`,
        isToday: iso === todayIso,
        isPast: iso < todayIso,
        isFuture: iso > todayIso
      };
    });
  }

  function formatWeekRangeThai(weekDays) {
    if (!weekDays || weekDays.length < 7) return '';
    const first = weekDays[0];
    const last = weekDays[6];
    if (first.year === last.year && first.monthIdx === last.monthIdx) {
      return `${first.dayNum} – ${last.dayNum} ${THAI_MONTHS_SHORT[last.monthIdx]} ${last.year + 543}`;
    }
    if (first.year === last.year) {
      return `${first.dayNum} ${THAI_MONTHS_SHORT[first.monthIdx]} – ${last.dayNum} ${THAI_MONTHS_SHORT[last.monthIdx]} ${last.year + 543}`;
    }
    return `${first.dayNum} ${THAI_MONTHS_SHORT[first.monthIdx]} ${first.year + 543} – ${last.dayNum} ${THAI_MONTHS_SHORT[last.monthIdx]} ${last.year + 543}`;
  }

  function renderWeeklyWorkSchedule() {
    const grid = document.getElementById('emp-weekly-schedule-grid');
    const meta = document.getElementById('emp-schedule-meta');
    const policyList = document.getElementById('checkin-policy-list');
    const rangeEl = document.getElementById('emp-schedule-week-range');
    const btnThisWeek = document.getElementById('btn-sched-this-week');
    const btnNextWeek = document.getElementById('btn-sched-next-week');
    const summaryMetricsEl = document.getElementById('emp-schedule-summary-metrics');
    const detailEl = document.getElementById('emp-schedule-day-detail');

    const s = appState.settings;
    const workDays = Array.isArray(s.workDays) ? s.workDays : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'];

    if (meta) {
      meta.textContent = `เวลาเข้างาน ${s.shiftStartTime} – ${s.shiftEndTime} น. • อนุโลมสาย ${s.gracePeriodMinutes} นาที (สายหลัง ${computeLateLimitText()} น.)`;
    }

    if (policyList) {
      policyList.innerHTML = `
        <li>ระบบตรวจสอบการเชื่อมต่อเครือข่าย Wi-Fi บริษัทผ่าน Subnet IP Allowlist ทางเซิร์ฟเวอร์โดยอัตโนมัติ</li>
        <li>เวลามาตรฐานดึงจาก Server Time (GMT+7 Asia/Bangkok) โดยตรงเพื่อความถูกต้องแม่นยำ</li>
        <li>เวลาเข้างานมาตรฐาน <strong>${escapeHtml(s.shiftStartTime)} – ${escapeHtml(s.shiftEndTime)} น.</strong> (อนุโลมสาย <strong>${escapeHtml(s.gracePeriodMinutes)} นาที</strong> — นับว่ามาสายหลัง <strong>${escapeHtml(computeLateLimitText())} น.</strong>)</li>
      `;
    }

    if (!grid) return;

    const weekDays = getWeekDaysForOffset(scheduleState.weekOffset);
    const empCode = appState.currentUser.empCode;
    const byDate = new Map();
    appState.attendance
      .filter(r => r.empCode === empCode && r.date)
      .forEach(r => byDate.set(r.date, r));

    if (rangeEl) rangeEl.textContent = formatWeekRangeThai(weekDays);
    if (btnThisWeek) btnThisWeek.disabled = scheduleState.weekOffset === 0;
    if (btnNextWeek) btnNextWeek.disabled = scheduleState.weekOffset >= 0;

    // Ensure selectedDate belongs to the displayed week
    const weekIsoSet = new Set(weekDays.map(d => d.iso));
    if (!scheduleState.selectedDate || !weekIsoSet.has(scheduleState.selectedDate)) {
      const todayItem = weekDays.find(d => d.isToday);
      if (todayItem) {
        scheduleState.selectedDate = todayItem.iso;
      } else {
        const lastAttended = [...weekDays].reverse().find(d => {
          const rec = byDate.get(d.iso);
          return rec && getRecordSessionMeta(rec).sessionCount > 0;
        });
        scheduleState.selectedDate = lastAttended ? lastAttended.iso : weekDays[0].iso;
      }
    }

    let workedDays = 0;
    let lateDays = 0;
    let totalWeekMinutes = 0;

    grid.innerHTML = weekDays.map(d => {
      const isWork = workDays.includes(d.key);
      const isSelected = d.iso === scheduleState.selectedDate;
      const rec = byDate.get(d.iso) || null;
      const recMeta = getRecordSessionMeta(rec);
      const hasAttended = recMeta.sessionCount > 0;

      if (hasAttended) {
        workedDays += 1;
        if (rec.status === 'late') lateDays += 1;
        totalWeekMinutes += computeRecordWorkMinutes(rec);
      }

      let overlayHtml = '';
      if (hasAttended) {
        const inShort = shortClock(recMeta.firstCheckIn);
        const outShort = recMeta.hasOpenSession
          ? 'กำลังทำงาน'
          : (recMeta.lastCompletedCheckOut ? shortClock(recMeta.lastCompletedCheckOut) : '-');
        const durMins = recMeta.hasOpenSession ? recMeta.liveTotalMinutes : computeRecordWorkMinutes(rec);
        const durText = formatMinutesToThaiDuration(durMins);
        const roundChip = recMeta.sessionCount > 1
          ? `<span class="rounds-chip">${recMeta.sessionCount} รอบ</span>`
          : '';
        const lateCompact = formatLateMinutesThai(rec.lateMinutes, true);
        const statusBadge = rec.status === 'late'
          ? `<span class="badge badge-late" style="font-size:10px; padding:1px 7px; align-self:flex-start;">${lateCompact ? `มาสาย +${lateCompact}` : 'มาสาย'}</span>`
          : `<span class="badge badge-normal" style="font-size:10px; padding:1px 7px; align-self:flex-start;">ปกติ</span>`;

        overlayHtml = `
          <div class="schedule-actual-box">
            <div class="schedule-actual-time">เข้า ${escapeHtml(inShort)} · ${recMeta.hasOpenSession ? escapeHtml(outShort) : `ออก ${escapeHtml(outShort)}`}</div>
            <div class="schedule-actual-dur"><span>${escapeHtml(durText)}</span>${roundChip}</div>
            ${statusBadge}
          </div>
        `;
      } else if (isWork) {
        const label = d.isPast ? 'ไม่มีบันทึก' : (d.isToday ? 'รอลงเวลา' : 'กำหนดการ');
        overlayHtml = `<div class="schedule-actual-box"><span class="schedule-pill-muted">${label}</span></div>`;
      } else {
        overlayHtml = `<div class="schedule-actual-box"><span class="schedule-pill-muted">OFF</span></div>`;
      }

      return `
        <button type="button"
          class="schedule-day-card ${isWork ? 'workday' : ''} ${d.isToday ? 'today-highlight' : ''} ${isSelected ? 'selected' : ''}"
          data-sched-date="${d.iso}"
          aria-pressed="${isSelected ? 'true' : 'false'}">
          <div class="schedule-day-top">
            <span class="schedule-day-name">${d.shortTh} ${d.shortDateLabel}</span>
            ${d.isToday ? '<span class="schedule-today-pill">วันนี้</span>' : ''}
          </div>
          ${isWork
            ? `<div class="schedule-day-hours">${escapeHtml(s.shiftStartTime)} – ${escapeHtml(s.shiftEndTime)}</div>`
            : `<div class="schedule-day-off">วันหยุด</div>`
          }
          ${overlayHtml}
        </button>
      `;
    }).join('');

    grid.querySelectorAll('button[data-sched-date]').forEach(btn => {
      btn.addEventListener('click', () => {
        scheduleState.selectedDate = btn.getAttribute('data-sched-date');
        renderWeeklyWorkSchedule();
      });
    });

    if (summaryMetricsEl) {
      const weekLabel = scheduleState.weekOffset === 0 ? 'รวมเวลาสัปดาห์นี้' : 'รวมเวลาสัปดาห์ที่เลือก';
      summaryMetricsEl.innerHTML = `
        <span>มาทำงาน <strong>${workedDays} วัน</strong></span>
        <span>มาสาย <strong style="color:${lateDays > 0 ? 'var(--status-late-text)' : 'var(--text-primary)'}">${lateDays} วัน</strong></span>
        <span>${weekLabel} <strong>${escapeHtml(formatMinutesToThaiDuration(totalWeekMinutes))}</strong></span>
      `;
    }

    if (detailEl) {
      const selDay = weekDays.find(d => d.iso === scheduleState.selectedDate) || weekDays[0];
      const isSelWork = workDays.includes(selDay.key);
      const selRec = byDate.get(selDay.iso) || null;
      const selMeta = getRecordSessionMeta(selRec);

      const shiftSubText = isSelWork
        ? `กะทำงานมาตรฐาน ${escapeHtml(s.shiftStartTime)} – ${escapeHtml(s.shiftEndTime)} น.`
        : 'วันหยุดประจำสัปดาห์';

      if (selMeta.sessionCount === 0) {
        const emptyMsg = selDay.isFuture
          ? (isSelWork ? `กำหนดการกะทำงานล่วงหน้า (${s.shiftStartTime} – ${s.shiftEndTime} น.)` : 'วันหยุดประจำสัปดาห์ตามกำหนดการ')
          : 'ไม่มีบันทึกการลงเวลาในวันนี้';
        detailEl.innerHTML = `
          <div class="schedule-detail-head">
            <div>
              <div class="schedule-detail-date">${escapeHtml(selDay.fullDateLabel)} (${selDay.iso})</div>
              <div class="schedule-detail-sub">${shiftSubText}</div>
            </div>
            <span class="schedule-pill-muted">${selDay.isFuture ? 'กำหนดการ' : (isSelWork ? 'ไม่มีบันทึก' : 'วันหยุด')}</span>
          </div>
          <div class="schedule-detail-empty">${escapeHtml(emptyMsg)}</div>
        `;
      } else {
        const totalMins = selMeta.hasOpenSession ? selMeta.liveTotalMinutes : computeRecordWorkMinutes(selRec);
        const selLateFull = formatLateMinutesThai(selRec.lateMinutes, false);
        const statusBadge = selRec.status === 'late'
          ? `<span class="badge badge-late"><span class="badge-dot"></span>${selLateFull ? `มาสาย (+${selLateFull})` : 'มาสาย'}</span>`
          : '<span class="badge badge-normal"><span class="badge-dot"></span>เข้างานปกติ</span>';

        const roundsHtml = selMeta.sessions.map(sess => {
          const isOpen = Boolean(sess.checkIn && !sess.checkOut);
          const durText = isOpen
            ? formatMinutesToThaiDuration(computeClockDiffMinutes(sess.checkIn, getFormattedCurrentTime()))
            : formatMinutesToThaiDuration(sess.workMinutes);
          const rangeHtml = isOpen
            ? `<span class="session-round-times">${escapeHtml(sess.checkIn)} – </span><span class="session-round-live-tag"><span class="clock-live-dot"></span>กำลังทำงาน...</span>`
            : `<span class="session-round-times">${escapeHtml(sess.checkIn)} – ${escapeHtml(sess.checkOut)}</span>`;
          return `
            <div class="session-round-row ${isOpen ? 'active-round' : ''}">
              <div class="session-round-left">
                <span class="session-round-badge">ครั้งที่ ${sess.round}</span>
                ${rangeHtml}
              </div>
              <span class="session-round-duration">${escapeHtml(durText)}</span>
            </div>
          `;
        }).join('');

        detailEl.innerHTML = `
          <div class="schedule-detail-head">
            <div>
              <div class="schedule-detail-date">${escapeHtml(selDay.fullDateLabel)} (${selDay.iso})</div>
              <div class="schedule-detail-sub">${shiftSubText}</div>
            </div>
            ${statusBadge}
          </div>
          <div class="schedule-detail-rounds">${roundsHtml}</div>
          <div class="schedule-detail-meta-row">
            <span>รวมเวลาทำงานวันนี้ (${selMeta.sessionCount} รอบ): <strong>${escapeHtml(formatMinutesToThaiDuration(totalMins))}</strong></span>
            <span>Wi-Fi: <code>${escapeHtml(selRec.wifiSsid || '-')}</code> · IP: <code>${escapeHtml(selRec.verifiedIp || '-')}</code></span>
          </div>
        `;
      }
    }
  }

  function renderEmployeeDashboard() {
    const empCode = appState.currentUser.empCode;
    const records = appState.attendance.filter(r => r.empCode === empCode);

    const onTimeCount = records.filter(r => r.status === 'normal').length;
    const lateCount = records.filter(r => r.status === 'late').length;
    const totalDays = records.length;
    const onTimePercent = totalDays > 0 ? Math.round((onTimeCount / totalDays) * 100) : 100;
    const totalMinutes = records.reduce((acc, r) => acc + computeRecordWorkMinutes(r), 0);

    const setTxt = (id, val) => { const el = document.getElementById(id); if (el) el.textContent = val; };
    setTxt('emp-dash-name', appState.currentUser.nameTh);
    setTxt('emp-dash-role', `${appState.currentUser.empCode} • ${appState.currentUser.position || 'พนักงาน'}`);
    setTxt('emp-dash-ontime-rate', `${onTimePercent}%`);
    setTxt('emp-dash-late-count', `${lateCount} ครั้ง`);
    setTxt('emp-dash-hours', formatMinutesToThaiDuration(totalMinutes));

    renderWeeklyWorkSchedule();

    const tbody = document.getElementById('table-emp-history-tbody');
    if (tbody) {
      if (records.length === 0) {
        tbody.innerHTML = '<tr><td colspan="6" style="text-align:center; padding:28px; color:var(--text-muted);">ยังไม่มีรายการลงเวลาของตนเอง</td></tr>';
      } else {
        tbody.innerHTML = records.slice(0, 10).map(r => {
          const meta = getRecordSessionMeta(r);
          const lateFull = formatLateMinutesThai(r.lateMinutes, false);
          return `
            <tr>
              <td><strong>${escapeHtml(r.date)}</strong></td>
              <td><strong>${escapeHtml(meta.firstCheckIn || '-')}</strong></td>
              <td>${escapeHtml(meta.lastCompletedCheckOut || (meta.hasOpenSession ? 'กำลังทำงาน' : '-'))}</td>
              <td>${renderDurationCellHtml(r)}</td>
              <td>
                <span class="badge ${r.status === 'normal' ? 'badge-normal' : (r.status === 'late' ? 'badge-late' : 'badge-absent')}">
                  <span class="badge-dot"></span>${r.status === 'normal' ? 'ปกติ' : (r.status === 'late' ? (lateFull ? `มาสาย (+${lateFull})` : 'มาสาย') : 'ขาดงาน')}
                </span>
              </td>
              <td><code>${escapeHtml(r.wifiSsid || '-')}</code></td>
            </tr>
          `;
        }).join('');
      }
    }
  }

  // ---------------------------------------------------------------------------
  // 9. Management Views: Employees, Wi-Fi, Records, Reports, Users
  // ---------------------------------------------------------------------------
  function renderEmployeesTable() {
    const tbody = document.getElementById('table-employees-tbody');
    if (!tbody) return;

    const searchTerm = (document.getElementById('input-search-employee')?.value || '').toLowerCase();

    const filtered = appState.employees.filter(e => {
      return (
        (e.nameTh || '').toLowerCase().includes(searchTerm) ||
        (e.nameEn || '').toLowerCase().includes(searchTerm) ||
        (e.code || '').toLowerCase().includes(searchTerm) ||
        (e.phone || '').toLowerCase().includes(searchTerm)
      );
    });

    if (filtered.length === 0) {
      tbody.innerHTML = `
        <tr>
          <td colspan="7" style="text-align:center; padding:48px 20px; color:var(--text-muted);">
            <div style="font-weight:600; font-size:15px; color:var(--text-primary); margin-bottom:6px;">ยังไม่มีข้อมูลพนักงานในระบบ</div>
            <div style="font-size:13px; margin-bottom:16px;">เริ่มต้นใช้งานจริงโดยกดปุ่ม "เพิ่มพนักงานใหม่" เพื่อสร้างรหัสพนักงานและรหัสผ่านเข้าสู่ระบบ</div>
            <button class="btn btn-primary btn-sm" onclick="window.WorktimeApp.openAddEmployeeModal()">+ เพิ่มพนักงานคนแรก</button>
          </td>
        </tr>
      `;
      return;
    }

    tbody.innerHTML = filtered.map(e => {
      const isSuspended = e.status === 'suspended';
      return `
        <tr>
          <td><code>${escapeHtml(e.code)}</code></td>
          <td>
            <div class="table-user-cell">
              <div class="table-avatar">${escapeHtml((e.code || 'WT').slice(-3))}</div>
              <div>
                <div class="table-user-title">${escapeHtml(e.nameTh)}</div>
                <div class="table-user-sub">${escapeHtml(e.nameEn || '')}</div>
              </div>
            </div>
          </td>
          <td>${escapeHtml(e.position || '-')}</td>
          <td>${escapeHtml(e.email || '-')}</td>
          <td class="tabular-nums">${escapeHtml(e.phone && e.phone !== '-' ? e.phone : '-')}</td>
          <td>
            <span class="badge ${isSuspended ? 'badge-absent' : 'badge-normal'}">
              <span class="badge-dot"></span>${isSuspended ? 'ระงับ' : 'ใช้งานอยู่'}
            </span>
          </td>
          <td>
            <div style="display:flex; gap:6px;">
              <button class="btn btn-secondary btn-sm" onclick="window.WorktimeApp.editEmployee(${e.id})">แก้ไข / รหัสผ่าน</button>
              <button class="btn btn-danger btn-sm" onclick="window.WorktimeApp.deleteEmployee(${e.id})">ลบ</button>
            </div>
          </td>
        </tr>
      `;
    }).join('');
  }

  function renderWifiNetworksTable() {
    const tbody = document.getElementById('table-wifi-tbody');
    if (!tbody) return;

    const isAdmin = appState.currentUser.role === 'admin';

    tbody.innerHTML = appState.wifiNetworks.map(n => {
      const isProtected = n.isPrimary || n.isLockedOnly || (n.ssid || '').toLowerCase() === 'chitholebrewing';
      const lockBadge = isProtected
        ? '<span class="badge badge-late" style="margin-left:6px; font-size:10.5px;">เครือข่ายหลัก</span>'
        : '';

      const actions = isAdmin
        ? `
          <div style="display:flex; gap:6px;">
            <button class="btn btn-secondary btn-sm" onclick="window.WorktimeApp.toggleWifiActive(${n.id})">${n.isActive ? 'ระงับ' : 'เปิดใช้'}</button>
            ${!isProtected ? `<button class="btn btn-danger btn-sm" onclick="window.WorktimeApp.deleteWifi(${n.id})">ลบ</button>` : ''}
          </div>
        `
        : '<span style="font-size:12px; color:var(--text-muted);">Admin เท่านั้น</span>';

      const ipDetailHtml = n.publicIp
        ? `<div><code>${escapeHtml(n.subnet || '-')}</code></div><div style="font-size:11px; color:var(--text-muted); margin-top:2px;">Public IP: <code>${escapeHtml(n.publicIp)}</code></div>`
        : `<code>${escapeHtml(n.subnet || '-')}</code>`;

      return `
        <tr>
          <td><strong>${escapeHtml(n.ssid)}</strong>${lockBadge}</td>
          <td><code>${escapeHtml(n.bssid || '-')}</code></td>
          <td>${ipDetailHtml}</td>
          <td><code>${escapeHtml(n.gateway || '-')}</code></td>
          <td>${escapeHtml(n.location || '-')}</td>
          <td>
            <span class="badge ${n.isActive ? 'badge-normal' : 'badge-absent'}">
              <span class="badge-dot"></span>${n.isActive ? 'อนุญาต' : 'ระงับ'}
            </span>
          </td>
          <td>${actions}</td>
        </tr>
      `;
    }).join('');
  }

  function renderAttendanceRecordsTable() {
    const tbody = document.getElementById('table-records-tbody');
    if (!tbody) return;

    const searchTerm = (document.getElementById('input-search-records')?.value || '').toLowerCase();
    const statusFilter = document.getElementById('select-filter-record-status')?.value || 'all';

    const filtered = appState.attendance.filter(r => {
      const emp = appState.employees.find(e => e.code === r.empCode) || { nameTh: '' };
      const matchDate = isDateInScopeRange(r.date, 'admin');
      const matchSearch = (r.empCode || '').toLowerCase().includes(searchTerm) || (emp.nameTh || '').toLowerCase().includes(searchTerm);
      const matchStatus = statusFilter === 'all' || r.status === statusFilter;
      return matchDate && matchSearch && matchStatus;
    });

    if (filtered.length === 0) {
      const hasRange = calState.scopes.admin.preset !== 'all';
      tbody.innerHTML = `<tr><td colspan="8" style="text-align:center; padding:36px; color:var(--text-muted);">${hasRange ? 'ไม่พบรายการลงเวลาในช่วงวันที่เลือก' : 'ยังไม่มีประวัติการลงเวลาในระบบ'}</td></tr>`;
      return;
    }

    tbody.innerHTML = filtered.map(r => {
      const emp = appState.employees.find(e => e.code === r.empCode) || { nameTh: r.empCode };

      let badgeHtml = '<span class="badge badge-normal"><span class="badge-dot"></span>ปกติ</span>';
      const lateFull = formatLateMinutesThai(r.lateMinutes, false);
      if (r.status === 'late') badgeHtml = `<span class="badge badge-late"><span class="badge-dot"></span>${lateFull ? `มาสาย (+${lateFull})` : 'มาสาย'}</span>`;
      else if (r.status === 'absent') badgeHtml = '<span class="badge badge-absent"><span class="badge-dot"></span>ขาดงาน</span>';
      else if (r.status === 'leave') badgeHtml = '<span class="badge badge-leave"><span class="badge-dot"></span>ลางาน</span>';

      const meta = getRecordSessionMeta(r);
      return `
        <tr>
          <td><strong>${escapeHtml(r.date)}</strong></td>
          <td><code>${escapeHtml(r.empCode)}</code></td>
          <td>${escapeHtml(emp.nameTh)}</td>
          <td><strong>${escapeHtml(meta.firstCheckIn || '-')}</strong></td>
          <td>${escapeHtml(meta.lastCompletedCheckOut || (meta.hasOpenSession ? 'กำลังทำงาน' : '-'))}</td>
          <td>${renderDurationCellHtml(r)}</td>
          <td>${badgeHtml}</td>
          <td>
            <div style="font-size:11.5px; font-weight:600;">${escapeHtml(r.wifiSsid || '-')}</div>
            <div style="font-size:11px; color:var(--text-muted); font-family:monospace;">${escapeHtml(r.verifiedIp || '-')}</div>
          </td>
        </tr>
      `;
    }).join('');
  }

  async function renderReportsSummary() {
    if (appState.currentUser.role !== 'admin') return;

    renderDrpToolbar('drp-toolbar-reports', 'reports');
    const sc = calState.scopes.reports;
    const badge = document.getElementById('report-month-badge');
    if (badge) {
      badge.textContent = formatRangeDisplayText(sc.start, sc.end, sc.preset);
    }

    const rangeRecs = appState.attendance.filter(r => isDateInScopeRange(r.date, 'reports'));
    const map = new Map();
    appState.employees.forEach(e => {
      map.set(e.code, {
        empCode: e.code,
        nameTh: e.nameTh,
        totalDays: 0,
        normalDays: 0,
        lateDays: 0,
        totalLateMinutes: 0,
        totalWorkMinutes: 0,
        totalOtMinutes: 0
      });
    });
    rangeRecs.forEach(r => {
      if (!map.has(r.empCode)) {
        map.set(r.empCode, {
          empCode: r.empCode,
          nameTh: r.empCode,
          totalDays: 0,
          normalDays: 0,
          lateDays: 0,
          totalLateMinutes: 0,
          totalWorkMinutes: 0,
          totalOtMinutes: 0
        });
      }
      const entry = map.get(r.empCode);
      entry.totalDays++;
      if (r.status === 'late') {
        entry.lateDays++;
        entry.totalLateMinutes += Number(r.lateMinutes || 0);
      } else if (r.status === 'normal') {
        entry.normalDays++;
      }
      entry.totalWorkMinutes += computeRecordWorkMinutes(r);
      entry.totalOtMinutes += computeRecordOtMinutes(r);
    });
    const summary = Array.from(map.values()).map(item => ({
      ...item,
      totalWorkText: formatMinutesToThaiDuration(item.totalWorkMinutes),
      totalOtText: formatOtDurationThai(item.totalOtMinutes)
    }));

    appState.reportSummary = summary;

    const totalDays = summary.reduce((s, x) => s + (x.totalDays || 0), 0);
    const totalNormal = summary.reduce((s, x) => s + (x.normalDays || 0), 0);
    const totalLate = summary.reduce((s, x) => s + (x.lateDays || 0), 0);
    const totalWorkMins = summary.reduce((s, x) => s + (x.totalWorkMinutes || 0), 0);
    const totalOtMins = summary.reduce((s, x) => s + (x.totalOtMinutes || 0), 0);

    const setTxt = (id, val) => { const el = document.getElementById(id); if (el) el.textContent = val; };
    setTxt('report-kpi-days', `${totalDays} วัน`);
    setTxt('report-kpi-normal', `${totalNormal} ครั้ง`);
    setTxt('report-kpi-late', `${totalLate} ครั้ง`);
    setTxt('report-kpi-worktime', formatMinutesToThaiDuration(totalWorkMins));
    setTxt('report-kpi-ot-sub', totalOtMins > 0 ? `รวมทำงานล่วงเวลา (OT): ${formatOtDurationThai(totalOtMins)}` : 'คำนวณจากเวลาเข้า–ออกจริง');

    const tbody = document.getElementById('table-reports-summary-tbody');
    if (!tbody) return;

    if (summary.length === 0) {
      tbody.innerHTML = '<tr><td colspan="8" style="text-align:center; padding:36px; color:var(--text-muted);">ยังไม่มีข้อมูลสรุปการเข้างานในเดือนที่เลือก</td></tr>';
      return;
    }

    tbody.innerHTML = summary.map(row => {
      const durationText = row.totalWorkText || formatMinutesToThaiDuration(row.totalWorkMinutes || 0);
      const lateTotalText = row.totalLateText || formatLateMinutesThai(row.totalLateMinutes || 0, false) || '-';
      const otTotalText = row.totalOtMinutes > 0 ? formatOtDurationThai(row.totalOtMinutes) : '-';
      const otCellHtml = row.totalOtMinutes > 0
        ? `<span class="badge" style="background:rgba(139,92,246,0.14); color:#7C3AED; border:1px solid rgba(139,92,246,0.32);">${escapeHtml(otTotalText)}</span>`
        : '<span style="color:var(--text-muted);">-</span>';
      return `
        <tr>
          <td><code>${escapeHtml(row.empCode)}</code></td>
          <td><strong>${escapeHtml(row.nameTh)}</strong></td>
          <td><strong>${row.totalDays || 0} วัน</strong></td>
          <td><span class="badge badge-normal">${row.normalDays || 0} ครั้ง</span></td>
          <td><span class="badge ${row.lateDays > 0 ? 'badge-late' : 'badge-normal'}">${row.lateDays || 0} ครั้ง</span></td>
          <td>${escapeHtml(lateTotalText)}</td>
          <td><strong>${escapeHtml(durationText)}</strong></td>
          <td>${otCellHtml}</td>
        </tr>
      `;
    }).join('');
  }

  function renderUserAccountsTable() {
    const tbody = document.getElementById('table-users-tbody');
    if (!tbody) return;

    if (appState.userAccounts.length === 0) {
      tbody.innerHTML = '<tr><td colspan="6" style="text-align:center; padding:32px; color:var(--text-muted);">ยังไม่มีบัญชีผู้ใช้งาน</td></tr>';
      return;
    }

    tbody.innerHTML = appState.userAccounts.map(u => {
      const isPrimaryAdmin = (u.username || '').toLowerCase() === 'admin';
      const isSuspended = u.status === 'suspended';
      const roleClass = u.role === 'admin' ? 'portal-admin' : 'portal-employee';
      return `
        <tr>
          <td><strong>${escapeHtml(u.username)}</strong></td>
          <td>${escapeHtml(u.nameTh || '-')} <span style="color:var(--text-muted);">(${escapeHtml(u.empCode || '-')})</span></td>
          <td><span class="brand-badge ${roleClass}">${escapeHtml((u.role || 'employee').toUpperCase())}</span></td>
          <td>
            <span class="badge ${isSuspended ? 'badge-absent' : 'badge-normal'}">
              <span class="badge-dot"></span>${isSuspended ? 'ระงับการใช้งาน' : 'ใช้งานอยู่'}
            </span>
          </td>
          <td><span style="font-size:12px; color:var(--text-muted);">${escapeHtml(u.lastLogin || '-')}</span></td>
          <td>
            <div style="display:flex; gap:6px;">
              <button class="btn btn-secondary btn-sm" onclick="window.WorktimeApp.editUser(${u.id})">แก้ไขสิทธิ์ / รหัส</button>
              ${!isPrimaryAdmin ? `<button class="btn btn-danger btn-sm" onclick="window.WorktimeApp.deleteUser(${u.id})">ลบ</button>` : ''}
            </div>
          </td>
        </tr>
      `;
    }).join('');
  }

  function hydrateWorkingSettingsForm() {
    const s = appState.settings;
    const elStart = document.getElementById('setting-shift-start');
    const elEnd = document.getElementById('setting-shift-end');
    const elOtStart = document.getElementById('setting-ot-start');
    const elOtStep = document.getElementById('setting-ot-step');
    const elGrace = document.getElementById('setting-grace-period');
    const elMinHrs = document.getElementById('setting-min-hours');
    const elStrict = document.getElementById('setting-strict-wifi');

    if (elStart) elStart.value = s.shiftStartTime || '16:30';
    if (elEnd) elEnd.value = s.shiftEndTime || '00:30';
    if (elOtStart) elOtStart.value = s.otStartTime || s.shiftEndTime || '00:30';
    if (elOtStep) elOtStep.value = String(Number(s.otStepMinutes || 30));
    if (elGrace) elGrace.value = Number(s.gracePeriodMinutes ?? 15);
    if (elMinHrs) elMinHrs.value = Number(s.minWorkHours ?? 8);
    if (elStrict) elStrict.checked = s.requireWifiStrict !== false;

    const workDays = Array.isArray(s.workDays) ? s.workDays : ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'];
    document.querySelectorAll('input[data-workday]').forEach(cb => {
      cb.checked = workDays.includes(cb.getAttribute('data-workday'));
    });
  }

  function renderAllViews() {
    renderAdminDashboard();
    renderEmployeeDashboard();
    renderEmployeesTable();
    renderWifiNetworksTable();
    renderAdminAttendanceCalendarAndTable();
    renderEmployeeHistoryCalendarAndTable();
    renderReportsSummary();
    renderExportDatePickerSection();
    renderUserAccountsTable();
    hydrateWorkingSettingsForm();
    updateWifiUI();
    updateCheckinButtonState();
  }

  // ---------------------------------------------------------------------------
  // 10. Excel / CSV Export (Includes "ชั่วโมง นาที" formatted column)
  // ---------------------------------------------------------------------------
  function csvCell(value) {
    let str = String(value ?? '');
    if (/^[=+\-@\t\r]/.test(str)) {
      str = `'${str}`;
    }
    return `"${str.replace(/"/g, '""')}"`;
  }

  function exportAttendanceToExcel(reportType = 'monthly') {
    if (reportType !== 'personal' && !requireAdmin()) return;

    let records = [...appState.attendance];

    if (reportType === 'personal') {
      records = records.filter(r => r.empCode === appState.currentUser.empCode && isDateInScopeRange(r.date, 'emp'));
    } else if (reportType === 'daily') {
      const today = getISODate();
      records = records.filter(r => r.date === today);
    } else if (reportType === 'monthly') {
      records = records.filter(r => isDateInScopeRange(r.date, 'reports'));
    } else if (reportType === 'records') {
      records = records.filter(r => isDateInScopeRange(r.date, 'admin'));
    } else if (reportType === 'custom') {
      const typeSel = document.getElementById('export-type-select')?.value || 'all';
      if (typeSel === 'late') {
        records = records.filter(r => r.status === 'late');
      }
      records = records.filter(r => isDateInScopeRange(r.date, 'export'));
    }

    const gmt7DateCompact = getISODate().replace(/-/g, '');
    const filename = `Worktime_${reportType}_${gmt7DateCompact}.csv`;

    let csvContent = '\uFEFF';
    csvContent += 'ลำดับ,วันที่,รหัสพนักงาน,ชื่อ-นามสกุล,เข้างานครั้งแรก,ออกงานล่าสุด,จำนวนรอบ,รายละเอียดรอบการลงเวลา,ระยะเวลาทำงานรวม (ชั่วโมง นาที),ชั่วโมงทศนิยม,ล่วงเวลา OT (ชั่วโมง นาที),OT (ชั่วโมงทศนิยม),สถานะ,IP เครือข่าย,SSID Wi-Fi\n';

    records.forEach((r, idx) => {
      const emp = appState.employees.find(e => e.code === r.empCode) || { nameTh: r.empCode };
      const lateFull = formatLateMinutesThai(r.lateMinutes, false);
      const statusBase = r.status === 'normal'
        ? 'ปกติ'
        : (r.status === 'late' ? (lateFull ? `มาสาย (${lateFull})` : 'มาสาย') : (r.status === 'leave' ? 'ลางาน' : 'ขาดงาน'));
      const statusTh = r.autoClosed ? `${statusBase} [ตัดรอบอัตโนมัติ 05:00]` : statusBase;
      const meta = getRecordSessionMeta(r);
      const totalMins = computeRecordWorkMinutes(r);
      const durationTh = meta.sessionCount > 0 && totalMins > 0
        ? formatMinutesToThaiDuration(totalMins)
        : formatRecordDuration(r);
      const otMins = computeRecordOtMinutes(r);
      const otDurationTh = otMins > 0 ? formatOtDurationThai(otMins) : '-';
      const otHoursDecimal = Number((otMins / 60).toFixed(2));
      const roundsDetail = formatRoundsBreakdownText(r);

      const row = [
        idx + 1,
        csvCell(r.date || ''),
        csvCell(r.empCode || ''),
        csvCell(emp.nameTh || ''),
        csvCell(meta.firstCheckIn || '-'),
        csvCell(meta.lastCompletedCheckOut || '-'),
        meta.sessionCount,
        csvCell(roundsDetail),
        csvCell(durationTh),
        Number((totalMins / 60).toFixed(2)),
        csvCell(otDurationTh),
        otHoursDecimal,
        csvCell(statusTh),
        csvCell(r.verifiedIp || '-'),
        csvCell(r.wifiSsid || '-')
      ];
      csvContent += row.join(',') + '\n';
    });

    const blob = new Blob([csvContent], { type: 'text/csv;charset=utf-8;' });
    const objectUrl = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = objectUrl;
    link.download = filename;
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
    setTimeout(() => URL.revokeObjectURL(objectUrl), 1000);

    showToast(`ส่งออกไฟล์ ${filename} (${records.length} รายการ) เรียบร้อยแล้ว`, 'success');
  }

  // ---------------------------------------------------------------------------
  // 11. Authentication, Strict Role Separation & Navigation
  // ---------------------------------------------------------------------------
  const ADMIN_ONLY_VIEWS = [
    'view-admin-dashboard',
    'view-employees',
    'view-attendance-records',
    'view-reports',
    'view-export-excel',
    'view-wifi-networks',
    'view-working-settings',
    'view-user-accounts'
  ];

  function getAvatarInitials(nameTh, empCode) {
    if (!nameTh) return (empCode || 'WT').slice(0, 2).toUpperCase();
    const cleaned = nameTh.replace(/\(.*?\)/g, '').trim();
    if (cleaned.includes('ผู้ดูแล')) return 'AD';
    return cleaned.slice(0, 2).toUpperCase();
  }

  function applyRoleUI(role) {
    const isAdmin = role === 'admin';
    document.documentElement.setAttribute('data-auth-role', isAdmin ? 'admin' : 'employee');
    document.documentElement.classList.remove('auth-hydrating');
    document.body.classList.toggle('portal-employee', !isAdmin);

    const initials = getAvatarInitials(appState.currentUser.nameTh, appState.currentUser.empCode);
    const setTxt = (id, val) => { const el = document.getElementById(id); if (el) el.textContent = val; };
    setTxt('header-user-avatar', initials);
    setTxt('user-profile-name', appState.currentUser.nameTh);
    setTxt('user-profile-role', isAdmin ? 'Administrator' : `${appState.currentUser.empCode} • พนักงาน`);
    setTxt('profile-card-avatar', initials);
    setTxt('profile-card-name', appState.currentUser.nameTh);
    setTxt('profile-card-meta', `รหัส: ${appState.currentUser.empCode} • ${appState.currentUser.position || (isAdmin ? 'Administrator' : 'พนักงาน')}`);

    const profBadge = document.getElementById('profile-card-badge');
    if (profBadge) {
      profBadge.textContent = isAdmin ? 'ADMINISTRATOR' : 'EMPLOYEE';
      profBadge.className = `brand-badge ${isAdmin ? 'portal-admin' : 'portal-employee'}`;
    }
    const profEmail = document.getElementById('profile-email-input');
    if (profEmail) profEmail.value = appState.currentUser.email || '-';
    const profPhone = document.getElementById('profile-phone-input');
    if (profPhone) profPhone.value = appState.currentUser.phone || '-';

    document.querySelectorAll('.admin-only-nav').forEach(el => {
      el.style.display = isAdmin ? 'block' : 'none';
    });
    document.querySelectorAll('.employee-only-nav').forEach(el => {
      el.style.display = isAdmin ? 'none' : 'block';
    });
  }

  function applyAuthLayout(isLoggedIn) {
    document.documentElement.classList.remove('auth-hydrating');
    document.documentElement.classList.toggle('pre-auth-locked', !isLoggedIn);
    document.body.classList.toggle('auth-locked', !isLoggedIn);
    if (!isLoggedIn) {
      document.documentElement.removeAttribute('data-auth-role');
      document.querySelectorAll('.view-container').forEach(el => el.classList.remove('active-view'));
      const loginView = document.getElementById('view-login');
      if (loginView) loginView.classList.add('active-view');
    } else {
      const role = appState.currentUser.role === 'admin' ? 'admin' : 'employee';
      document.documentElement.setAttribute('data-auth-role', role);
      const loginView = document.getElementById('view-login');
      if (loginView) loginView.classList.remove('active-view');
    }
  }

  function resolveInitialViewForRole(role) {
    const defaultView = role === 'admin' ? 'view-admin-dashboard' : 'view-checkin';
    try {
      const savedView = sessionStorage.getItem(WORKTIME_ACTIVE_VIEW_KEY);
      if (savedView && savedView !== 'view-login' && document.getElementById(savedView)) {
        if (role !== 'admin' && ADMIN_ONLY_VIEWS.includes(savedView)) {
          return defaultView;
        }
        return savedView;
      }
    } catch (_) {}
    return defaultView;
  }

  function logout() {
    clearSession();
    applyAuthLayout(false);
    const passInput = document.getElementById('login-password');
    if (passInput) passInput.value = '';
    const errBox = document.getElementById('login-error-box');
    if (errBox) {
      errBox.textContent = '';
      errBox.classList.remove('visible');
    }
    showToast('ออกจากระบบเรียบร้อยแล้ว', 'info');
  }

  function switchView(viewId, options = {}) {
    if (appState.currentUser.role !== 'admin' && ADMIN_ONLY_VIEWS.includes(viewId)) {
      showToast('หน้านี้สงวนสิทธิ์เฉพาะผู้ดูแลระบบ (Admin) เท่านั้น', 'error');
      switchView('view-checkin', options);
      return;
    }

    document.querySelectorAll('.view-container').forEach(el => el.classList.remove('active-view'));
    document.querySelectorAll('.nav-link').forEach(el => {
      el.classList.remove('active');
      el.removeAttribute('aria-current');
    });

    const targetView = document.getElementById(viewId);
    if (targetView) targetView.classList.add('active-view');

    if (viewId && viewId !== 'view-login') {
      try { sessionStorage.setItem(WORKTIME_ACTIVE_VIEW_KEY, viewId); } catch (_) {}
    }

    const activeNav = document.querySelector(`.nav-link[data-view="${viewId}"]`);
    if (activeNav) {
      activeNav.classList.add('active');
      activeNav.setAttribute('aria-current', 'page');
    }

    const sidebar = document.getElementById('sidebar');
    if (sidebar) sidebar.classList.remove('mobile-open');

    if (viewId === 'view-admin-dashboard') renderAdminDashboard();
    if (viewId === 'view-employee-dashboard') renderEmployeeDashboard();
    if (viewId === 'view-checkin') updateCheckinButtonState();
    if (viewId === 'view-employees') renderEmployeesTable();
    if (viewId === 'view-attendance-records') renderAdminAttendanceCalendarAndTable();
    if (viewId === 'view-attendance-history') renderEmployeeHistoryCalendarAndTable();
    if (viewId === 'view-reports') renderReportsSummary();
    if (viewId === 'view-export-excel') renderExportDatePickerSection();
    if (viewId === 'view-wifi-networks') renderWifiNetworksTable();
    if (viewId === 'view-working-settings') hydrateWorkingSettingsForm();
    if (viewId === 'view-user-accounts') renderUserAccountsTable();

    if (!options.instant) {
      window.scrollTo({ top: 0, behavior: 'smooth' });
      const viewport = document.querySelector('.main-viewport');
      if (viewport && typeof viewport.scrollTo === 'function') {
        viewport.scrollTo({ top: 0, behavior: 'smooth' });
      }
    }
  }

  // ---------------------------------------------------------------------------
  // 12. Modals & CRUD Handlers
  // ---------------------------------------------------------------------------
  function openModal(modalId) {
    if (['modal-add-wifi', 'modal-add-employee', 'modal-add-user'].includes(modalId) && !requireAdmin()) {
      return;
    }
    const modal = document.getElementById(modalId);
    if (modal) modal.classList.add('active');
  }

  function closeModal(modalId) {
    const modal = document.getElementById(modalId);
    if (modal) modal.classList.remove('active');
    if (modalId === 'modal-add-employee') {
      editingEmployeeId = null;
      const form = document.getElementById('form-add-employee');
      if (form) form.reset();
    }
    if (modalId === 'modal-add-user') {
      editingUserId = null;
      const form = document.getElementById('form-add-user');
      if (form) form.reset();
    }
  }

  function openAddEmployeeModal() {
    if (!requireAdmin()) return;
    editingEmployeeId = null;
    const title = document.getElementById('modal-add-emp-title');
    if (title) title.textContent = 'เพิ่มพนักงานใหม่';
    const form = document.getElementById('form-add-employee');
    if (form) form.reset();
    openModal('modal-add-employee');
  }

  function openAddUserModal() {
    if (!requireAdmin()) return;
    editingUserId = null;
    const title = document.getElementById('modal-add-user-title');
    if (title) title.textContent = 'สร้างบัญชีผู้ใช้ใหม่';
    const form = document.getElementById('form-add-user');
    if (form) form.reset();
    const userInput = document.getElementById('add-user-username');
    if (userInput) userInput.readOnly = false;
    openModal('modal-add-user');
  }

  async function persistWifiNetworks() {
    if (!isHttpOrigin()) return { ok: true };
    try {
      const res = await apiFetch('/api/wifi/networks', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(appState.wifiNetworks)
      });
      const data = await res.json().catch(() => ({}));
      if (!res.ok || data.success === false) {
        return { ok: false, status: res.status, message: data.message || 'ไม่สามารถบันทึกเครือข่าย Wi-Fi ได้' };
      }
      return { ok: true };
    } catch (_) {
      return { ok: false, message: 'ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์เพื่อบันทึก Wi-Fi ได้' };
    }
  }

  async function saveNewWifi() {
    if (!requireAdmin()) return;
    const ssid = (document.getElementById('add-wifi-ssid')?.value || '').trim();
    const publicIp = (document.getElementById('add-wifi-public-ip')?.value || '').trim();
    const subnet = (document.getElementById('add-wifi-subnet')?.value || '').trim();
    const gateway = (document.getElementById('add-wifi-gateway')?.value || '').trim() || '-';
    const location = (document.getElementById('add-wifi-location')?.value || '').trim() || 'Wi-Fi สำรอง / สาขา';

    if (!ssid) {
      showToast('กรุณากรอกชื่อ Wi-Fi (SSID)', 'warning');
      return;
    }

    const prevSnapshot = [...appState.wifiNetworks];
    const newId = appState.wifiNetworks.length ? Math.max(...appState.wifiNetworks.map(n => n.id)) + 1 : 1;
    appState.wifiNetworks.push({
      id: newId,
      ssid,
      bssid: '-',
      subnet: subnet || '-',
      publicIp: publicIp || '',
      gateway,
      location,
      isActive: true,
      isPrimary: false
    });

    const saved = await persistWifiNetworks();
    if (!saved.ok) {
      appState.wifiNetworks = prevSnapshot;
      if (saved.status !== 401) showToast(saved.message, 'error');
      return;
    }

    renderWifiNetworksTable();
    closeModal('modal-add-wifi');
    ['add-wifi-ssid', 'add-wifi-public-ip', 'add-wifi-subnet', 'add-wifi-gateway', 'add-wifi-location'].forEach(id => {
      const el = document.getElementById(id);
      if (el) el.value = '';
    });
    showToast(`เพิ่มเครือข่าย Wi-Fi "${ssid}" เรียบร้อยแล้ว`, 'success');
    refreshLiveNetwork(false, { retryIfUnauthorized: true });
  }

  let pendingConfirmResolver = null;

  function showConfirmDialog({
    title = 'ยืนยันการลบข้อมูล',
    message = 'คุณแน่ใจหรือไม่ที่จะดำเนินการนี้?',
    detail = '',
    subnote = 'การดำเนินการนี้ไม่สามารถย้อนกลับได้',
    confirmText = 'ยืนยันการลบ',
    cancelText = 'ยกเลิก'
  } = {}) {
    return new Promise((resolve) => {
      const overlay = document.getElementById('modal-app-confirm');
      if (!overlay) {
        resolve(false);
        return;
      }
      if (pendingConfirmResolver) {
        pendingConfirmResolver(false);
        pendingConfirmResolver = null;
      }
      const titleEl = document.getElementById('modal-app-confirm-title');
      const msgEl = document.getElementById('app-confirm-message');
      const detailEl = document.getElementById('app-confirm-detail');
      const subEl = document.getElementById('app-confirm-subnote');
      const btnCancel = document.getElementById('btn-app-confirm-cancel');
      const btnOk = document.getElementById('btn-app-confirm-ok');

      if (titleEl) titleEl.textContent = title;
      if (msgEl) msgEl.textContent = message;
      if (detailEl) {
        if (detail) {
          detailEl.textContent = detail;
          detailEl.style.display = 'block';
        } else {
          detailEl.textContent = '';
          detailEl.style.display = 'none';
        }
      }
      if (subEl) {
        subEl.textContent = subnote;
        subEl.style.display = subnote ? 'block' : 'none';
      }
      if (btnCancel) btnCancel.textContent = cancelText;
      if (btnOk) btnOk.textContent = confirmText;

      const finish = (result) => {
        if (!pendingConfirmResolver) return;
        const r = pendingConfirmResolver;
        pendingConfirmResolver = null;
        closeModal('modal-app-confirm');
        document.removeEventListener('keydown', onKey);
        overlay.removeEventListener('click', onBackdrop);
        if (btnCancel) btnCancel.onclick = null;
        if (btnOk) btnOk.onclick = null;
        r(result);
      };
      const onKey = (e) => {
        if (e.key === 'Escape') finish(false);
      };
      const onBackdrop = (e) => {
        if (e.target === overlay) finish(false);
      };

      pendingConfirmResolver = resolve;
      if (btnCancel) btnCancel.onclick = () => finish(false);
      if (btnOk) btnOk.onclick = () => finish(true);
      document.addEventListener('keydown', onKey);
      overlay.addEventListener('click', onBackdrop);
      openModal('modal-app-confirm');
    });
  }

  async function deleteWifi(id) {
    if (!requireAdmin()) return;
    const net = appState.wifiNetworks.find(n => n.id === id);
    if (!net) return;
    if (net.isPrimary || (net.ssid || '').toLowerCase() === 'chitholebrewing') {
      showToast('ไม่สามารถลบเครือข่ายหลัก chitholebrewing ได้', 'warning');
      return;
    }
    const ok = await showConfirmDialog({
      title: 'ยืนยันการลบเครือข่าย Wi-Fi',
      message: 'คุณต้องการลบเครือข่าย Wi-Fi นี้ออกจากรายการที่อนุญาตใช่หรือไม่?',
      detail: `${net.ssid}${net.publicIp ? ` · Public IP: ${net.publicIp}` : ''}`,
      confirmText: 'ยืนยันการลบ'
    });
    if (ok) {
      const prevSnapshot = [...appState.wifiNetworks];
      appState.wifiNetworks = appState.wifiNetworks.filter(n => n.id !== id);
      const saved = await persistWifiNetworks();
      if (!saved.ok) {
        appState.wifiNetworks = prevSnapshot;
        if (saved.status !== 401) showToast(saved.message, 'error');
        return;
      }
      renderWifiNetworksTable();
      showToast(`ลบเครือข่าย Wi-Fi "${net.ssid}" เรียบร้อยแล้ว`, 'success');
    }
  }

  // ---------------------------------------------------------------------------
  // 13. Backend Sync (Authenticated & Role-Scoped Only)
  // ---------------------------------------------------------------------------
  async function initDataFromBackend() {
    if (!isHttpOrigin() || !authToken) return;
    const isAdmin = appState.currentUser.role === 'admin';
    try {
      const requests = [
        apiFetch('/api/attendance').catch(() => null),
        apiFetch('/api/wifi/networks').catch(() => null),
        apiFetch('/api/settings').catch(() => null)
      ];
      if (isAdmin) {
        requests.push(
          apiFetch('/api/employees').catch(() => null),
          apiFetch('/api/attendance/logs').catch(() => null),
          apiFetch('/api/users').catch(() => null)
        );
      }

      const [attRes, wifiRes, setRes, empRes, logRes, userRes] = await Promise.all(requests);
      if (!authToken) return;

      if (attRes && attRes.ok) {
        const att = await attRes.json();
        if (Array.isArray(att)) appState.attendance = att;
      }
      if (wifiRes && wifiRes.ok) {
        const wifis = await wifiRes.json();
        if (Array.isArray(wifis) && wifis.length > 0) appState.wifiNetworks = wifis;
      }
      if (setRes && setRes.ok) {
        const settings = await setRes.json();
        if (settings && typeof settings === 'object') {
          appState.settings = { ...appState.settings, ...settings };
        }
      }
      if (isAdmin) {
        if (empRes && empRes.ok) {
          const emps = await empRes.json();
          if (Array.isArray(emps)) appState.employees = emps;
        }
        if (logRes && logRes.ok) {
          const logs = await logRes.json();
          if (Array.isArray(logs)) appState.attendanceLogs = logs;
        }
        if (userRes && userRes.ok) {
          const users = await userRes.json();
          if (Array.isArray(users) && users.length > 0) appState.userAccounts = users;
        }
      }

      renderAllViews();
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // 14. Theme & Command Palette
  // ---------------------------------------------------------------------------
  function setTheme(theme) {
    document.documentElement.setAttribute('data-theme', theme);
    const themeMeta = document.querySelector('meta[name="theme-color"]');
    if (themeMeta) {
      themeMeta.setAttribute('content', theme === 'dark' ? '#090C10' : '#F8F9FA');
    }
    try {
      localStorage.setItem('worktime_theme', theme);
      localStorage.setItem('worktime-theme', theme);
    } catch (_) {}
  }

  function initThemeManager() {
    const btnThemeToggle = document.getElementById('btn-theme-toggle');
    let savedTheme = null;
    try { savedTheme = localStorage.getItem('worktime_theme') || localStorage.getItem('worktime-theme'); } catch (_) {}
    const systemPrefersDark = window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches;
    setTheme(savedTheme || (systemPrefersDark ? 'dark' : 'light'));

    const handleThemeToggleClick = () => {
      const current = document.documentElement.getAttribute('data-theme') || 'light';
      const next = current === 'dark' ? 'light' : 'dark';
      setTheme(next);
      showToast(`สลับธีมเป็น: ${next === 'dark' ? 'Dark Mode' : 'Light Mode'}`, 'info');
    };
    if (btnThemeToggle) {
      btnThemeToggle.addEventListener('click', handleThemeToggleClick);
    }
    const btnLoginThemeToggle = document.getElementById('btn-login-theme-toggle');
    if (btnLoginThemeToggle) {
      btnLoginThemeToggle.addEventListener('click', handleThemeToggleClick);
    }
  }

  const COMMAND_ITEMS = [
    { id: 'checkin', employeeOnly: true, category: 'การลงเวลา', title: 'ลงเวลาเข้า–ออกงานตอนนี้ (Check-in / Check-out)', icon: '⏱', action: () => { switchView('view-checkin'); } },
    { id: 'nav-emp-dash', employeeOnly: true, category: 'การนำทาง', title: 'ตารางเวลางาน & สรุปส่วนตัว', icon: '📅', action: () => { switchView('view-employee-dashboard'); } },
    { id: 'nav-emp-hist', employeeOnly: true, category: 'การนำทาง', title: 'ประวัติการลงเวลาส่วนตัว', icon: '🕒', action: () => { switchView('view-attendance-history'); } },
    { id: 'nav-admin', adminOnly: true, category: 'การนำทาง', title: 'ไปที่ Admin Dashboard', icon: '📊', action: () => { switchView('view-admin-dashboard'); } },
    { id: 'nav-records', adminOnly: true, category: 'การนำทาง', title: 'ปฏิทินลงเวลารายวัน (Attendance Calendar)', icon: '📅', action: () => { switchView('view-attendance-records'); } },
    { id: 'nav-employees', adminOnly: true, category: 'การนำทาง', title: 'จัดการข้อมูลพนักงาน (Employees)', icon: '👥', action: () => { switchView('view-employees'); } },
    { id: 'nav-wifi', adminOnly: true, category: 'การนำทาง', title: 'จัดการเครือข่าย Wi-Fi', icon: '📶', action: () => { switchView('view-wifi-networks'); } },
    { id: 'nav-reports', adminOnly: true, category: 'การนำทาง', title: 'รายงานสรุปการเข้างาน', icon: '📈', action: () => { switchView('view-reports'); } },
    { id: 'nav-settings', adminOnly: true, category: 'การตั้งค่า', title: 'กำหนดเวลาทำงาน & เกณฑ์สาย', icon: '⚙', action: () => { switchView('view-working-settings'); } },
    { id: 'nav-users', adminOnly: true, category: 'การตั้งค่า', title: 'จัดการบัญชี & สิทธิ์ผู้ใช้', icon: '🛡', action: () => { switchView('view-user-accounts'); } },
    { id: 'action-wifi-refresh', category: 'การทำงานด่วน', title: 'ตรวจจับสถานะ Wi-Fi สด (Live Check)', icon: '🔄', action: () => { refreshLiveNetwork(true); } },
    { id: 'action-theme', category: 'การทำงานด่วน', title: 'สลับธีม สว่าง / มืด (Toggle Theme)', icon: '🌓', action: () => {
      const current = document.documentElement.getAttribute('data-theme') || 'light';
      setTheme(current === 'dark' ? 'light' : 'dark');
    }},
    { id: 'action-logout', category: 'บัญชีผู้ใช้', title: 'ออกจากระบบ (Logout)', icon: '🚪', action: () => { logout(); } }
  ];

  function getRoleFilteredCommands() {
    const isAdmin = appState.currentUser.role === 'admin';
    return COMMAND_ITEMS.filter(c => {
      if (c.adminOnly && !isAdmin) return false;
      if (c.employeeOnly && isAdmin) return false;
      return true;
    });
  }

  function initCommandPalette() {
    const backdrop = document.getElementById('modal-command-palette');
    const searchInput = document.getElementById('cmd-palette-search-input');
    const resultsContainer = document.getElementById('cmd-palette-results');
    const btnTrigger = document.getElementById('btn-cmd-palette-trigger');
    if (!backdrop || !searchInput || !resultsContainer) return;

    let selectedIdx = 0;
    let filtered = [];

    function renderList() {
      if (filtered.length === 0) {
        resultsContainer.innerHTML = '<div style="padding:20px; text-align:center; color:var(--text-muted); font-size:13px;">ไม่พบคำสั่งที่ค้นหา</div>';
        return;
      }
      let html = '';
      let lastCat = '';
      filtered.forEach((cmd, idx) => {
        if (cmd.category !== lastCat) {
          lastCat = cmd.category;
          html += `<div class="cmd-group-label">${escapeHtml(lastCat)}</div>`;
        }
        html += `
          <div class="cmd-palette-item ${idx === selectedIdx ? 'selected' : ''}" data-cmd-index="${idx}">
            <div class="cmd-palette-item-content">
              <span>${cmd.icon}</span>
              <span>${escapeHtml(cmd.title)}</span>
            </div>
            <span class="kbd-shortcut">↵</span>
          </div>
        `;
      });
      resultsContainer.innerHTML = html;
      resultsContainer.querySelectorAll('.cmd-palette-item').forEach(el => {
        el.addEventListener('click', () => {
          const i = parseInt(el.getAttribute('data-cmd-index'), 10);
          if (filtered[i]) {
            backdrop.classList.remove('active');
            filtered[i].action();
          }
        });
      });
    }

    function openPalette() {
      if (document.body.classList.contains('auth-locked') || document.documentElement.classList.contains('pre-auth-locked')) return;
      backdrop.classList.add('active');
      searchInput.value = '';
      filtered = getRoleFilteredCommands();
      selectedIdx = 0;
      renderList();
      setTimeout(() => searchInput.focus(), 40);
    }

    if (btnTrigger) btnTrigger.addEventListener('click', openPalette);

    window.addEventListener('keydown', (e) => {
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') {
        e.preventDefault();
        if (backdrop.classList.contains('active')) backdrop.classList.remove('active');
        else openPalette();
      } else if (e.key === 'Escape' && backdrop.classList.contains('active')) {
        backdrop.classList.remove('active');
      }
    });

    backdrop.addEventListener('click', (e) => {
      if (e.target === backdrop) backdrop.classList.remove('active');
    });

    searchInput.addEventListener('input', (e) => {
      const q = e.target.value.trim().toLowerCase();
      const base = getRoleFilteredCommands();
      filtered = q ? base.filter(c => c.title.toLowerCase().includes(q) || c.category.toLowerCase().includes(q)) : base;
      selectedIdx = 0;
      renderList();
    });

    searchInput.addEventListener('keydown', (e) => {
      if (e.key === 'ArrowDown' && filtered.length) {
        e.preventDefault();
        selectedIdx = (selectedIdx + 1) % filtered.length;
        renderList();
      } else if (e.key === 'ArrowUp' && filtered.length) {
        e.preventDefault();
        selectedIdx = (selectedIdx - 1 + filtered.length) % filtered.length;
        renderList();
      } else if (e.key === 'Enter' && filtered[selectedIdx]) {
        e.preventDefault();
        const cmd = filtered[selectedIdx];
        backdrop.classList.remove('active');
        cmd.action();
      }
    });
  }

  // ---------------------------------------------------------------------------
  // 15. App Boot Initialization & Event Bindings (Safe even if script loads after DOMContentLoaded)
  // ---------------------------------------------------------------------------
  let appBooted = false;
  function bootWorktimeApp() {
    if (appBooted) return;
    appBooted = true;
    initCalendarDates();
    syncServerClock();
    startClock();
    refreshLiveNetwork(false);

    if (isHttpOrigin()) {
      // Only poll periodically while authorized so we never pin a stale 4G/other-Wi-Fi HTTP/2 socket alive on iOS!
      setInterval(() => {
        if (document.visibilityState === 'visible' && !isPunchSubmitting && appState.network.isAuthorizedWifi) {
          refreshLiveNetwork(false);
        }
      }, 15000);
      const triggerNetworkRecheck = () => {
        if (document.visibilityState !== 'visible') return;
        refreshLiveNetwork(false, { retryIfUnauthorized: true });
        setTimeout(() => {
          if (document.visibilityState === 'visible' && !appState.network.isAuthorizedWifi) {
            refreshLiveNetwork(false, { retryIfUnauthorized: true });
          }
        }, 1200);
      };
      window.addEventListener('online', triggerNetworkRecheck);
      window.addEventListener('focus', triggerNetworkRecheck);
      window.addEventListener('pageshow', triggerNetworkRecheck);
      document.addEventListener('visibilitychange', () => {
        if (document.visibilityState === 'visible') triggerNetworkRecheck();
      });
    }

    // Single Check-in / Check-out cycling button
    const btnCheckin = document.getElementById('btn-main-checkin');
    if (btnCheckin) btnCheckin.addEventListener('click', handleCheckinButtonClick);

    // Sidebar Navigation Links
    document.querySelectorAll('.nav-link').forEach(link => {
      link.addEventListener('click', (e) => {
        e.preventDefault();
        const viewId = e.currentTarget.dataset.view;
        if (viewId) switchView(viewId);
      });
    });

    // Mobile Menu Toggle
    const btnMobileMenu = document.getElementById('btn-mobile-menu');
    const sidebar = document.getElementById('sidebar');
    if (btnMobileMenu && sidebar) {
      btnMobileMenu.addEventListener('click', () => sidebar.classList.toggle('mobile-open'));
    }

    // Chart Tabs
    document.querySelectorAll('.chart-tab-btn').forEach(btn => {
      btn.addEventListener('click', (e) => {
        document.querySelectorAll('.chart-tab-btn').forEach(b => b.classList.remove('active'));
        e.currentTarget.classList.add('active');
        renderAttendanceChart(e.currentTarget.dataset.chart);
      });
    });

    // Employee search
    const inputSearchEmp = document.getElementById('input-search-employee');
    if (inputSearchEmp) inputSearchEmp.addEventListener('input', renderEmployeesTable);

    // Attendance records search, filter & calendar controls
    const inputSearchRec = document.getElementById('input-search-records');
    const selectFilterRec = document.getElementById('select-filter-record-status');
    if (inputSearchRec) inputSearchRec.addEventListener('input', renderAttendanceRecordsTable);
    if (selectFilterRec) selectFilterRec.addEventListener('change', renderAttendanceRecordsTable);

    const bindClick = (id, fn) => { const el = document.getElementById(id); if (el) el.addEventListener('click', fn); };

    const exportTypeSelect = document.getElementById('export-type-select');
    if (exportTypeSelect) {
      exportTypeSelect.addEventListener('change', () => updateExportMatchCountNote());
    }

    const drpBackdrop = document.getElementById('drp-popover-backdrop');
    if (drpBackdrop) {
      drpBackdrop.addEventListener('click', (e) => {
        if (e.target === drpBackdrop) closeDrpPopover();
      });
    }

    // Employee Weekly Work Schedule navigation controls
    bindClick('btn-sched-prev-week', () => {
      scheduleState.weekOffset -= 1;
      scheduleState.selectedDate = null;
      renderWeeklyWorkSchedule();
    });
    bindClick('btn-sched-this-week', () => {
      scheduleState.weekOffset = 0;
      scheduleState.selectedDate = getISODate();
      renderWeeklyWorkSchedule();
    });
    bindClick('btn-sched-next-week', () => {
      if (scheduleState.weekOffset < 0) {
        scheduleState.weekOffset += 1;
        scheduleState.selectedDate = null;
        renderWeeklyWorkSchedule();
      }
    });

    // Modal close triggers
    document.querySelectorAll('[data-close-modal]').forEach(btn => {
      btn.addEventListener('click', (e) => closeModal(e.currentTarget.dataset.closeModal));
    });
    window.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') {
        document.querySelectorAll('.modal-overlay.active').forEach(m => m.classList.remove('active'));
        if (calState.activePopoverScope) closeDrpPopover();
      }
    });

    // Add / Edit Employee Form (supports ID & Password on both Add and Edit)
    const formAddEmp = document.getElementById('form-add-employee');
    if (formAddEmp) {
      formAddEmp.addEventListener('submit', async (e) => {
        e.preventDefault();
        if (!requireAdmin()) return;
        const code = document.getElementById('add-emp-code').value.trim();
        const nameTh = document.getElementById('add-emp-name-th').value.trim();
        const nameEn = document.getElementById('add-emp-name-en').value.trim();
        const position = document.getElementById('add-emp-position').value.trim();
        const email = document.getElementById('add-emp-email').value.trim();
        const phone = (document.getElementById('add-emp-phone')?.value || '').trim();
        const password = (document.getElementById('add-emp-password')?.value || '').trim();

        if (editingEmployeeId !== null) {
          const targetId = editingEmployeeId;
          const payload = { code, nameTh, nameEn: nameEn || nameTh, position, email, phone };
          if (password) payload.password = password;

          const idx = appState.employees.findIndex(emp => emp.id === targetId);
          if (isHttpOrigin()) {
            try {
              const res = await apiFetch(`/api/employees/${targetId}`, {
                method: 'PUT',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify(payload)
              });
              const json = await res.json().catch(() => ({}));
              if (!res.ok || !json.success) {
                if (res.status !== 401) showToast(json.message || 'ไม่สามารถอัปเดตข้อมูลพนักงานได้', 'error');
                return;
              }
              if (idx >= 0) {
                appState.employees[idx] = json.employee || { ...appState.employees[idx], ...payload };
              }
            } catch (_) {
              showToast('ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์เพื่ออัปเดตข้อมูลพนักงานได้', 'error');
              return;
            }
          } else if (idx >= 0) {
            appState.employees[idx] = { ...appState.employees[idx], ...payload };
          }
          closeModal('modal-add-employee');
          renderEmployeesTable();
          showToast(`อัปเดตข้อมูล ${nameTh} สำเร็จ`, 'success');
          return;
        }

        let newEmp = {
          id: Date.now(),
          code: code || `WT-${String(appState.employees.length + 1).padStart(3, '0')}`,
          nameTh,
          nameEn: nameEn || nameTh,
          position: position || 'พนักงาน',
          email,
          password: password || code,
          phone,
          status: 'active',
          joinDate: getISODate()
        };

        if (isHttpOrigin()) {
          try {
            const res = await apiFetch('/api/employees', {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify(newEmp)
            });
            const data = await res.json().catch(() => ({}));
            if (!res.ok || !data.success) {
              if (res.status !== 401) showToast(data.message || 'ไม่สามารถเพิ่มข้อมูลพนักงานได้', 'error');
              return;
            }
            if (data.employee) newEmp = data.employee;
          } catch (_) {
            showToast('ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์เพื่อเพิ่มข้อมูลพนักงานได้', 'error');
            return;
          }
        }

        appState.employees.push(newEmp);
        closeModal('modal-add-employee');
        renderEmployeesTable();
        renderAdminDashboard();
        showToast(`เพิ่มพนักงาน ${nameTh} (${newEmp.code}) สำเร็จ`, 'success');
      });
    }

    // Add / Edit User Account Form (persisted via /api/users)
    const formAddUser = document.getElementById('form-add-user');
    if (formAddUser) {
      formAddUser.addEventListener('submit', async (e) => {
        e.preventDefault();
        if (!requireAdmin()) return;
        const username = document.getElementById('add-user-username').value.trim();
        const empCode = document.getElementById('add-user-empcode').value.trim() || username.toUpperCase();
        const nameTh = document.getElementById('add-user-nameth').value.trim() || username;
        const role = document.getElementById('add-user-role').value;
        const status = document.getElementById('add-user-status').value;
        const password = document.getElementById('add-user-password').value.trim();

        if (!username) {
          showToast('กรุณากรอกชื่อผู้ใช้ (Username)', 'warning');
          return;
        }

        if (editingUserId !== null) {
          const targetId = editingUserId;
          const payload = { username, empCode, nameTh, role, status };
          if (password) payload.password = password;

          if (isHttpOrigin()) {
            try {
              const res = await apiFetch(`/api/users/${targetId}`, {
                method: 'PUT',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify(payload)
              });
              const data = await res.json().catch(() => ({}));
              if (!res.ok || !data.success) {
                if (res.status !== 401) showToast(data.message || 'ไม่สามารถอัปเดตบัญชีผู้ใช้ได้', 'error');
                return;
              }
              const idx = appState.userAccounts.findIndex(u => u.id === targetId);
              if (idx >= 0 && data.user) appState.userAccounts[idx] = data.user;
            } catch (_) {
              showToast('ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์ได้', 'error');
              return;
            }
          } else {
            const idx = appState.userAccounts.findIndex(u => u.id === targetId);
            if (idx >= 0) appState.userAccounts[idx] = { ...appState.userAccounts[idx], ...payload };
          }
          closeModal('modal-add-user');
          renderUserAccountsTable();
          showToast(`อัปเดตบัญชี ${username} เรียบร้อยแล้ว`, 'success');
          return;
        }

        const payload = { username, empCode, nameTh, role, status, password: password || '123456' };
        let created = { id: Date.now(), ...payload, lastLogin: '-' };
        if (isHttpOrigin()) {
          try {
            const res = await apiFetch('/api/users', {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify(payload)
            });
            const data = await res.json().catch(() => ({}));
            if (!res.ok || !data.success) {
              if (res.status !== 401) showToast(data.message || 'ไม่สามารถสร้างบัญชีผู้ใช้ได้', 'error');
              return;
            }
            if (data.user) created = data.user;
          } catch (_) {
            showToast('ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์ได้', 'error');
            return;
          }
        }
        appState.userAccounts.push(created);
        closeModal('modal-add-user');
        renderUserAccountsTable();
        showToast(`สร้างบัญชีผู้ใช้ ${username} สำเร็จ`, 'success');
      });
    }

    // Save Working Time Settings Form (persisted via /api/settings)
    const formSettings = document.getElementById('form-working-settings');
    if (formSettings) {
      formSettings.addEventListener('submit', async (e) => {
        e.preventDefault();
        if (!requireAdmin()) return;
        const parsedGrace = Number(document.getElementById('setting-grace-period').value);
        const parsedMinHrs = Number(document.getElementById('setting-min-hours')?.value);
        const updated = {
          shiftStartTime: document.getElementById('setting-shift-start').value || '16:30',
          shiftEndTime: document.getElementById('setting-shift-end').value || '00:30',
          otStartTime: document.getElementById('setting-ot-start')?.value || document.getElementById('setting-shift-end').value || '00:30',
          otStepMinutes: Math.max(15, parseInt(document.getElementById('setting-ot-step')?.value || '30', 10) || 30),
          gracePeriodMinutes: Number.isFinite(parsedGrace) ? Math.max(0, parsedGrace) : 0,
          minWorkHours: Number.isFinite(parsedMinHrs) && parsedMinHrs > 0 ? parsedMinHrs : 8,
          workDays: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
          requireWifiStrict: document.getElementById('setting-strict-wifi')?.checked !== false
        };

        const nextSettings = { ...appState.settings, ...updated };

        if (isHttpOrigin()) {
          try {
            const res = await apiFetch('/api/settings', {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify(nextSettings)
            });
            const data = await res.json().catch(() => ({}));
            if (!res.ok || data.success === false) {
              if (res.status !== 401) showToast(data.message || 'ไม่สามารถบันทึกการตั้งค่าได้', 'error');
              return;
            }
            appState.settings = data.settings ? { ...nextSettings, ...data.settings } : nextSettings;
          } catch (_) {
            showToast('ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์เพื่อบันทึกการตั้งค่าได้', 'error');
            return;
          }
        } else {
          appState.settings = nextSettings;
        }

        renderAdminDashboard();
        renderWeeklyWorkSchedule();
        showToast('บันทึกการตั้งค่าเวลาทำงานและเกณฑ์มาสายเรียบร้อยแล้ว', 'success');
      });
    }

    // Unified Login Form Submit (Auto-detects Admin / Employee role on backend)
    const btnLoginSubmit = document.getElementById('btn-login-submit');
    const loginErrorBox = document.getElementById('login-error-box');
    const formLogin = document.getElementById('form-login');
    if (formLogin) {
      formLogin.addEventListener('submit', async (e) => {
        e.preventDefault();
        const username = (document.getElementById('login-username')?.value || '').trim();
        const password = (document.getElementById('login-password')?.value || '').trim();

        if (loginErrorBox) loginErrorBox.classList.remove('visible');
        if (btnLoginSubmit) {
          btnLoginSubmit.disabled = true;
          btnLoginSubmit.textContent = 'กำลังตรวจสอบ...';
        }

        try {
          if (isHttpOrigin()) {
            const res = await fetch('/api/auth/login', {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              cache: 'no-store',
              body: JSON.stringify({ username, password, loginType: 'auto' })
            });
            const data = await res.json().catch(() => ({}));
            if (!res.ok || !data.success || !data.token || !data.user) {
              if (loginErrorBox) {
                loginErrorBox.textContent = data.message || 'ชื่อผู้ใช้หรือรหัสผ่านไม่ถูกต้อง';
                loginErrorBox.classList.add('visible');
              }
              return;
            }
            appState.currentUser = { ...INITIAL_STATE.currentUser, ...data.user };
            try { sessionStorage.removeItem(WORKTIME_ACTIVE_VIEW_KEY); } catch (_) {}
            saveSession(data.token, appState.currentUser);
          } else {
            appState.currentUser.role = username.toLowerCase() === 'admin' ? 'admin' : 'employee';
            appState.isAuthenticated = true;
          }

          applyAuthLayout(true);
          applyRoleUI(appState.currentUser.role);
          await initDataFromBackend();
          refreshLiveNetwork(false);

          if (appState.currentUser.role === 'admin') {
            switchView('view-admin-dashboard');
            showToast('ยินดีต้อนรับเข้าสู่ Admin Portal', 'success');
          } else {
            switchView('view-checkin');
            showToast(`ยินดีต้อนรับ ${appState.currentUser.nameTh}`, 'success');
          }
        } catch (_) {
          if (loginErrorBox) {
            loginErrorBox.textContent = 'ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์เข้าสู่ระบบได้';
            loginErrorBox.classList.add('visible');
          }
        } finally {
          if (btnLoginSubmit) {
            btnLoginSubmit.disabled = false;
            btnLoginSubmit.textContent = 'เข้าสู่ระบบ';
          }
        }
      });
    }

    // Session Restore on HTTP/HTTPS: synchronous portal hydration + non-flashing background /api/auth/me;
    // keep file:// unlocked for inspect.mjs
    if (isHttpOrigin()) {
      const stored = loadStoredSession();
      if (!stored) {
        appState.isAuthenticated = false;
        applyAuthLayout(false);
      } else {
        // 1. Synchronously hydrate portal & active view immediately (zero Login / ADMIN PORTAL flash)
        authToken = stored.token;
        appState.isAuthenticated = true;
        appState.currentUser = { ...INITIAL_STATE.currentUser, ...stored.user };
        applyAuthLayout(true);
        applyRoleUI(appState.currentUser.role);
        renderAllViews();
        const initialView = resolveInitialViewForRole(appState.currentUser.role);
        switchView(initialView, { instant: true });

        // 2. Asynchronously validate token via /api/auth/me & hydrate live backend data
        (async () => {
          try {
            const res = await apiFetch('/api/auth/me');
            if (res.status === 401) {
              // apiFetch already cleared session, locked UI, and showed session-expired toast
              return;
            }
            if (res.status === 403) {
              clearSession();
              applyAuthLayout(false);
              showToast('บัญชีถูกระงับหรือไม่มีสิทธิ์เข้าใช้งาน', 'error');
              return;
            }
            if (res.ok) {
              const data = await res.json().catch(() => ({}));
              if (data.success && data.user) {
                const prevRole = appState.currentUser.role;
                appState.currentUser = { ...INITIAL_STATE.currentUser, ...data.user };
                saveSession(authToken, appState.currentUser);
                applyRoleUI(appState.currentUser.role);
                if (prevRole !== appState.currentUser.role && appState.currentUser.role !== 'admin') {
                  const activeViewEl = document.querySelector('.view-container.active-view');
                  if (activeViewEl && ADMIN_ONLY_VIEWS.includes(activeViewEl.id)) {
                    switchView('view-checkin', { instant: true });
                  }
                }
              }
            }
          } catch (_) {
            // Do not log out on transient network/reload abort error
          }

          if (authToken) {
            await initDataFromBackend();
            const activeViewEl = document.querySelector('.view-container.active-view');
            if (activeViewEl && activeViewEl.id === 'view-reports' && appState.currentUser.role === 'admin') {
              renderReportsSummary();
            }
          }
        })();
      }
    } else {
      appState.isAuthenticated = true;
      renderAllViews();
      applyAuthLayout(true);
      applyRoleUI('admin');
      switchView('view-admin-dashboard', { instant: true });
    }

    initThemeManager();
    initCommandPalette();

    if ('serviceWorker' in navigator && isHttpOrigin()) {
      const registerSw = () => {
        navigator.serviceWorker
          .register('./sw.js', { updateViaCache: 'none' })
          .then((reg) => reg.update().catch(() => {}))
          .catch(() => {});
      };
      if (document.readyState === 'complete') {
        registerSw();
      } else {
        window.addEventListener('load', registerSw, { once: true });
      }
    }
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', bootWorktimeApp, { once: true });
  } else {
    bootWorktimeApp();
  }

  // ---------------------------------------------------------------------------
  // 16. Public API
  // ---------------------------------------------------------------------------
  window.WorktimeApp = {
    openModal,
    closeModal,
    confirmCheckoutPunch,
    openAddEmployeeModal,
    openAddUserModal,
    switchView,
    logout,
    refreshLiveNetwork,
    resetNetworkConnection: async function () {
      closeModal('modal-wifi-unauthorized');
      await refreshLiveNetwork(true, { retryIfUnauthorized: true });
      if (!appState.network.isAuthorizedWifi && isHttpOrigin()) {
        // On iOS Safari/PWA, if WebKit pinned both HTTP/2 pools to the previous Cellular/Wi-Fi interface,
        // a fast splash-free reload resets the page connection cleanly without needing to swipe-close the app.
        const currentHash = window.location.hash || '#checkin';
        window.location.replace(`${window.location.pathname}?_net=${Date.now()}${currentHash}`);
      }
    },
    exportAttendanceToExcel,
    setTheme,
    saveNewWifi,
    deleteWifi,
    fillCurrentPublicIp: async function () {
      await refreshLiveNetwork(false, { retryIfUnauthorized: true });
      const ip = (appState.network.clientIp || '').trim();
      const input = document.getElementById('add-wifi-public-ip');
      if (input && ip && ip !== '0.0.0.0' && ip !== '127.0.0.1') {
        input.value = ip;
        showToast(`ดึง IP ปัจจุบันสำเร็จ: ${ip}`, 'success');
      } else {
        showToast('ไม่พบ Public IP ภายนอก (หากอยู่บนเครื่อง Mac เซิร์ฟเวอร์ให้กรอก Public IP ของเน็ตสำรอง)', 'info');
      }
    },

    editEmployee: function (id) {
      if (!requireAdmin()) return;
      const emp = appState.employees.find(e => e.id === id);
      if (!emp) return;
      editingEmployeeId = id;
      const title = document.getElementById('modal-add-emp-title');
      if (title) title.textContent = `แก้ไขข้อมูลพนักงาน (${emp.code})`;
      const setVal = (elId, v) => { const el = document.getElementById(elId); if (el) el.value = v; };
      setVal('add-emp-code', emp.code || '');
      setVal('add-emp-name-th', emp.nameTh || '');
      setVal('add-emp-name-en', emp.nameEn || '');
      setVal('add-emp-position', emp.position || '');
      setVal('add-emp-email', emp.email || '');
      setVal('add-emp-phone', emp.phone && emp.phone !== '-' ? emp.phone : '');
      setVal('add-emp-password', '');
      openModal('modal-add-employee');
    },

    deleteEmployee: async function (id) {
      if (!requireAdmin()) return;
      const emp = appState.employees.find(e => e.id === id);
      const ok = await showConfirmDialog({
        title: 'ยืนยันการลบข้อมูลพนักงาน',
        message: 'คุณแน่ใจหรือไม่ที่จะลบข้อมูลพนักงานรายนี้ออกจากระบบ?',
        detail: emp ? `${emp.code} · ${emp.nameTh}${emp.position ? ` (${emp.position})` : ''}` : '',
        confirmText: 'ยืนยันการลบ'
      });
      if (!ok) return;
      if (isHttpOrigin()) {
        try {
          const res = await apiFetch(`/api/employees/${id}`, { method: 'DELETE' });
          const data = await res.json().catch(() => ({}));
          if (!res.ok || data.success === false) {
            if (res.status !== 401) showToast(data.message || 'ไม่สามารถลบข้อมูลพนักงานได้', 'error');
            return;
          }
        } catch (_) {
          showToast('ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์เพื่อลบข้อมูลพนักงานได้', 'error');
          return;
        }
      }
      appState.employees = appState.employees.filter(e => e.id !== id);
      renderEmployeesTable();
      renderAdminDashboard();
      showToast('ลบข้อมูลพนักงานเรียบร้อยแล้ว', 'success');
    },

    editUser: function (id) {
      if (!requireAdmin()) return;
      const u = appState.userAccounts.find(x => x.id === id);
      if (!u) return;
      editingUserId = id;
      const title = document.getElementById('modal-add-user-title');
      if (title) title.textContent = `แก้ไขบัญชีผู้ใช้ (${u.username})`;
      const setVal = (elId, v) => { const el = document.getElementById(elId); if (el) el.value = v; };
      setVal('add-user-username', u.username || '');
      setVal('add-user-empcode', u.empCode || '');
      setVal('add-user-nameth', u.nameTh || '');
      setVal('add-user-role', u.role || 'employee');
      setVal('add-user-status', u.status || 'active');
      setVal('add-user-password', '');
      const userInput = document.getElementById('add-user-username');
      if (userInput) userInput.readOnly = (u.username || '').toLowerCase() === 'admin';
      openModal('modal-add-user');
    },

    deleteUser: async function (id) {
      if (!requireAdmin()) return;
      const u = appState.userAccounts.find(x => x.id === id);
      if (!u) return;
      if ((u.username || '').toLowerCase() === 'admin') {
        showToast('ไม่สามารถลบบัญชีผู้ดูแลระบบหลักได้', 'warning');
        return;
      }
      const ok = await showConfirmDialog({
        title: 'ยืนยันการลบบัญชีผู้ใช้',
        message: 'คุณแน่ใจหรือไม่ที่จะลบบัญชีผู้ใช้งานนี้ออกจากระบบ?',
        detail: `${u.username}${u.nameTh ? ` · ${u.nameTh}` : ''}`,
        confirmText: 'ยืนยันการลบ'
      });
      if (!ok) return;
      if (isHttpOrigin()) {
        try {
          const res = await apiFetch(`/api/users/${id}`, { method: 'DELETE' });
          const data = await res.json().catch(() => ({}));
          if (!res.ok || data.success === false) {
            if (res.status !== 401) showToast(data.message || 'ไม่สามารถลบบัญชีผู้ใช้ได้', 'error');
            return;
          }
        } catch (_) {
          showToast('ไม่สามารถเชื่อมต่อเซิร์ฟเวอร์เพื่อลบบัญชีผู้ใช้ได้', 'error');
          return;
        }
      }
      appState.userAccounts = appState.userAccounts.filter(x => x.id !== id);
      renderUserAccountsTable();
      showToast(`ลบบัญชี "${u.username}" เรียบร้อยแล้ว`, 'success');
    },

    toggleWifiActive: async function (id) {
      if (!requireAdmin()) return;
      const net = appState.wifiNetworks.find(n => n.id === id);
      if (net) {
        const prevActive = net.isActive;
        net.isActive = !net.isActive;
        const saved = await persistWifiNetworks();
        if (!saved.ok) {
          net.isActive = prevActive;
          if (saved.status !== 401) showToast(saved.message, 'error');
          return;
        }
        renderWifiNetworksTable();
        showToast(`ปรับสถานะ Wi-Fi ${net.ssid} เป็น: ${net.isActive ? 'เปิดใช้งาน' : 'ระงับ'}`, 'info');
      }
    },

    checkForAppUpdate: async function (manual = false) {
      await checkForWebAppUpdate(manual);
    },

    applyAppUpdate: async function () {
      await applyWebAppUpdate();
    }
  };

  // ---------------------------------------------------------------------------
  // In-App Auto-Updater (iOS PWA & Web — checks /api/app/version)
  // ---------------------------------------------------------------------------
  const CLIENT_APP_VERSION = '1.5.7';
  const CLIENT_BUILD_NUMBER = 37;

  let latestDetectedVersion = '';

  async function checkForWebAppUpdate(manual = false) {
    if (!isHttpOrigin()) return;
    try {
      const res = await fetch('/api/app/version', { cache: 'no-store' });
      if (!res.ok) {
        if (manual) showToast('ไม่สามารถตรวจสอบอัพเดทเวอร์ชั่นใหม่ล่าสุดได้ในขณะนี้', 'error');
        return;
      }
      const data = await res.json();
      const remoteBuild = Number(data.buildNumber || 0);
      const remoteVer = String(data.version || '').trim();
      const hasUpdate = (remoteBuild > CLIENT_BUILD_NUMBER) || (remoteVer && remoteVer !== CLIENT_APP_VERSION && remoteBuild >= CLIENT_BUILD_NUMBER);

      if (hasUpdate) {
        latestDetectedVersion = remoteVer || String(remoteBuild);
        const isForced = data.forceUpdate === true;
        if (!manual && !isForced) {
          try {
            if (sessionStorage.getItem('chithole_update_dismissed') === latestDetectedVersion) {
              return;
            }
          } catch (_) {}
        }

        const badge = document.getElementById('update-version-badge');
        const changelog = document.getElementById('update-changelog-text');
        const btnLater = document.getElementById('btn-update-later');
        const btnCloseX = document.getElementById('btn-update-close-x');
        if (badge) badge.textContent = `v${remoteVer || 'New'}`;
        if (changelog) {
          const rawHighlights = Array.isArray(data.highlights)
            ? data.highlights.map((item) => String(item || '').trim()).filter(Boolean)
            : [];
          if (rawHighlights.length > 0) {
            changelog.innerHTML = `<ul style="margin:0; padding-left:0; list-style:none; display:flex; flex-direction:column; gap:8px;">${
              rawHighlights.map((item) =>
                `<li style="display:flex; align-items:flex-start; gap:8px;">` +
                  `<span style="color:var(--chit-gold-dark); font-weight:700; line-height:1.5;">•</span>` +
                  `<span>${escapeHtml(item)}</span>` +
                `</li>`
              ).join('')
            }</ul>`;
          } else {
            changelog.textContent = data.changelog || 'ปรับปรุงประสิทธิภาพและความเสถียรของระบบ';
          }
        }
        if (btnLater) {
          btnLater.style.display = isForced ? 'none' : '';
          btnLater.onclick = () => {
            try { sessionStorage.setItem('chithole_update_dismissed', latestDetectedVersion); } catch (_) {}
          };
        }
        if (btnCloseX) {
          btnCloseX.style.display = isForced ? 'none' : '';
          btnCloseX.onclick = () => {
            try { sessionStorage.setItem('chithole_update_dismissed', latestDetectedVersion); } catch (_) {}
          };
        }
        openModal('modal-app-update');
      } else if (manual) {
        showToast(`คุณใช้เวอร์ชันล่าสุดแล้ว (v${CLIENT_APP_VERSION})`, 'success');
      }
    } catch (_) {
      if (manual) showToast('ไม่สามารถติดต่อเซิร์ฟเวอร์ตรวจสอบอัพเดทเวอร์ชั่นใหม่ล่าสุดได้', 'error');
    }
  }

  async function applyWebAppUpdate() {
    const btnNow = document.getElementById('btn-update-now');
    if (btnNow) {
      btnNow.disabled = true;
      btnNow.textContent = 'กำลังอัพเดทเวอร์ชั่นใหม่ล่าสุด...';
    }

    closeModal('modal-app-update');
    showToast('กำลังโหลดเวอร์ชันใหม่ล่าสุด...', 'info');

    // Note: Do NOT unregister Service Worker or delete caches immediately before navigating on iOS WebClip,
    // as mid-teardown SW interception causes iOS WebKit to abort CSS/JS subresources (unstyled HTML).
    // Our Service Worker is Network-First and index.html uses versioned ?v= cache-busting tags.
    const targetUrl = `${window.location.origin}${window.location.pathname}?_upd=${Date.now()}${window.location.hash || ''}`;
    setTimeout(() => {
      try {
        window.location.replace(targetUrl);
      } catch (_) {
        window.location.reload();
      }
    }, 120);
  }

  // Clean up temporary ?_upd= cache-buster query param after reload
  try {
    const bootUrl = new URL(window.location.href);
    if (bootUrl.searchParams.has('_upd')) {
      bootUrl.searchParams.delete('_upd');
      window.history.replaceState({}, document.title, bootUrl.pathname + bootUrl.search + bootUrl.hash);
    }
  } catch (_) {}

  if (isHttpOrigin()) {
    setTimeout(() => { checkForWebAppUpdate(false); }, 2500);
  }

  // ---------------------------------------------------------------------------
  // Global Custom Thai Inline Form Validation (Eliminates "Please fill out this field.")
  // ---------------------------------------------------------------------------
  function getFieldLabelText(input) {
    if (!input) return 'ข้อมูลในช่องนี้';
    if (input.id) {
      const lbl = document.querySelector(`label[for="${input.id}"]`);
      if (lbl && lbl.textContent.trim()) {
        return lbl.textContent.replace(/\*/g, '').trim();
      }
    }
    const group = input.closest('.form-group');
    const groupLbl = group ? group.querySelector('.form-label') : null;
    if (groupLbl && groupLbl.textContent.trim()) {
      return groupLbl.textContent.replace(/\*/g, '').trim();
    }
    return 'ข้อมูลในช่องนี้';
  }

  function clearFieldValidationError(input) {
    if (!input) return;
    input.classList.remove('is-invalid', 'is-shaking');
    input.removeAttribute('aria-invalid');
    const group = input.closest('.form-group') || input.parentElement;
    const existing = group ? group.querySelector('.field-error-msg') : null;
    if (existing) existing.remove();
  }

  function showFieldValidationError(input, message) {
    if (!input) return;
    clearFieldValidationError(input);
    input.classList.add('is-invalid', 'is-shaking');
    input.setAttribute('aria-invalid', 'true');
    setTimeout(() => input.classList.remove('is-shaking'), 360);

    const errEl = document.createElement('div');
    errEl.className = 'field-error-msg';
    errEl.setAttribute('role', 'alert');
    errEl.innerHTML = `<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><circle cx="12" cy="12" r="10"/><line x1="12" y1="8" x2="12" y2="12"/><line x1="12" y1="16" x2="12.01" y2="16"/></svg><span>${escapeHtml(message)}</span>`;
    const group = input.closest('.form-group') || input.parentElement;
    if (group) group.appendChild(errEl);
  }

  function validateFormCustom(form) {
    const fields = Array.from(form.querySelectorAll('input, select, textarea')).filter(
      el => !el.disabled && el.type !== 'hidden' && el.offsetParent !== null
    );
    let firstInvalid = null;

    for (const el of fields) {
      const val = String(el.value || '').trim();
      const label = getFieldLabelText(el);

      if (el.hasAttribute('required') && !val) {
        showFieldValidationError(el, `กรุณากรอก${label}`);
        if (!firstInvalid) firstInvalid = el;
        continue;
      }

      if (el.type === 'email' && val && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(val)) {
        showFieldValidationError(el, 'กรุณากรอกรูปแบบอีเมลให้ถูกต้อง (เช่น name@example.com)');
        if (!firstInvalid) firstInvalid = el;
        continue;
      }

      clearFieldValidationError(el);
    }

    if (firstInvalid) {
      firstInvalid.focus();
      firstInvalid.scrollIntoView({ behavior: 'smooth', block: 'center' });
      return false;
    }
    return true;
  }

  document.addEventListener('submit', (e) => {
    const form = e.target;
    if (!(form instanceof HTMLFormElement)) return;
    if (!validateFormCustom(form)) {
      e.preventDefault();
      e.stopImmediatePropagation();
    }
  }, true);

  document.addEventListener('input', (e) => {
    const el = e.target;
    if (el && el.classList && el.classList.contains('is-invalid')) {
      clearFieldValidationError(el);
    }
  }, true);

  document.addEventListener('reset', (e) => {
    const form = e.target;
    if (form instanceof HTMLFormElement) {
      form.querySelectorAll('.is-invalid').forEach(clearFieldValidationError);
    }
  }, true);

  // ---------------------------------------------------------------------------
  // Native Mobile App Lock: Block iOS Safari Pinch-Zoom (without blocking Android scroll)
  // ---------------------------------------------------------------------------
  ['gesturestart', 'gesturechange', 'gestureend'].forEach((evtName) => {
    document.addEventListener(evtName, (e) => {
      e.preventDefault();
    }, { passive: false });
  });
})();
