// Uses an isolated in-memory Tauri repository; no user's DB or server is opened.
import { createRequire } from 'node:module';
import { mkdir, writeFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
const require = createRequire(import.meta.url);
const { chromium } = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const out = process.env.SEQRA_TEST_OUTPUT || '../docs/verification/Seqra-Windows-2.8.0';
await mkdir(out, { recursive: true });
const browser = await chromium.launch({ channel: 'chrome', headless: true });
const page = await browser.newPage({ viewport: { width: 1248, height: 760 }, timezoneId: 'Asia/Shanghai' });
const errors = [], results = [];
page.on('pageerror', error => errors.push(error.message));
const check = (name, value = true) => { assert.ok(value, name); results.push({ name, pass: true }); };
await page.addInitScript(() => {
  const now = new Date();
  const day = offset => { const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() + offset); return `${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}-${String(d.getDate()).padStart(2,'0')}`; };
  const cutoff = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 14).getTime();
  const before = new Date(cutoff - 60000).toISOString(), after = new Date(cutoff + 60000).toISOString();
  const base = { note: '', status: '推进中', priority: '中', noteColor: 'paper', owner: '我', start: day(-20), end: day(0), order: 0, parentTaskId: null, spaceId: 'work', spaceModuleId: 'design', stepOrder: 0, createdAt: before, updatedAt: now.toISOString(), deletedAt: null, purgedAt: null, version: 1, syncStatus: 'synced', lastModifiedBy: 'windows' };
  const task = (id, title, extra = {}) => ({ ...base, id, title, ...extra });
  const tasks = [
    task('overdue-todo', '确认项目交付清单', { status: '待开始', priority: '高', end: day(-1), updatedAt: before }),
    task('overdue-ready', '整理素材归档', { priority: '高', end: day(-2) }),
    task('overdue-low', '核对较早的参考资料', { priority: '低', end: day(-3) }),
    task('todo', '准备项目演示', { status: '待开始', end: day(2), spaceId: null, spaceModuleId: null, updatedAt: before }),
    task('planning', '梳理下周的工作安排', { status: '规划中', end: day(4), updatedAt: before, spaceModuleId: null }),
    task('active-ready', '完成新一轮界面设计', { end: day(0) }),
    task('recent-child', '较长的主任务标题：保留子任务最新进展并检查空间关系列不会被挤压', { end: day(3), updatedAt: before }),
    task('done', '归档已完成项目', { status: '已完成', end: day(-5) }),
    task('ready-step', '已完成的设计子任务', { status: '已完成', parentTaskId: 'active-ready' }),
    task('deleted-step', '已删除的未完成子任务', { parentTaskId: 'active-ready', deletedAt: now.toISOString() }),
    task('overdue-step', '已完成的整理子任务', { status: '已完成', parentTaskId: 'overdue-ready' }),
    task('recent-step', '刚更新的子任务', { parentTaskId: 'recent-child', updatedAt: after }),
  ];
  const mode = new URL(location.href).searchParams.get('fixture');
  if (mode === 'no-overdue') for (const item of tasks) item.end = day(0);
  if (mode === 'no-ready') tasks.find(item => item.id === 'done').end = day(0);
  const selected = mode === 'reference' ? tasks.filter(item => ['overdue-todo','todo','planning','active-ready','done','ready-step'].includes(item.id)) : mode === 'no-ready' ? tasks.filter(item => !item.parentTaskId) : tasks;
  window.__data = { tasks: selected, spaces: [{ id: 'work', name: '工作', icon: 'folder', description: '', createdAt: before, updatedAt: before }], spaceModules: [{ id: 'design', name: '设计', spaceId: 'work', sortOrder: 0, createdAt: before, updatedAt: before }], cycles: [] };
  window.__focus = {};
  window.__TAURI_INTERNALS__ = { invoke: async (command, args = {}) => {
    if (command === 'load_planner_v2_data') return structuredClone(window.__data);
    if (command === 'save_planner_v2_data') { window.__data = structuredClone(args.data); return; }
    if (command === 'load_daily_focus_v2') return window.__focus[args.date] || [];
    if (command === 'save_daily_focus_v2') { window.__focus[args.date] = args.taskIds; return; }
    if (command === 'load_daily_focus_all_v2' || command === 'list_backups') return [];
    if (command === 'lan_server_status') return { running: false, port: 3100 };
    if (command === 'get_task_folder_link') return null;
    return null;
  } };
});
const baseURL = process.env.SEQRA_TEST_URL || 'http://127.0.0.1:1420';
const open = async (mode = '') => { await page.goto(`${baseURL}${mode ? `?fixture=${mode}` : ''}`); await page.getByRole('button', { name: '任务', exact: true }).click(); await page.locator('.v2-task-review').waitFor(); };
const groups = () => page.locator('.v2-task-page .v2-task-group').evaluateAll(nodes => nodes.map(node => node.getAttribute('aria-label')));
const ids = locator => locator.locator('.v2-task-row').evaluateAll(nodes => nodes.map(node => node.dataset.taskId));
const taskPage = page.locator('.v2-task-page');
const region = name => taskPage.getByRole('region', { name, exact: true });
try {
  await open();
  check('overdue precedes todo, planning, active and completed', JSON.stringify(await groups()) === JSON.stringify(['已逾期','待开始','规划中','推进中','已完成']));
  check('overdue priority takes precedence over due date; equal priority uses due date', JSON.stringify(await ids(region('已逾期'))) === JSON.stringify(['overdue-ready','overdue-todo','overdue-low']));
  check('overdue tasks are removed from their underlying status groups', JSON.stringify(await ids(region('待开始'))) === JSON.stringify(['todo']) && JSON.stringify(await ids(region('推进中'))) === JSON.stringify(['active-ready','recent-child']));
  check('completed group starts collapsed', await region('已完成').locator('.v2-group-toggle').getAttribute('aria-expanded') === 'false' && await region('已完成').locator('.v2-task-row').count() === 0);
  await region('已完成').locator('.v2-group-toggle').click();
  const all = await ids(taskPage);
  check('all eight root tasks appear exactly once and never show child tasks', all.length === 8 && new Set(all).size === 8 && all.includes('done') && !all.includes('ready-step'));
  check('past-due completed tasks remain only in completed', JSON.stringify(await ids(region('已完成'))) === JSON.stringify(['done']));
  check('relations show space and branch, space alone, or unclassified fallback', await page.locator('[data-task-id="active-ready"] .v2-task-row-relation').innerText() === '工作 / 设计' && await page.locator('[data-task-id="planning"] .v2-task-row-relation').innerText() === '工作' && await page.locator('[data-task-id="todo"] .v2-task-row-relation').innerText() === '暂不分类');
  check('task rows use the relation column rather than an inline chip', await taskPage.locator('.v2-task-row .v2-chip').count() === 0);
  for (const width of [1040,1248,1600]) {
    await page.setViewportSize({ width, height: 760 });
    const metrics = await taskPage.evaluate(el => ({
      filter: el.querySelector('.v2-segmented').getBoundingClientRect().width,
      rows: [...el.querySelectorAll('.v2-task-row')].map(row => ({ relation: row.querySelector('.v2-task-row-relation').getBoundingClientRect().x, date: row.querySelector('.v2-task-row-date').getBoundingClientRect().right })),
      fits: document.documentElement.scrollWidth <= innerWidth && el.scrollWidth <= Math.ceil(el.getBoundingClientRect().width),
    }));
    check(`compact 486px review filter at ${width}`, Math.abs(metrics.filter - 486) < 1);
    check(`relation and right-aligned dates remain fixed across rows at ${width}`, metrics.rows.every(row => Math.abs(row.relation - metrics.rows[0].relation) < 1 && Math.abs(row.date - metrics.rows[0].date) < 1));
    check(`long titles do not overflow at ${width}`, metrics.fits);
  }
  await taskPage.getByRole('button', { name: '待安排', exact: true }).click();
  check('planning review preserves overdue todo and ordinary todo only', JSON.stringify((await ids(taskPage)).sort()) === JSON.stringify(['overdue-todo','todo']));
  await taskPage.getByRole('button', { name: '待确认完成', exact: true }).click();
  check('ready review includes overdue tasks and ignores deleted unfinished children', JSON.stringify((await ids(taskPage)).sort()) === JSON.stringify(['active-ready','overdue-ready']));
  check('review follows Penpot flat results and explains unfinished parent semantics', await taskPage.locator('.v2-task-group').count() === 0 && await taskPage.getByText('子任务已完成，主任务还未标记完成', { exact: true }).isVisible());
  await taskPage.getByRole('button', { name: '长期未更新', exact: true }).click();
  check('stale review respects local midnight, newest child activity and excluded statuses', JSON.stringify(await ids(taskPage)) === JSON.stringify(['planning']));
  await open('no-overdue');
  check('empty overdue group moves below workflow and above completed', JSON.stringify(await groups()) === JSON.stringify(['待开始','规划中','推进中','已逾期','已完成']) && await region('已逾期').getByText('暂无任务', { exact: true }).count() === 1);
  await open('no-ready');
  await taskPage.getByRole('button', { name: '待确认完成', exact: true }).click();
  check('review with no matches shows explanatory empty state and retains filter', await taskPage.getByText('没有符合条件的任务', { exact: true }).isVisible() && await taskPage.locator('.v2-task-group').count() === 0 && await taskPage.getByRole('button', { name: '全部任务', exact: true }).isVisible());
  await page.getByRole('button', { name: '数据', exact: true }).click();
  await page.locator('.v2-stat-card').filter({ hasText: '已完成' }).click();
  const completedMetric = page.getByRole('dialog', { name: '已完成任务', exact: true });
  await completedMetric.locator('[data-task-id="done"]').click({ button: 'right' });
  await page.getByRole('menuitem', { name: '打开任务页', exact: true }).click();
  const detail = page.getByRole('dialog', { name: '任务详情', exact: true });
  await detail.waitFor();
  await region('已完成').locator('button[aria-expanded="true"]').waitFor();
  check('opening a completed task from Data automatically expands its group', await region('已完成').locator('.v2-group-toggle').getAttribute('aria-expanded') === 'true');
  await detail.getByRole('button', { name: '完成编辑', exact: true }).click();
  await detail.waitFor({ state: 'detached' });
  check('completed task remains visible after flipping back from detail', await region('已完成').locator('[data-task-id="done"]').isVisible());
  await region('已完成').locator('.v2-group-toggle').click();
  await taskPage.getByRole('button', { name: '待安排', exact: true }).click();
  await taskPage.getByRole('button', { name: '全部任务', exact: true }).click();
  check('manual completion-group collapse survives unrelated filter changes', await region('已完成').locator('.v2-group-toggle').getAttribute('aria-expanded') === 'false');
  await page.setViewportSize({ width: 1248, height: 760 });
  await open('reference');
  await page.evaluate(async () => { await document.fonts.ready; await new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))); });
  check('one application shell and header after navigation and resizing', await page.locator('.v2-shell').count() === 1 && await page.locator('.v2-header').count() === 1);
  await page.waitForTimeout(250);
  await page.screenshot({ animations: 'disabled', path: `${out}/15-task-groups.png` });
  await taskPage.getByRole('button', { name: '待确认完成', exact: true }).click();
  await page.screenshot({ animations: 'disabled', path: `${out}/16-task-review.png` });
  check('no uncaught browser errors', errors.length === 0);
  await writeFile(`${out}/task-page-browser-tests.json`, JSON.stringify({ results, errors, scope: 'Production TaskPage with isolated Tauri mock; Asia/Shanghai; no user data' }, null, 2));
  console.log(JSON.stringify({ passed: results.length, errors }));
} catch (error) {
  await page.screenshot({ path: `${out}/task-page-failure.png` });
  await writeFile(`${out}/task-page-browser-tests.json`, JSON.stringify({ results, errors, failure: String(error) }, null, 2));
  throw error;
} finally { await browser.close(); }
