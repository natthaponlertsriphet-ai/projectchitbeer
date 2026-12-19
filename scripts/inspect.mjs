/**
 * =============================================================================
 * WORKTIME — Headless Browser Inspector & Responsive Quality Gate (inspect.mjs)
 * Tests across 1440px (Desktop), 768px (Tablet), and 390px (Mobile) via Chrome CDP Pipe.
 * Captures visual screenshots and validates runtime DOM, interactions, and overflow.
 * =============================================================================
 */

import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { spawn, execFileSync } from 'node:child_process';

function resolveChromePath() {
  const candidates = [];
  if (process.env.CHROME_PATH) {
    candidates.push(process.env.CHROME_PATH);
  }
  if (process.platform === 'darwin') {
    candidates.push(
      '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
      '/Applications/Google Chrome Canary.app/Contents/MacOS/Google Chrome Canary',
      '/Applications/Chromium.app/Contents/MacOS/Chromium'
    );
  } else if (process.platform === 'win32') {
    candidates.push(
      'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
      'C:\\Program Files (x86)\\Google\\Chrome\\Application\\chrome.exe',
      process.env.LOCALAPPDATA
        ? path.join(process.env.LOCALAPPDATA, 'Google\\Chrome\\Application\\chrome.exe')
        : ''
    );
  } else {
    candidates.push(
      '/usr/bin/google-chrome',
      '/usr/bin/google-chrome-stable',
      '/usr/bin/chromium',
      '/usr/bin/chromium-browser'
    );
  }

  for (const candidate of candidates) {
    if (candidate && fs.existsSync(candidate)) {
      return candidate;
    }
  }
  throw new Error(
    `Google Chrome binary not found for platform "${process.platform}". Set CHROME_PATH env var to specify its location.`
  );
}

const CHROME_PATH = resolveChromePath();
const SHOTS_DIR = path.resolve('shots');
const PROFILE_DIR = path.resolve('.taste-skill/chrome-inspect-' + process.pid);
const PAGE_URL = pathToFileURL(path.resolve('index.html')).href;

if (!fs.existsSync(SHOTS_DIR)) fs.mkdirSync(SHOTS_DIR, { recursive: true });
if (!fs.existsSync(PROFILE_DIR)) fs.mkdirSync(PROFILE_DIR, { recursive: true });

const sleep = ms => new Promise(r => setTimeout(r, ms));

// Pipe-based CDP Client
class PipeCdpClient {
  constructor(proc) {
    this.proc = proc;
    this.inStream = proc.stdio[3];
    this.outStream = proc.stdio[4];
    this.msgId = 0;
    this.pending = new Map();
    this.subscribers = [];
    this.buffer = Buffer.alloc(0);

    this.outStream.on('data', chunk => {
      this.buffer = Buffer.concat([this.buffer, chunk]);
      let nullIdx;
      while ((nullIdx = this.buffer.indexOf(0)) !== -1) {
        const raw = this.buffer.subarray(0, nullIdx).toString('utf-8');
        this.buffer = this.buffer.subarray(nullIdx + 1);
        try {
          const msg = JSON.parse(raw);
          if (msg.id && this.pending.has(msg.id)) {
            const resolve = this.pending.get(msg.id);
            this.pending.delete(msg.id);
            resolve(msg);
          } else {
            this.subscribers.forEach(fn => fn(msg));
          }
        } catch (e) {
          // ignore malformed fragment
        }
      }
    });
  }

  send(method, params = {}, sessionId = undefined) {
    return new Promise(resolve => {
      const id = ++this.msgId;
      this.pending.set(id, resolve);
      const payloadObj = { id, method, params };
      if (sessionId) payloadObj.sessionId = sessionId;
      const payload = JSON.stringify(payloadObj) + '\0';
      this.inStream.write(payload);
    });
  }

  onEvent(fn) {
    this.subscribers.push(fn);
  }
}

async function runTests() {
  console.log('================================================================');
  console.log('WORKTIME Headless Browser Inspector & Responsive Quality Gate');
  console.log('================================================================\n');

  console.log(`[INFO] Spawning Chrome with --remote-debugging-pipe ...`);
  const child = spawn(CHROME_PATH, [
    '--headless=new',
    '--remote-debugging-pipe',
    '--no-sandbox',
    '--allow-file-access-from-files',
    `--user-data-dir=${PROFILE_DIR}`,
    '--no-first-run',
    '--no-default-browser-check',
    '--disable-extensions',
    '--hide-scrollbars',
    '--mute-audio',
    '--disable-gpu',
    '--window-size=1440,900',
    'about:blank'
  ], {
    stdio: ['ignore', 'ignore', 'ignore', 'pipe', 'pipe'],
    windowsHide: true
  });

  const killChrome = async () => {
    if (child.exitCode == null) {
      const waitForExit = new Promise((resolve) => {
        child.once('exit', resolve);
        setTimeout(resolve, 1500);
      });
      if (process.platform === 'win32') {
        try {
          execFileSync('taskkill', ['/PID', String(child.pid), '/T', '/F'], { stdio: 'ignore' });
        } catch {
          try { child.kill('SIGTERM'); } catch (_) {}
        }
      } else {
        try {
          child.kill('SIGTERM');
        } catch (_) {}
      }
      await waitForExit;
      if (child.exitCode == null) {
        try { child.kill('SIGKILL'); } catch (_) {}
        await sleep(100);
      }
    }
    try { fs.rmSync(PROFILE_DIR, { recursive: true, force: true }); } catch (_) {}
  };

  child.on('exit', (co, si) => console.log('[CHROME EXIT]', co, si)); child.on('error', (err) => console.error('[CHROME ERR]', err));

  const cdp = new PipeCdpClient(child);
  const consoleErrors = [];

  cdp.onEvent((m) => {
    if (m.method === 'Runtime.exceptionThrown') {
      const err = m.params.exceptionDetails?.exception?.description || m.params.exceptionDetails?.text;
      consoleErrors.push(err);
      console.error(`  [RUNTIME ERROR] ${err}`);
    }
  });

  // Create Target Page & Attach
  console.log('[INFO] Creating page target...');
  const createRes = await cdp.send('Target.createTarget', { url: 'about:blank' });
  const targetId = createRes.result.targetId;
  const attachRes = await cdp.send('Target.attachToTarget', { targetId, flatten: true });
  const sessionId = attachRes.result.sessionId;

  const S = async (method, params = {}) => {
    const res = await cdp.send(method, params, sessionId);
    if (res.error) throw new Error(`${method}: ${res.error.message}`);
    return res.result;
  };

  const evaluate = async (expr) => {
    const r = await S('Runtime.evaluate', { expression: expr, awaitPromise: true, returnByValue: true });
    return r.result.value;
  };

  await S('Page.enable');
  await S('Runtime.enable');
  await S('DOM.enable');

  let passCount = 0;
  let failCount = 0;

  function assert(cond, name, msg) {
    if (cond) {
      console.log(`  [PASS] ${name}: ${msg}`);
      passCount++;
    } else {
      console.error(`  [FAIL] ${name}: ${msg}`);
      failCount++;
    }
  }

  console.log(`[INFO] Navigating to ${PAGE_URL} ...`);
  await S('Page.navigate', { url: PAGE_URL });
  await sleep(1500);

  // -------------------------------------------------------------------------
  // TEST 1: Desktop Screen (1440x900)
  // -------------------------------------------------------------------------
  console.log('\n--- Test 1: Desktop Screen (1440x900) ---');
  await S('Emulation.setDeviceMetricsOverride', { width: 1440, height: 900, deviceScaleFactor: 1, mobile: false });
  await sleep(400);

  const title = await evaluate('document.title');
  assert(title.includes('WORKTIME'), 'desktop-title', `Page title loaded: "${title}"`);

  const noOverflowDesktop = await evaluate('document.documentElement.scrollWidth <= window.innerWidth');
  assert(noOverflowDesktop === true, 'desktop-no-overflow', 'Zero horizontal layout overflow at 1440px desktop width');

  const viewsCount = await evaluate('document.querySelectorAll(".view-container").length');
  assert(viewsCount === 13, 'desktop-views-count', `Found ${viewsCount} views in DOM (All 13 required modules present)`);

  const noDepartmentsView = await evaluate('!document.getElementById("view-departments") && !document.getElementById("modal-add-department")');
  assert(noDepartmentsView === true, 'desktop-no-departments', 'Department Management view and modal completely removed from DOM');

  const shot1440 = await S('Page.captureScreenshot', { format: 'png' });
  fs.writeFileSync(path.join(SHOTS_DIR, 'desktop-1440.png'), Buffer.from(shot1440.data, 'base64'));
  console.log('  [SAVED] Desktop screenshot saved to shots/desktop-1440.png');

  // -------------------------------------------------------------------------
  // TEST 2: Tablet Screen (768x1024)
  // -------------------------------------------------------------------------
  console.log('\n--- Test 2: Tablet Screen (768x1024) ---');
  await S('Emulation.setDeviceMetricsOverride', { width: 768, height: 1024, deviceScaleFactor: 2, mobile: true });
  await sleep(400);

  const noOverflowTablet = await evaluate('document.documentElement.scrollWidth <= window.innerWidth');
  assert(noOverflowTablet === true, 'tablet-no-overflow', 'Zero horizontal layout overflow at 768px tablet width');

  const mobileMenuVisible = await evaluate('window.getComputedStyle(document.getElementById("btn-mobile-menu")).display !== "none"');
  assert(mobileMenuVisible === true, 'tablet-hamburger', 'Mobile/Tablet navigation menu button rendered visibly');

  const shot768 = await S('Page.captureScreenshot', { format: 'png' });
  fs.writeFileSync(path.join(SHOTS_DIR, 'tablet-768.png'), Buffer.from(shot768.data, 'base64'));
  console.log('  [SAVED] Tablet screenshot saved to shots/tablet-768.png');

  // -------------------------------------------------------------------------
  // TEST 3: Mobile Screen (390x844 - iPhone Target)
  // -------------------------------------------------------------------------
  console.log('\n--- Test 3: Mobile Screen (390x844) ---');
  await S('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 3, mobile: true });
  await sleep(400);

  const noOverflowMobile = await evaluate('document.documentElement.scrollWidth <= window.innerWidth');
  assert(noOverflowMobile === true, 'mobile-no-overflow', 'Zero horizontal layout overflow at 390px mobile phone width');

  // Check touch target height minimums
  const touchTargetsPass = await evaluate(`
    (() => {
      const btns = Array.from(document.querySelectorAll('.btn, .mobile-menu-btn'));
      const subStandard = btns.filter(b => b.offsetHeight > 0 && b.offsetHeight < 32);
      return subStandard.length === 0;
    })()
  `);
  assert(touchTargetsPass === true, 'mobile-touch-targets', 'All interactive touch targets meet accessibility height requirements (>=32px)');

  const shot390 = await S('Page.captureScreenshot', { format: 'png' });
  fs.writeFileSync(path.join(SHOTS_DIR, 'mobile-390.png'), Buffer.from(shot390.data, 'base64'));
  console.log('  [SAVED] Mobile screenshot saved to shots/mobile-390.png');

  // -------------------------------------------------------------------------
  // TEST 4: Interactive Workflows & State Assertions
  // -------------------------------------------------------------------------
  console.log('\n--- Test 4: Interactive Workflows & Functional Assertions ---');

  // 4.1 View switching
  await evaluate('window.WorktimeApp.switchView("view-checkin")');
  await sleep(300);
  const shotCheckin = await S('Page.captureScreenshot', { format: 'png' });
  fs.writeFileSync(path.join(SHOTS_DIR, 'checkin-hero-verified.png'), Buffer.from(shotCheckin.data, 'base64'));
  console.log('  [SAVED] Check-in screen saved to shots/checkin-hero-verified.png');
  const viewSwitched = await evaluate('document.getElementById("view-checkin").classList.contains("active-view")');
  assert(viewSwitched === true, 'interaction-view-switching', 'View switching operates seamlessly without layout breakage');

  // 4.2 Fail-closed security check on unverified network (no simulator)
  const wifiUnauthorized = await evaluate('document.getElementById("header-wifi-pill").classList.contains("unauthorized")');
  assert(wifiUnauthorized === true, 'security-fail-closed-default', 'Application defaults to fail-closed unauthorized Wi-Fi state until verified by live hardware');

  // 4.3 Check-in on unauthorized Wi-Fi triggers security modal
  await evaluate('document.getElementById("btn-main-checkin").click()');
  await sleep(300);
  const shotModal = await S('Page.captureScreenshot', { format: 'png' });
  fs.writeFileSync(path.join(SHOTS_DIR, 'modal-wifi-unauthorized.png'), Buffer.from(shotModal.data, 'base64'));
  console.log('  [SAVED] Wi-Fi Warning Modal saved to shots/modal-wifi-unauthorized.png');
  const modalActive = await evaluate('document.getElementById("modal-wifi-unauthorized").classList.contains("active")');
  assert(modalActive === true, 'security-modal-triggered', 'Attempting check-in outside authorized corporate Wi-Fi activates security warning dialog');

  // 4.4 Close modal & verify no simulator toggle exists in UI
  await evaluate('window.WorktimeApp.closeModal("modal-wifi-unauthorized")');
  await sleep(200);
  const noSimulatorInDom = await evaluate('!document.getElementById("btn-toggle-wifi-simulation") && typeof window.WorktimeApp.toggleWifiSimulation === "undefined"');
  assert(noSimulatorInDom === true, 'production-no-simulator', 'Wi-Fi simulator completely removed from production UI and public API');

  // 4.5 Verify empty employee list ready for real data entry
  await evaluate('window.WorktimeApp.switchView("view-employees")');
  await sleep(200);
  const emptyEmployeesReady = await evaluate('document.getElementById("table-employees-tbody").textContent.includes("ยังไม่มีข้อมูลพนักงานในระบบ")');
  assert(emptyEmployeesReady === true, 'production-clean-employees', 'Employee database cleared and ready for real user entry');

  // 4.6 Verify manual role switcher is completely removed & logout opens Login view
  const noRoleSwitcher = await evaluate('!document.querySelector(".role-switcher") && typeof window.WorktimeApp.switchRole === "undefined"');
  assert(noRoleSwitcher === true, 'security-no-role-switcher', 'Manual Admin/Employee role switcher completely removed from DOM and public API');

  await evaluate('window.WorktimeApp.logout()');
  await sleep(200);
  const logoutShowsLogin = await evaluate('document.body.classList.contains("auth-locked") && document.getElementById("view-login").classList.contains("active-view")');
  assert(logoutShowsLogin === true, 'auth-logout-shows-login', 'Logging out locks shell and displays dedicated full-screen Login view');

  // 4.7 Zero Console Exceptions
  assert(consoleErrors.length === 0, 'zero-console-errors', `Encountered 0 unhandled console errors during full run (Total: ${consoleErrors.length})`);

  // Clean up
  try {
    await cdp.send('Browser.close');
  } catch (e) {}
  await killChrome();

  console.log('\n================================================================');
  console.log(`INSPECT SUMMARY: ${passCount} PASSED, ${failCount} FAILED`);
  console.log('================================================================\n');

  if (failCount > 0) {
    process.exit(1);
  } else {
    console.log('Inspection Quality Gate: ALL RESPONSIVE & FUNCTIONAL CHECKS PASS');
    process.exit(0);
  }
}

runTests().catch((err) => {
  console.error('[ERROR] Inspector encountered fatal error:', err);
  process.exit(1);
});
