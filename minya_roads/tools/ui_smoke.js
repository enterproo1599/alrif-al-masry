#!/usr/bin/env node
/*
 * ui_smoke.js — فحص واجهة التطبيق بمتصفح حقيقي (Playwright).
 *
 * ليس جزءًا من البناء ولا يحتاج إلى جهاز أندرويد.
 * التشغيل:
 *   (cd app/assets && python3 -m http.server 8765 &)
 *   NODE_PATH=$(npm root -g) node tools/ui_smoke.js
 *
 * متغيرات اختيارية:
 *   BASE_URL   (افتراضي http://127.0.0.1:8765/index.html)
 *   CHROME     مسار Chromium إن لم يعثر عليه Playwright
 *   SHOTS      مجلد الصور (افتراضي /tmp/minya_shots)
 */
'use strict';
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const BASE_URL = process.env.BASE_URL || 'http://127.0.0.1:8765/index.html';
const SHOTS = process.env.SHOTS || '/tmp/minya_shots';
const EXE = process.env.CHROME || '/opt/ms-playwright/chromium-1212/chrome-linux/chrome';

const checks = [];
function ok(name, pass, detail) {
  checks.push({ name, pass: !!pass, detail });
  console.log((pass ? 'PASS  ' : 'FAIL  ') + name + (detail && !pass ? ' — ' + JSON.stringify(detail) : ''));
}
const sleep = ms => new Promise(r => setTimeout(r, ms));

(async () => {
  fs.mkdirSync(SHOTS, { recursive: true });
  const browser = await chromium.launch({ headless: true, executablePath: EXE, args: ['--no-sandbox'] });
  const page = await browser.newPage({ viewport: { width: 800, height: 1333 }, deviceScaleFactor: 1 });
  page.setDefaultTimeout(10000);
  page.setDefaultNavigationTimeout(15000);
  const pageErrors = [];
  const consoleErrors = [];
  page.on('pageerror', e => pageErrors.push(String(e && e.message || e)));
  page.on('console', m => {
    if (m.type() !== 'error') return;
    const t = m.text();
    if (/favicon\.ico/.test(t)) return;
    consoleErrors.push(t);
  });

  console.log('> loading ' + BASE_URL);
  await page.goto(BASE_URL, { waitUntil: 'load' });
  await page.waitForSelector('#loginScreen:not(.is-hidden)', { timeout: 8000 });
  ok('login screen renders', await page.isVisible('#loginScreen'));
  ok('project title is present', (await page.textContent('body')).includes('مدقات غرب غرب المنيا'));
  await page.screenshot({ path: path.join(SHOTS, '01-login.png'), fullPage: false });

  // PIN 2026 through the on-screen keypad
  console.log('> entering PIN 2026');
  for (const d of ['2', '0', '2', '6']) await page.click('[data-k="' + d + '"]');
  await page.waitForSelector('#app:not(.is-hidden)', { timeout: 8000 });
  await sleep(900);
  ok('PIN 2026 opens the app', await page.isVisible('#app'));
  const sub = await page.textContent('#topSub');
  ok('home subtitle has 46 roads and 778 records', /46/.test(sub) && /778/.test(sub), sub);
  ok('home KPI ring is rendered', (await page.locator('#ringValue').count()) > 0);
  await page.screenshot({ path: path.join(SHOTS, '02-home.png'), fullPage: true });

  const tabs = ['map', 'roads', 'exec', 'tests', 'more', 'home'];
  await page.addStyleTag({ content: '*,*::before,*::after{animation:none!important;transition:none!important}' });
  for (const tab of tabs) {
    console.log('> tab ' + tab);
    await page.click('#bottomnav button[data-tab="' + tab + '"]');
    await sleep(700);
    const len = (await page.textContent('#view')).trim().length;
    ok('tab "' + tab + '" renders content', len > 40, len);
    await page.screenshot({ path: path.join(SHOTS, '03-' + tab + '.png'), fullPage: false });
  }

  // Add a completed sector on MR2 / g2
  console.log('> adding a completed sector');
  await page.click('#bottomnav button[data-tab="exec"]');
  await sleep(300);
  await page.selectOption('[data-f="exec.road"]', 'MR2');
  await page.click('[data-act="execLayer"][data-layer="g2"]');
  await page.fill('[data-f="exec.from"]', '0+100');
  await page.fill('[data-f="exec.to"]', '0+220');
  const before = await page.evaluate(() => (JSON.parse(localStorage.getItem('minya.state.v3') || '{"sections":[]}').sections || []).length);
  await page.click('[data-act="saveSection"]');
  await sleep(700);
  const after = await page.evaluate(() => (JSON.parse(localStorage.getItem('minya.state.v3') || '{"sections":[]}').sections || []));
  const baseline = before || 778; // أول حفظ يحدث عند commit؛ الحالة الابتدائية 778 من CSV
  ok('adding a sector increments the records', after.length === baseline + 1, { before: baseline, after: after.length });
  const added = after[after.length - 1];
  ok('added sector keeps road/layer/stations', added.road === 'MR2' && added.layer === 'g2' && added.from === 100 && added.to === 220, added);

  // Add a layer-aware CBR test: g2 requires >= 80
  console.log('> adding a layer-aware test');
  await page.click('#bottomnav button[data-tab="tests"]');
  await sleep(400);
  await page.click('[data-act="newTest"]');
  await page.waitForSelector('[data-act="saveTest"]');
  await page.selectOption('[data-f="draft.road"]', 'MR2');
  await page.fill('[data-f="draft.station"]', '0+150');
  await page.selectOption('[data-f="draft.type"]', 'cbr');
  await page.selectOption('[data-f="draft.layer"]', 'g2');
  await page.fill('[data-result="cbr"]', '85');
  await page.click('[data-act="saveTest"]');
  await sleep(700);
  const tests = await page.evaluate(() => (JSON.parse(localStorage.getItem('minya.state.v3') || '{"tests":[]}').tests || []));
  const nt = tests[tests.length - 1];
  ok('new test is stored with layer g2', nt && nt.layer === 'g2' && nt.type === 'cbr', nt);
  ok('layer-aware CBR (85 on g2) is a pass', nt && nt.status === 'pass', nt && nt.status);
  await page.screenshot({ path: path.join(SHOTS, '04-test-added.png'), fullPage: false });

  // Guest mode is read-only
  console.log('> checking guest read-only mode');
  await page.click('#bottomnav button[data-tab="more"]');
  await sleep(300);
  await page.click('[data-act="logout"]');
  await page.click('[data-act="confirmYes"]');
  await page.waitForSelector('#guestBtn', { timeout: 5000 });
  await page.click('#guestBtn');
  await page.waitForSelector('#app:not(.is-hidden)', { timeout: 5000 });
  await sleep(500);
  await page.click('#bottomnav button[data-tab="exec"]');
  await sleep(400);
  await page.click('[data-act="newSection"]');
  await sleep(300);
  const toastText = await page.textContent('#toastRoot');
  ok('guest mode blocks editing with a clear message', /وضع الضيف/.test(toastText || ''), toastText);
  await page.screenshot({ path: path.join(SHOTS, '05-guest-blocked.png'), fullPage: false });

  ok('no uncaught page errors', pageErrors.length === 0, pageErrors);
  ok('no console errors (except favicon)', consoleErrors.length === 0, consoleErrors);

  await browser.close();
  const failed = checks.filter(c => !c.pass);
  console.log('\nRESULT: ' + (checks.length - failed.length) + ' passed, ' + failed.length + ' failed');
  console.log('Screenshots: ' + SHOTS);
  if (failed.length) process.exitCode = 1;
})().catch(e => { console.error('SMOKE CRASH:', e && e.stack || e); process.exit(2); });
