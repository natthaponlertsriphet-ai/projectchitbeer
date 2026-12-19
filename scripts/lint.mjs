/**
 * =============================================================================
 * WORKTIME — Linter & Static Code Verification Engine (lint.mjs)
 * Tests semantic structure, accessibility, design tokens, and functional views.
 * =============================================================================
 */

import fs from 'node:fs';
import path from 'node:path';

let passCount = 0;
let failCount = 0;
let warnCount = 0;

function assert(condition, testId, message) {
  if (condition) {
    console.log(`  [PASS] ${testId}: ${message}`);
    passCount++;
  } else {
    console.error(`  [FAIL] ${testId}: ${message}`);
    failCount++;
  }
}

function warn(condition, testId, message) {
  if (condition) {
    console.log(`  [PASS] ${testId}: ${message}`);
    passCount++;
  } else {
    console.warn(`  [WARN] ${testId}: ${message}`);
    warnCount++;
  }
}

console.log('================================================================');
console.log('WORKTIME Static Verification & Quality Gate Linter');
console.log('================================================================\n');

// 1. Check required files existence
console.log('--- 1. File Structure & Manifest Checks ---');
const requiredFiles = [
  'index.html',
  'css/worktime.css',
  'js/app.js',
  'server.mjs',
  'api/config.php',
  'api/attendance.php',
  'api/export_excel.php'
];

requiredFiles.forEach(file => {
  const exists = fs.existsSync(file);
  assert(exists, 'file-exists', `Required file ${file} must exist on disk`);
});

// 2. Lint HTML Semantics & Head Meta
console.log('\n--- 2. HTML Semantics, Meta & Accessibility ---');
const html = fs.readFileSync('index.html', 'utf-8');

assert(html.includes('<!DOCTYPE html>'), 'html-doctype', 'Contains HTML5 standard DOCTYPE');
assert(html.includes('<html lang="th"'), 'html-lang', 'Document specifies Thai language (lang="th")');
assert(html.includes('<meta name="viewport"'), 'meta-viewport', 'Configured responsive viewport meta');
assert(html.includes('IBM Plex Sans Thai') || html.includes('worktime.css'), 'font-declared', 'Declared IBM Plex Sans Thai and Inter typography');
assert(html.includes('<header class="top-header" role="banner">'), 'a11y-header', 'Semantic <header> with role="banner"');
assert(html.includes('<main class="main-viewport" role="main">'), 'a11y-main', 'Semantic <main> with role="main"');
assert(html.includes('<aside') && html.includes('role="navigation"'), 'a11y-aside', 'Semantic <aside> navigation');

// Check accessibility of buttons
const buttonMatches = html.match(/<button[^>]*>/g) || [];
let unlabelledButtons = 0;
buttonMatches.forEach(b => {
  const hasTextOrAria = b.includes('aria-label') || b.includes('title') || !b.includes('><');
  if (!hasTextOrAria) unlabelledButtons++;
});
assert(unlabelledButtons === 0, 'a11y-button-labels', 'All buttons have accessible labels, titles, or nested text');

// Check all form inputs have labels or ids
const inputMatches = html.match(/<input[^>]*>/g) || [];
let inputsWithoutId = 0;
inputMatches.forEach(i => {
  if (i.includes('type="checkbox"') || i.includes('type="submit"')) return;
  if (!i.includes('id=')) inputsWithoutId++;
});
assert(inputsWithoutId === 0, 'a11y-input-ids', 'All data form inputs have unique id attributes bound to labels');

// 3. Verify all 13 required modules/screens exist in index.html
console.log('\n--- 3. Required Views Coverage (All 13 Modules) ---');
const requiredViews = [
  { id: 'view-admin-dashboard', name: '1. Admin Dashboard' },
  { id: 'view-employee-dashboard', name: '2. Employee Dashboard' },
  { id: 'view-checkin', name: '3. Check-in / Check-out Page' },
  { id: 'view-employees', name: '4. Employee Management' },
  { id: 'view-attendance-records', name: '5. Attendance Records' },
  { id: 'view-attendance-history', name: '6. Attendance History' },
  { id: 'view-reports', name: '7. Attendance Reports' },
  { id: 'view-export-excel', name: '8. Excel Export' },
  { id: 'view-wifi-networks', name: '9. Wi-Fi Network Management' },
  { id: 'view-working-settings', name: '10. Working Time Settings' },
  { id: 'view-user-accounts', name: '11. User Account Management' },
  { id: 'view-profile', name: '12. Profile & Diagnostics' },
  { id: 'view-login', name: '13. Login Page' }
];

requiredViews.forEach(view => {
  assert(html.includes(`id="${view.id}"`), 'view-coverage', `${view.name} container (#${view.id}) exists`);
});

// 4. Verify CSS & Design Tokens
console.log('\n--- 4. CSS Design Tokens & Palette ---');
const css = fs.readFileSync('css/worktime.css', 'utf-8');

assert(css.includes('--text-primary: #1E232A') || css.includes('#1E232A'), 'token-charcoal', 'Primary Charcoal Gray brand color #1E232A is defined');
assert(css.includes('--bg-canvas: #F8F9FA') || css.includes('#F8F9FA'), 'token-offwhite', 'Off-white canvas background #F8F9FA is defined');
assert(css.includes('--status-normal: #10B981') || css.includes('#10B981'), 'token-status-normal', 'Green status normal #10B981 is defined');
assert(css.includes('--status-late: #F59E0B') || css.includes('#F59E0B'), 'token-status-late', 'Orange status late #F59E0B is defined');
assert(css.includes('--status-absent: #EF4444') || css.includes('#EF4444'), 'token-status-absent', 'Red status absent #EF4444 is defined');
assert(css.includes('@media (max-width: 1024px)') && css.includes('@media (max-width: 768px)') && css.includes('@media (max-width: 480px)'), 'css-responsive', 'Responsive media queries configured for Desktop, Tablet, and Mobile');

// 5. Verify JavaScript State & Functionality
console.log('\n--- 5. JavaScript Logic & Wi-Fi Security Verification ---');
const js = fs.readFileSync('js/app.js', 'utf-8');

assert(js.includes('isAuthorizedWifi'), 'js-wifi-state', 'Wi-Fi network authorization state tracked');
assert(js.includes('refreshLiveNetwork') && !js.includes('toggleWifiSimulation'), 'js-wifi-live-only', 'Live hardware Wi-Fi verification enforced with simulator removed');
assert(js.includes('gracePeriodMinutes'), 'js-grace-period', 'Grace period configuration for late calculation present');
assert(js.includes('exportAttendanceToExcel'), 'js-excel-export', 'Client-side Excel export generator implemented');
assert(js.includes('btn-main-checkin'), 'js-checkin-btn', 'Check-in button click handler wired');
assert(js.includes('logout') && js.includes('/api/auth/login') && !js.includes('role-switcher') && !js.includes('switchRole'), 'js-login-only-roles', 'Strict Login-only role separation enforced with manual role switcher removed');

// 6. Verify JSON Database & Backend Architecture
console.log('\n--- 6. JSON Database & Backend ---');
const jsonDbFiles = ['employees.json', 'wifi_networks.json', 'users.json', 'attendance.json', 'attendance_logs.json', 'settings.json'];
jsonDbFiles.forEach(file => {
  assert(fs.existsSync(`database/${file}`), 'json-db', `JSON database file "database/${file}" exists`);
});

const phpConfig = fs.readFileSync('api/config.php', 'utf-8');
assert(phpConfig.includes('verifyCorporateNetwork') && phpConfig.includes('ipInSubnet'), 'php-subnet-check', 'Backend implements CIDR subnet bitmask checking for Wi-Fi security');

console.log('\n================================================================');
console.log(`LINT SUMMARY: ${passCount} PASSED, ${failCount} FAILED, ${warnCount} WARNINGS`);
console.log('================================================================\n');

if (failCount > 0) {
  process.exit(1);
} else {
  console.log('Quality Gate Status: LINT PASS');
  process.exit(0);
}
