// Drives Shroud in Chromium (or Firefox with BROWSER=firefox) for checks and screenshots: node tools/browse.mjs <script.mjs>
import { chromium, firefox } from 'playwright-core';
import { existsSync, readdirSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { homedir } from 'node:os';

function chromePath() {
  if (process.env.CHROME) return process.env.CHROME;
  if (!existsSync(join(homedir(), '.cache/ms-playwright')) && existsSync('/usr/bin/chromium-browser')) return '/usr/bin/chromium-browser';
  const base = join(homedir(), '.cache/ms-playwright');
  const dir = readdirSync(base).filter((d) => d.startsWith('chromium-')).sort().pop();
  const p = join(base, dir, 'chrome-linux64/chrome');
  if (existsSync(p)) return p;
  return join(base, dir, 'chrome-linux/chrome');
}

const BASE = process.env.SHROUD_URL || 'http://localhost:8790/';
const FF = process.env.BROWSER === 'firefox';
const browser = FF ? await firefox.launch({ headless: process.env.HEADED !== '1', firefoxUserPrefs: { 'media.navigator.streams.fake': true, 'media.navigator.permission.disabled': true, 'media.autoplay.default': 0 } }) : await chromium.launch({ executablePath: chromePath(), headless: process.env.HEADED !== '1', args: ['--disable-gpu-sandbox', '--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream', '--autoplay-policy=no-user-gesture-required'] });
const context = await browser.newContext({ viewport: { width: 1440, height: 900 }, deviceScaleFactor: 1 });
const page = await context.newPage();
page.on('console', (m) => process.env.QUIET !== '1' && console.log(`[console.${m.type()}]`, m.text().slice(0, 300)));
page.on('pageerror', (e) => console.log('[pageerror]', process.env.V ? e.stack?.slice(0, 600) : e.message));
// Signed in as a test admin unless NOAUTH=1: the account is made with the relay key (RELAY_KEY=testkey) once.
if (!process.env.NOAUTH) {
  const { api } = await import('./api-client.mjs');
  process.env.BASE ??= BASE.replace(/\/$/, '');
  const creds = { username: process.env.TEST_USER || 'tester', password: 'password1' };
  let r = await api('pub', 'POST', '/auth/login', creds);
  if (!r.session) r = await api('pub', 'POST', '/auth/signup', { token: process.env.TEST_TOKEN || 'testkey', ...creds });
  if (!r.session) throw new Error('test sign-in failed: ' + JSON.stringify(r));
  await context.addInitScript((k) => localStorage.getItem('shroud:auth') || localStorage.setItem('shroud:auth', k), r.session);
}
const mod = await import(resolve(process.argv[2]));
try {
  await mod.default({ page, context, browser, BASE });
} finally {
  await browser.close();
}
