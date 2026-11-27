const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const path = require('node:path');
const { randomUUID } = require('node:crypto');
const { chromium } = require(process.env.PLAYWRIGHT_MODULE_PATH || 'playwright');

const base = (process.env.BASE_URL || 'http://127.0.0.1:3000').replace(/\/$/, '');
const out = process.env.TEST_OUTPUT_DIR || path.join(__dirname, 'test-results', 'browser');
const label = `browser-smoke-${randomUUID()}`;
const api = `${base}/api/tasks`;
const normalize = items => [...items].sort((a, b) => a._id.localeCompare(b._id));
let browser;
let createdId;

(async () => {
  await fs.mkdir(out, { recursive: true });
  const beforeResponse = await fetch(api);
  assert.equal(beforeResponse.status, 200);
  const before = await beforeResponse.json();
  assert.ok(Array.isArray(before), 'API must return a task array');
  const errors = [];
  browser = await chromium.launch({
    channel: process.env.BROWSER_CHANNEL || 'chrome',
    headless: true,
    args: ['--disable-gpu'],
    timeout: 60000,
  });
  const context = await browser.newContext({ viewport: { width: 1280, height: 900 } });
  const page = await context.newPage();
  page.setDefaultTimeout(45000);
  page.on('pageerror', error => errors.push(error.message));
  await page.goto(base, { waitUntil: 'domcontentloaded', timeout: 60000 });
  await page.getByPlaceholder('Add New TO-DO').fill(label);
  const [createdResponse] = await Promise.all([
    page.waitForResponse(r => r.request().method() === 'POST' && new URL(r.url()).pathname === '/api/tasks'),
    page.getByRole('button', { name: /add task/i }).click(),
  ]);
  assert.equal(createdResponse.status(), 200);
  const created = await createdResponse.json();
  assert.equal(created.task, label);
  assert.match(created._id, /^[a-f0-9]{24}$/i);
  createdId = created._id;
  const row = page.locator('.task_container').filter({ hasText: label });
  await row.waitFor({ state: 'visible' });
  const [updatedResponse] = await Promise.all([
    page.waitForResponse(r => r.request().method() === 'PUT' && new URL(r.url()).pathname === `/api/tasks/${createdId}`),
    row.getByRole('checkbox').check(),
  ]);
  assert.equal(updatedResponse.status(), 200);
  await page.reload({ waitUntil: 'domcontentloaded' });
  await row.waitFor({ state: 'visible' });
  assert.equal(await row.getByRole('checkbox').isChecked(), true, 'Completion must survive reload');
  await page.screenshot({ path: path.join(out, 'completed-task.png'), fullPage: true });
  const [deletedResponse] = await Promise.all([
    page.waitForResponse(r => r.request().method() === 'DELETE' && new URL(r.url()).pathname === `/api/tasks/${createdId}`),
    row.getByRole('button', { name: /delete/i }).click(),
  ]);
  assert.equal(deletedResponse.status(), 200);
  assert.equal((await deletedResponse.json())._id, createdId);
  await row.waitFor({ state: 'detached' });
  await page.reload({ waitUntil: 'domcontentloaded' });
  const after = await (await fetch(api)).json();
  assert.deepEqual(normalize(after), normalize(before), 'Existing tasks must remain unchanged');
  createdId = null;
  assert.deepEqual(errors, [], 'Browser must have no uncaught JavaScript errors');
  await page.screenshot({ path: path.join(out, 'frontend.png'), fullPage: true });
  const result = { passed: true, browser: await browser.version(), base, checks: ['render', 'UI create', 'UI read', 'UI update', 'reload persistence', 'UI delete', 'original data preserved', 'no page errors'], existingTasks: before.length };
  await fs.writeFile(path.join(out, 'result.json'), JSON.stringify(result, null, 2));
  console.log(JSON.stringify(result));
})().catch(async error => {
  console.error(error.stack);
  await fs.mkdir(out, { recursive: true });
  await fs.writeFile(path.join(out, 'failure.txt'), error.stack || String(error));
  process.exitCode = 1;
}).finally(async () => {
  if (createdId) {
    // Clean up only this test's unique task, never an existing task.
    const items = await (await fetch(api)).json();
    if (Array.isArray(items) && items.some(t => t._id === createdId && t.task === label)) {
      await fetch(`${api}/${createdId}`, { method: 'DELETE' });
    }
  }
  if (browser) await browser.close();
});
