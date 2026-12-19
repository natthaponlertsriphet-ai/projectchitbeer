#!/usr/bin/env node
/**
 * CHITHOLE — Auto Version Bumper
 * Usage:
 *   node scripts/bump-version.mjs "รายละเอียดการอัปเดต"
 *   node scripts/bump-version.mjs --minor "เพิ่มฟีเจอร์ใหญ่"
 *   node scripts/bump-version.mjs --major "เวอร์ชันใหม่"
 *
 * Increments version (1.0.1 -> 1.0.2 -> 1.0.3 ...) and buildNumber across:
 *   - app_version.json
 *   - js/app.js
 *   - index.html
 *   - sw.js
 *   - download.html
 *   - worktime_mobile/pubspec.yaml
 *   - worktime_mobile/lib/services/app_update_service.dart
 */

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const ROOT = path.resolve(__dirname, '..');

const args = process.argv.slice(2);
let bumpType = 'patch';
const messageParts = [];

for (const arg of args) {
  if (arg === '--major') bumpType = 'major';
  else if (arg === '--minor') bumpType = 'minor';
  else if (arg === '--patch') bumpType = 'patch';
  else messageParts.push(arg);
}

const rawMessage = messageParts.join(' ').trim();
const highlights = rawMessage
  ? rawMessage.split('|').map((s) => s.trim()).filter(Boolean)
  : ['ปรับปรุงประสิทธิภาพและความเสถียรของระบบ'];
const changelog = highlights.join(' • ');

const versionFile = path.join(ROOT, 'app_version.json');
const currentData = JSON.parse(fs.readFileSync(versionFile, 'utf8'));

const currentVersion = String(currentData.version || '1.0.1').trim();
const currentBuild = Number(currentData.buildNumber || 2);

const parts = currentVersion.split('.').map((n) => parseInt(n, 10) || 0);
while (parts.length < 3) parts.push(0);

if (bumpType === 'major') {
  parts[0] += 1;
  parts[1] = 0;
  parts[2] = 0;
} else if (bumpType === 'minor') {
  parts[1] += 1;
  parts[2] = 0;
} else {
  parts[2] += 1;
}

const nextVersion = parts.join('.');
const nextBuild = currentBuild + 1;

function updateFile(relPath, replacer) {
  const fullPath = path.join(ROOT, relPath);
  if (!fs.existsSync(fullPath)) return false;
  const before = fs.readFileSync(fullPath, 'utf8');
  const after = replacer(before);
  if (before !== after) {
    fs.writeFileSync(fullPath, after, 'utf8');
    return true;
  }
  return false;
}

// 1. app_version.json
const nextManifest = {
  ...currentData,
  version: nextVersion,
  buildNumber: nextBuild,
  changelog,
  highlights,
};
fs.writeFileSync(versionFile, `${JSON.stringify(nextManifest, null, 2)}\n`, 'utf8');

// 2. js/app.js
updateFile('js/app.js', (src) =>
  src
    .replace(/const CLIENT_APP_VERSION = '[^']+';/, `const CLIENT_APP_VERSION = '${nextVersion}';`)
    .replace(/const CLIENT_BUILD_NUMBER = \d+;/, `const CLIENT_BUILD_NUMBER = ${nextBuild};`)
);

// 3. index.html
let nextAssetTag = null;
updateFile('index.html', (src) => {
  const match = src.match(/css\/worktime\.css\?v=(\d+)/);
  const currentAssetNum = match ? parseInt(match[1], 10) : 25;
  nextAssetTag = currentAssetNum + 1;

  return src
    .replace(/css\/worktime\.css\?v=\d+/g, `css/worktime.css?v=${nextAssetTag}`)
    .replace(/js\/app\.js\?v=\d+/g, `js/app.js?v=${nextAssetTag}`)
    .replace(/(?:ตรวจสอบอัปเดต|อัพเดทเวอร์ชั่นใหม่ล่าสุด) \(v[0-9.]+\)/g, `อัพเดทเวอร์ชั่นใหม่ล่าสุด (v${nextVersion})`)
    .replace(
      /(id="update-version-badge"[^>]*>)v[0-9.]+(<\/span>)/g,
      `$1v${nextVersion}$2`
    );
});

// 4. sw.js
updateFile('sw.js', (src) => {
  const tag = nextAssetTag || 26;
  return src
    .replace(/const CACHE_NAME = '[^']+';/, `const CACHE_NAME = 'worktime-cache-v${tag}-rel-${nextVersion}';`)
    .replace(/\.\/css\/worktime\.css\?v=\d+/g, `./css/worktime.css?v=${tag}`)
    .replace(/\.\/js\/app\.js\?v=\d+/g, `./js/app.js?v=${tag}`);
});

// 5. download.html
updateFile('download.html', (src) =>
  src.replace(/com\.chithole\.mobile • v[0-9.]+/g, `com.chithole.mobile • v${nextVersion}`)
);

// 6. worktime_mobile/pubspec.yaml
updateFile('worktime_mobile/pubspec.yaml', (src) =>
  src.replace(/^version:\s*[0-9.]+\+\d+/m, `version: ${nextVersion}+${nextBuild}`)
);

// 7. worktime_mobile/lib/services/app_update_service.dart
updateFile('worktime_mobile/lib/services/app_update_service.dart', (src) =>
  src
    .replace(/static const String currentVersion = '[^']+';/, `static const String currentVersion = '${nextVersion}';`)
    .replace(/static const int currentBuildNumber = \d+;/, `static const int currentBuildNumber = ${nextBuild};`)
);

console.log(`✓ Bumped CHITHOLE: v${currentVersion} (build ${currentBuild}) -> v${nextVersion} (build ${nextBuild})`);
console.log(`  Changelog: ${changelog}`);
if (nextAssetTag) {
  console.log(`  Web Cache Tag: v=${nextAssetTag}`);
}
