import { ChevronLeft, ClipboardCopy, Table2 } from "lucide-react";
import type { PlannerTask, TaskStatus, ViewMode } from "../types";

const statusOrder: TaskStatus[] = ["已完成", "推进中", "规划中", "待开始"];

interface SummaryBoardProps {
  tasks: PlannerTask[];
  viewMode: ViewMode;
  periodLabel: string;
  periodRange: string;
  today: string;
  onCopySummary: (text: string) => void;
  onCopyTable: (text: string) => void;
  onBack: () => void;
}

export function SummaryBoard(props: SummaryBoardProps) {
  const total = props.tasks.length;
  const done = props.tasks.filter((task) => task.status === "已完成").length;
  const active = props.tasks.filter((task) => task.status === "推进中").length;
  const planning = props.tasks.filter((task) => task.status === "规划中").length;
  const todo = props.tasks.filter((task) => task.status === "待开始").length;
  const rate = total > 0 ? Math.round((done / total) * 100) : 0;
  const moduleStats = buildModuleStats(props.tasks);
  const upcoming = props.tasks
    .filter((task) => task.status !== "已完成" && task.end >= props.today)
    .sort((left, right) => left.end.localeCompare(right.end) || left.order - right.order)
    .slice(0, 5);
  const reportText = buildReportText(props.tasks, props.viewMode, props.periodRange, rate);
  const tableText = buildTableText(props.tasks);

  return (
    <section className="summary-board" aria-label="任务总结">
      <header className="board-header">
        <div className="board-heading">
          <button type="button" className="subpage-back" onClick={props.onBack}><ChevronLeft size={16} />返回</button>
          <div>
            <span className="board-kicker">本地统计 · {props.periodLabel}</span>
            <h1>任务总结</h1>
            <p>基于当前周期任务生成统计，不调用 AI，也不上传数据。</p>
          </div>
        </div>
        <div className="board-actions">
          <button className="board-primary-action" onClick={() => props.onCopySummary(reportText)} disabled={total === 0}>
            <ClipboardCopy size={14} />复制总结
          </button>
          <button className="board-secondary-action" onClick={() => props.onCopyTable(tableText)} disabled={total === 0}>
            <Table2 size={14} />复制表格
          </button>
        </div>
      </header>

      <div className="summary-stat-grid" aria-label="周期统计">
        <SummaryStat label="总计" value={total} />
        <SummaryStat label="已完成" value={done} />
        <SummaryStat label="推进中" value={active} />
        <SummaryStat label="规划中" value={planning} />
        <SummaryStat label="待开始" value={todo} />
        <SummaryStat label="完成率" value={`${rate}%`} />
      </div>

      <div className="summary-columns">
        <section className="summary-section">
          <h3>状态分布</h3>
          <div className="summary-list">
            {statusOrder.map((status) => (
              <SummaryRow key={status} label={status} value={props.tasks.filter((task) => task.status === status).length} total={total} />
            ))}
          </div>
        </section>

        <section className="summary-section">
          <h3>模块分布</h3>
          {moduleStats.length === 0 ? (
            <p className="summary-muted">当前周期暂无模块数据。</p>
          ) : (
            <div className="summary-list">
              {moduleStats.map((item) => (
                <SummaryRow key={item.name} label={item.name} value={item.count} total={total} />
              ))}
            </div>
          )}
        </section>
      </div>

      <section className="summary-section">
        <h3>即将截止</h3>
        {upcoming.length === 0 ? (
          <p className="summary-muted">当前周期暂无待处理的临近截止任务。</p>
        ) : (
          <div className="upcoming-list">
            {upcoming.map((task) => (
              <div key={task.id} className="upcoming-row">
                <strong>{task.title}</strong>
                <span>{task.module} · {task.owner}</span>
                <time>{task.end}</time>
              </div>
            ))}
          </div>
        )}
      </section>
    </section>
  );
}

function SummaryStat(props: { label: string; value: number | string }) {
  return (
    <div className="summary-stat">
      <span>{props.label}</span>
      <strong>{props.value}</strong>
    </div>
  );
}

function SummaryRow(props: { label: string; value: number; total: number }) {
  const percent = props.total > 0 ? Math.round((props.value / props.total) * 100) : 0;
  return (
    <div className="summary-row">
      <span>{props.label}</span>
      <div className="summary-bar-track"><i style={{ width: `${percent}%` }} /></div>
      <strong>{props.value}</strong>
    </div>
  );
}

function buildModuleStats(tasks: PlannerTask[]) {
  const counts = new Map<string, number>();
  for (const task of tasks) counts.set(task.module, (counts.get(task.module) ?? 0) + 1);
  return [...counts.entries()]
    .map(([name, count]) => ({ name, count }))
    .sort((left, right) => right.count - left.count || left.name.localeCompare(right.name, "zh"))
    .slice(0, 8);
}

function buildReportText(tasks: PlannerTask[], viewMode: ViewMode, periodRange: string, rate: number) {
  const title = reportTitle(viewMode, periodRange);
  const lines = [
    `${title}（${periodRange}）`,
    `总计： ${tasks.length} 项`,
    `已完成： ${tasks.filter((task) => task.status === "已完成").length} 项`,
    `推进中： ${tasks.filter((task) => task.status === "推进中").length} 项`,
    `规划中： ${tasks.filter((task) => task.status === "规划中").length} 项`,
    `待开始： ${tasks.filter((task) => task.status === "待开始").length} 项`,
    `完成率： ${rate}%`,
  ];

  for (const status of statusOrder) {
    const group = tasks.filter((task) => task.status === status);
    if (group.length === 0) continue;
    lines.push(`${status}（${group.length}）：`);
    group.forEach((task, index) => {
      lines.push(`${index + 1}. ${sanitize(task.title)}｜${sanitize(task.module)}｜${sanitize(task.owner)}｜截止 ${formatMonthDay(task.end)}`);
      const note = sanitize(task.note);
      if (note) lines.push(`  便签： ${note}`);
    });
  }

  return lines.join("\n");
}

function buildTableText(tasks: PlannerTask[]) {
  return [
    "任务名称\t模块\t负责人\t状态\t开始日期\t截止日期\t便签",
    ...tasks.map((task) => [
      sanitize(task.title),
      sanitize(task.module),
      sanitize(task.owner),
      task.status,
      formatMonthDay(task.start),
      formatMonthDay(task.end),
      sanitize(task.note),
    ].join("\t")),
  ].join("\n");
}

function reportTitle(viewMode: ViewMode, periodRange: string) {
  if (viewMode === "周") return "本周工作总结";
  if (viewMode === "月") {
    const [year, month] = periodRange.split(".").map((part) => Number(part));
    return Number.isFinite(year) && Number.isFinite(month) ? `${year}年${month}月工作总结` : "本月工作总结";
  }
  if (viewMode === "季度") {
    const match = periodRange.match(/^(\d{4})年第(\d)季度$/);
    return match ? `${match[1]}年第${match[2]}季度工作总结` : "本季度工作总结";
  }
  return "全部工作总结";
}

function formatMonthDay(value: string) {
  const parts = value.split("-");
  if (parts.length !== 3) return value;
  return `${parts[1]}.${parts[2]}`;
}

function sanitize(value: string) {
  return value.replace(/[\r\n\t]+/g, " ").trim();
}
