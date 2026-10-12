import { createRequire } from 'node:module';
import { mkdir, writeFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
const require = createRequire(import.meta.url), { chromium } = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const out = process.env.SEQRA_TEST_OUTPUT || '../docs/verification/Seqra-Windows-2.8.0';
await mkdir(out, { recursive: true });
const browser = await chromium.launch({ channel: 'chrome', headless: true });
const page = await browser.newPage({ viewport: { width: 1248, height: 760 }, timezoneId: 'Asia/Shanghai' });
await page.clock.setFixedTime(new Date('2026-10-15T04:00:00Z'));
const results = [], errors = [];
page.on('pageerror', error => errors.push(error.message));
const check = (name, condition = true) => { assert.ok(condition, name); results.push({ name, pass: true }); };
await page.addInitScript(() => {
  const now = new Date().toISOString();
  const meta = { createdAt: now, updatedAt: now, deletedAt: null, version: 1, syncStatus: 'synced', lastModifiedBy: 'windows' };
  const base = { ...meta, note: '', status: '待开始', priority: '高', noteColor: 'paper', owner: '我', start: '2026-10-12', end: '2026-10-15', order: 10, parentTaskId: null, spaceId: null, spaceModuleId: null, stepOrder: 0 };
  window.__data = {
    tasks: [
      { ...base, id: 'todo', title: '当前任务' },
      { ...base, id: 'done', title: '完成的任务', status: '已完成' },
      { ...base, id: 'overdue', title: '逾期的任务', end: '2026-10-14' },
      { ...base, id: 'planning', title: '规划的任务', status: '规划中', note: '正在梳理' },
      { ...base, id: 'active', title: '推进的任务', status: '推进中', spaceId: 'space' },
    ], spaces: [{ ...meta, id: 'space', name: '设计空间', description: '', color: '#34C08B', icon: 'house' }], spaceModules: [], cycles: [],
  };
  window.__TAURI_INTERNALS__ = { invoke: async (command, args) => {
    if (command === 'load_planner_v2_data') return structuredClone(window.__data);
    if (command === 'save_planner_v2_data') { window.__data = structuredClone(args.data); return; }
    if (command === 'load_daily_focus_v2') return [];
    return null;
  } };
});
const metric = label => page.locator('.v2-stat-card').filter({ hasText: label });
const dialog = name => page.getByRole('dialog', { name, exact: true });
const detail = dialog('任务详情');
const all = dialog('任务总数');
const row = (scope, id) => scope.locator(`.v2-stat-popover-row[data-task-id="${id}"]`);
const routeTitle = () => page.locator('.v2-header-title').innerText();
const closeDetail = async () => { await page.keyboard.press('Escape'); await detail.waitFor({ state: 'detached' }); };
try {
  await page.goto(process.env.SEQRA_TEST_URL || 'http://127.0.0.1:1420');
  await page.getByRole('button', { name: '数据', exact: true }).click();
  check('Penpot data overview has four separate status bars', JSON.stringify(await page.locator('.v2-data-status-row > span:first-child').allTextContents()) === JSON.stringify(['待开始', '规划中', '推进中', '已完成']));
  check('status bars count raw status separately from overdue', JSON.stringify(await page.locator('.v2-data-status-count').allTextContents()) === JSON.stringify(['2', '1', '1', '1']));
  check('data statistics have transparent backgrounds', await page.locator('.v2-data-page .v2-stat-card').evaluateAll(els => els.every(el => getComputedStyle(el).backgroundColor === 'rgba(0, 0, 0, 0)')));
  check('both data distribution panels are 230px high', await page.locator('.v2-data-content-grid .v2-data-card').evaluateAll(els => els.length === 2 && els.every(el => Math.abs(el.getBoundingClientRect().height - 230) < 1)));
  for (const width of [1040, 1600, 1248]) {
    await page.setViewportSize({ width, height: 760 });
    await page.evaluate(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));
    check(`data panels fit ${width}px viewport`, await page.locator('.v2-data-content-grid').evaluate(el => el.getBoundingClientRect().right <= innerWidth && el.scrollWidth <= el.clientWidth));
  }
  await page.screenshot({ animations: 'disabled', path: `${out}/14-data-parity.png` });
  await metric('任务总数').focus(); await page.keyboard.press('Enter'); await all.waitFor();
  check('keyboard opens modal statistics dialog', await all.getAttribute('aria-modal') === 'true' && await all.locator('.v2-stat-popover-row').count() === 5);
  check('dialog receives focus', await all.evaluate(el => el.contains(document.activeElement)));
  await page.keyboard.press('Control+f'); check('modal blocks global search shortcut', await all.evaluate(el => el.contains(document.activeElement)));
  await page.keyboard.press('Control+,'); check('modal blocks global settings shortcut', await all.isVisible());
  for (let i = 0; i < 7; i++) { await page.keyboard.press('Tab'); check(`forward Tab stays in statistic dialog ${i + 1}`, await all.evaluate(el => el.contains(document.activeElement))); }
  await all.getByRole('button', { name: '关闭', exact: true }).focus(); await page.keyboard.press('Shift+Tab');
  check('reverse Tab wraps to last task', await all.locator('.v2-stat-popover-row').last().evaluate(el => el === document.activeElement));
  check('metric tasks sort by earliest deadline', await all.locator('.v2-stat-popover-row').first().getAttribute('data-task-id') === 'overdue');
  check('row shows space and localized due date', (await row(all, 'active').innerText()).includes('设计空间 · 截止 10月15日 · 推进中'));
  check('completed status dot ignores high priority', await row(all, 'done').locator('.v2-dot').evaluate(el => getComputedStyle(el).backgroundColor === 'rgb(47, 102, 89)'));
  check('overdue status is explicit and colored', (await row(all, 'overdue').innerText()).includes('暂不分类 · 截止 10月14日 · 逾期') && await row(all, 'overdue').locator('.v2-dot').evaluate(el => getComputedStyle(el).backgroundColor === 'rgb(146, 62, 48)'));
  await row(all, 'active').focus(); await page.keyboard.press('Shift+F10'); await page.getByRole('menu').waitFor(); await page.keyboard.press('Escape');
  check('nested menu Escape leaves metric dialog open', await all.isVisible() && await page.getByRole('menu').count() === 0);
  check('menu Escape restores originating row focus', await row(all, 'active').evaluate(el => el === document.activeElement));
  await row(all, 'active').click({ button: 'right' }); await page.getByRole('menuitem', { name: '编辑任务', exact: true }).click(); const edit = dialog('编辑任务'); await edit.waitFor();
  check('context edit opens real task form while preserving data page', await routeTitle() === '数据' && await all.count() === 1);
  await page.keyboard.press('Escape'); await edit.waitFor({ state: 'detached' });
  check('nested edit Escape preserves metric dialog and row focus', await all.isVisible() && await row(all, 'active').evaluate(el => el === document.activeElement));
  await row(all, 'active').click({ button: 'right' }); await page.getByRole('menuitem', { name: '编辑任务', exact: true }).click(); await edit.waitFor();
  await edit.getByRole('textbox', { name: '标题', exact: true }).fill('推进任务已编辑'); await edit.getByRole('button', { name: '保存修改', exact: true }).click(); await edit.waitFor({ state: 'detached' });
  check('editing from metric persists task and updates row', await page.evaluate(() => window.__data.tasks.find(task => task.id === 'active').title) === '推进任务已编辑' && (await row(all, 'active').innerText()).includes('推进任务已编辑'));
  await row(all, 'overdue').click(); await detail.waitFor();
  check('single click opens detail without changing data route', await routeTitle() === '数据' && await all.count() === 1);
  await closeDetail(); check('detail Escape returns to metric row', await all.isVisible() && await row(all, 'overdue').evaluate(el => el === document.activeElement));
  await row(all, 'todo').focus(); await page.keyboard.press('Enter'); await detail.waitFor(); check('keyboard row activation stays on data route', await routeTitle() === '数据'); await closeDetail();
  await page.keyboard.press('Escape'); await all.waitFor({ state: 'detached' }); check('Escape restores source metric focus', await metric('任务总数').evaluate(el => el === document.activeElement));
  await metric('完成率').click(); const progress = dialog('完成率明细'); await progress.waitFor(); check('completion rate explains all tasks, not only done', await progress.locator('.v2-stat-popover-row').count() === 5); await page.keyboard.press('Escape');
  await metric('已完成').click(); const done = dialog('已完成任务'); await done.waitFor(); check('completed metric filters tasks', await done.locator('.v2-stat-popover-row').count() === 1 && await row(done, 'done').count() === 1); await done.getByRole('button', { name: '关闭', exact: true }).click();
  await metric('逾期').click(); const overdue = dialog('逾期任务'); await overdue.waitFor(); check('overdue metric filters tasks', await overdue.locator('.v2-stat-popover-row').count() === 1 && await row(overdue, 'overdue').count() === 1);
  await page.screenshot({ animations: 'disabled', path: `${out}/data-metric-dialog.png` });
  await row(overdue, 'overdue').dblclick(); await detail.waitFor(); check('double click explicitly opens task route and closes metric', await routeTitle() === '任务' && await overdue.count() === 0); await closeDetail();
  await page.getByRole('button', { name: '数据', exact: true }).click(); await metric('任务总数').click(); await row(all, 'done').click({ button: 'right' }); await page.getByRole('menuitem', { name: '打开任务页', exact: true }).click(); await detail.waitFor();
  check('context open task page changes route explicitly', await routeTitle() === '任务' && await all.count() === 0); await closeDetail();
  await page.getByRole('button', { name: '数据', exact: true }).click(); await page.getByRole('button', { name: '下一期', exact: true }).click(); await metric('任务总数').click(); await all.waitFor();
  check('empty metric keeps accessible close control', await all.getByText('无任务', { exact: true }).count() === 1); await page.keyboard.press('Tab'); check('empty metric traps focus on close', await all.getByRole('button', { name: '关闭', exact: true }).evaluate(el => el === document.activeElement)); await page.keyboard.press('Escape'); await all.waitFor({ state: 'detached' });
  check('only one app shell and header exist', await page.locator('.v2-shell').count() === 1 && await page.locator('.v2-header').count() === 1 && await page.locator('.v2-brand').count() === 1);
  check('no uncaught errors', errors.length === 0);
  await writeFile(`${out}/data-metrics-browser-tests.json`, JSON.stringify({ results, errors, scope: 'Fixed-date mock state; no native database' }, null, 2)); console.log(JSON.stringify({ passed: results.length, errors }));
} catch (error) {
  await page.screenshot({ path: `${out}/data-metrics-failure.png` });
  await writeFile(`${out}/data-metrics-browser-tests.json`, JSON.stringify({ results, errors, failure: String(error) }, null, 2)); throw error;
} finally { await browser.close(); }
