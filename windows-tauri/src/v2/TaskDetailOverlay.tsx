import { useEffect, useLayoutEffect, useRef, useState } from "react";
import type { ReactNode } from "react";
import { CalendarDays, Flag, Folder, MoreHorizontal, Pencil } from "lucide-react";
import type { TaskV2 } from "../domain/plannerV2";
import { useApp } from "./store";
import { monthDay } from "./dates";
import { priorityColor, statusColor } from "./theme";
import { ConfirmDialog, ContextMenu, Sheet } from "./ui";
import { TaskCheckbox } from "./TaskRow";
import { WorkFolderLink } from "./WorkFolderLink";
import { TaskSheet } from "./TaskSheet";

/** The selected task is a window-centred card, never a third workspace column. */
export function TaskDetailOverlay({ hidden, editingTask, onFinishEdit }: { hidden: boolean; editingTask?: TaskV2; onFinishEdit: () => void }) {
  const app = useApp();
  const task = app.data.tasks.find(t => t.id === app.selectedTaskId && !t.deletedAt);
  return task ? <DetailCard key={task.id} task={task} hidden={hidden} editingTask={editingTask} onFinishEdit={onFinishEdit} /> : null;
}

function ScrollRegion({ label, children }: { label: string; children: ReactNode }) {
  const [scrolling, setScrolling] = useState(false);
  const timer = useRef<ReturnType<typeof setTimeout>>();
  useEffect(() => () => clearTimeout(timer.current), []);
  return <div className={`v2-detail-scroll${scrolling ? " is-scrolling" : ""}`} tabIndex={0} aria-label={label}
    onScroll={() => { setScrolling(true); clearTimeout(timer.current); timer.current = setTimeout(() => setScrolling(false), 2000); }}>{children}</div>;
}

function DetailCard({ task, hidden, editingTask, onFinishEdit }: { task: TaskV2; hidden: boolean; editingTask?: TaskV2; onFinishEdit: () => void }) {
  const app = useApp();
  const card = useRef<HTMLDivElement>(null);
  const source = useRef<HTMLElement | null>(null);
  const [menu, setMenu] = useState<{ x: number; y: number } | null>(null);
  const [confirm, setConfirm] = useState<"delete" | null>(null);
  const [folderOpen, setFolderOpen] = useState(false);
  const [stepMenu, setStepMenu] = useState<{step:TaskV2;x:number;y:number}|null>(null);
  const [closing, setClosing] = useState(false);
  const closingRef = useRef(false);
  const closeTimer = useRef<ReturnType<typeof setTimeout>>();
  useEffect(() => () => clearTimeout(closeTimer.current), []);
  const [stepDelete, setStepDelete] = useState<TaskV2 | null>(null);
  const [stepAdding, setStepAdding] = useState(false);
  const [stepDraft, setStepDraft] = useState("");
  const [note, setNote] = useState(task.note);
  const [noteEditing, setNoteEditing] = useState(false);
  const noteElement = useRef<HTMLTextAreaElement>(null);
  const savePromise = useRef<Promise<boolean> | null>(null);
  const [saving, setSaving] = useState(false);
  const noteRef = useRef(note); noteRef.current = note;
  const taskRef = useRef(task); taskRef.current = task;
  const appRef = useRef(app); appRef.current = app;
  const previousNote = useRef(task.note);
  useEffect(() => { if (noteRef.current === previousNote.current) setNote(task.note); previousNote.current = task.note; }, [task.note]);
  const dirty = note !== task.note;
  const steps = app.stepsOf(task.id);
  const done = steps.filter(t => t.status === "已完成").length;
  const space = app.spaceById(task.spaceId);
  const branch = app.branchById(task.spaceModuleId);
  const nested = hidden || !!confirm || folderOpen || !!stepDelete;
  const saveNote = (): Promise<boolean> => {
    if (savePromise.current) return savePromise.current;
    if (noteRef.current === taskRef.current.note) { setNoteEditing(false); return Promise.resolve(true); }
    setSaving(true);
    savePromise.current = appRef.current.updateTask({ ...taskRef.current, note: noteRef.current }).then(saved => {
      if (saved) setNoteEditing(false);
      return saved;
    }).finally(() => { setSaving(false); savePromise.current = null; });
    return savePromise.current;
  };
  useLayoutEffect(() => {
    const element = noteElement.current;
    const region = element?.parentElement;
    if (!element || !region) return;
    const fit = () => {
      const scrollTop = region.scrollTop;
      element.style.height = "0px";
      element.style.height = `${Math.max(150, element.scrollHeight)}px`;
      region.scrollTop = scrollTop;
    };
    fit();
    const observer = new ResizeObserver(fit);
    observer.observe(region);
    return () => observer.disconnect();
  }, [note, !!editingTask]);
  const close = async () => {
    if (closingRef.current) return;
    if (!(await saveNote())) return;
    closingRef.current = true;
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) appRef.current.selectTask(null);
    else { setClosing(true); closeTimer.current = setTimeout(() => appRef.current.selectTask(null), 180); }
  };
  const closeRef = useRef(close); closeRef.current = close;
  const finishEditRef = useRef(onFinishEdit); finishEditRef.current = onFinishEdit;

  useEffect(() => {
    const origin = document.querySelector<HTMLElement>(`[data-task-id="${task.id}"]`);
    source.current = origin ?? (document.activeElement instanceof HTMLElement ? document.activeElement : null);
    if (origin && card.current) {
      const from = origin.getBoundingClientRect();
      card.current.style.setProperty("--flip-x", `${from.x + from.width / 2 - innerWidth / 2}px`);
      card.current.style.setProperty("--flip-y", `${from.y + from.height / 2 - innerHeight / 2}px`);
    }
    return () => { queueMicrotask(() => {
      if (document.querySelector(".v2-detail-card")) return;
      if (source.current?.isConnected) source.current.focus();
      else document.querySelector<HTMLElement>('.v2-search input')?.focus();
    }); };
  }, [task.id]);

  useEffect(() => {
    if (nested) return;
    if (editingTask) card.current?.querySelector<HTMLInputElement>("input")?.focus({ preventScroll: true });
    else card.current?.focus({ preventScroll: true });
    const workspace = document.querySelector<HTMLElement>('.v2-workspace');
    const sidebar = document.querySelector<HTMLElement>('.v2-sidebar');
    workspace?.setAttribute("inert", ""); sidebar?.setAttribute("inert", "");
    const onKey = (event: KeyboardEvent) => {
      const dialogs = document.querySelectorAll('[role="dialog"]');
      if (event.defaultPrevented || dialogs[dialogs.length - 1] !== card.current) return;
      if (event.key === "Escape") { event.preventDefault(); if (menu) setMenu(null); else if (editingTask) finishEditRef.current(); else void closeRef.current(); }
      if (event.key === "Tab") {
        const nodes = card.current?.querySelectorAll<HTMLElement>('button:not(:disabled), input:not(:disabled), textarea:not(:disabled), [tabindex="0"]');
        if (!nodes?.length) return;
        const first = nodes[0], last = nodes[nodes.length - 1];
        if (event.shiftKey && (document.activeElement === first || document.activeElement === card.current)) { event.preventDefault(); last.focus(); }
        else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
      }
    };
    window.addEventListener("keydown", onKey);
    return () => { window.removeEventListener("keydown", onKey); workspace?.removeAttribute("inert"); sidebar?.removeAttribute("inert"); };
  }, [nested, menu, editingTask?.id]);

  const complete = async () => {
    if (!(await saveNote())) return;
    await appRef.current.toggleTaskDone(taskRef.current);
    setConfirm(null);
  };
  return <>
    <div className={`v2-detail-backdrop${closing ? " is-closing" : ""}`} style={hidden ? { visibility: "hidden" } : undefined}
      onMouseDown={event => { if (event.target === event.currentTarget && !nested && !editingTask) void close(); }}>
      <div ref={card} className={`v2-detail-card${editingTask ? " is-editing" : ""}`} role="dialog" aria-modal={!nested} aria-label={editingTask ? "编辑任务" : "任务详情"} tabIndex={-1}>
        {editingTask ? <TaskSheet key={editingTask.id} task={editingTask} embedded onClose={onFinishEdit} /> : <div className="v2-detail-reading">
        <header className="v2-detail-head">
          <h2 title={task.title}>{task.title}</h2>
          <span className="v2-status-chip" style={{ color: statusColor(task.status) }}>{task.status}{task.status !== "已完成" ? app.followsProgress(task.id) ? " · 自动" : " · 手动" : ""}</span>
          <button data-save-note-action className="v2-btn v2-btn-secondary v2-complete-task" onClick={() => void complete()} disabled={saving}>{task.status === "已完成" ? "重新打开" : "标记完成"}</button>
        </header>
        <div className="v2-detail-meta">
          <span><Folder size={14} />{space ? `${space.name}${branch ? ` / ${branch.name}` : ""}` : "暂不分类"}</span>
          <span><CalendarDays size={14} />{monthDay(task.end)} 截止</span>
          <span style={{ color: priorityColor(task.priority) }}><Flag size={14} />{task.priority}优先级</span>
          {task.owner ? <span>{task.owner}</span> : null}
        </div>
        <div className="v2-detail-columns">
          <section className="v2-detail-column">
            <h3>子任务 <small>{done} / {steps.length}</small></h3>
            <ScrollRegion label="子任务列表">
              {steps.map(step => <div className="v2-detail-step" key={step.id} draggable
                onDragStart={event => event.dataTransfer.setData("application/seqra-step", step.id)}
                onDragOver={event => { if (event.dataTransfer.types.includes("application/seqra-step")) event.preventDefault(); }}
                onDrop={event => { event.preventDefault(); const sourceId = event.dataTransfer.getData("application/seqra-step"); if (sourceId) void app.reorderSteps(task.id, sourceId, step.id); }}
                onContextMenu={event => { event.preventDefault(); setStepMenu({step,x:event.clientX,y:event.clientY}); }}>
                <TaskCheckbox task={step} size={19} onToggle={() => void app.toggleStepDone(step)} />
                <button className={`v2-step-title${step.status === "已完成" ? " done" : ""}`} onClick={() => window.dispatchEvent(new CustomEvent("seqra:edit-task", { detail: step.id }))}>{step.title}</button>
              </div>)}
              <input className="v2-step-draft" aria-label="添加子任务" placeholder="＋ 添加子任务" value={stepDraft}
                onChange={event => setStepDraft(event.target.value)} onKeyDown={event => { if (event.key === "Enter" && !event.nativeEvent.isComposing && stepDraft.trim() && !stepAdding) { setStepAdding(true); void app.addStep(task, stepDraft).then(saved => { if (saved) setStepDraft(""); }).finally(() => setStepAdding(false)); } }} />
            </ScrollRegion>
          </section>
          <section className="v2-detail-column">
            <h3>备注 <small>{saving ? "保存中…" : dirty ? "未保存" : ""}</small></h3>
            <ScrollRegion label="任务备注">
              <textarea ref={noteElement} aria-label="任务备注" title="双击修改备注，或按 Enter 开始编辑" className="v2-inline-note" value={note} placeholder="双击添加备注…"
                readOnly={!noteEditing || saving} onDoubleClick={() => { if (!saving) setNoteEditing(true); }}
                onBlur={event => {
                  // These actions await the save themselves; blurring must not disable
                  // the clicked button before its click event arrives.
                  if (event.relatedTarget instanceof Element && event.relatedTarget.closest("[data-save-note-action]")) return;
                  if (noteEditing) void saveNote();
                }}
                onChange={event => setNote(event.target.value)}
                onKeyDown={event => {
                  if (event.nativeEvent.isComposing) return;
                  if ((event.ctrlKey || event.metaKey) && event.key === "Enter") { event.preventDefault(); void saveNote(); }
                  else if (!noteEditing && (event.key === "Enter" || event.key === "F2")) { event.preventDefault(); setNoteEditing(true); }
                  else if (noteEditing && event.key === "Escape") { event.preventDefault(); event.stopPropagation(); setNote(task.note); setNoteEditing(false); }
                }} />
            </ScrollRegion>
          </section>
        </div>
        <footer className="v2-detail-footer">
          <button data-save-note-action className="v2-btn" onClick={async () => { if (await saveNote()) window.dispatchEvent(new CustomEvent("seqra:edit-task", { detail: task.id })); }}><Pencil size={14} />编辑任务</button>
          <button className="v2-icon-btn" aria-label="工作文件夹" title="工作文件夹" onClick={() => setFolderOpen(true)}><Folder size={15} /></button>
          <button className="v2-icon-btn" aria-label="任务更多操作" onClick={event => { const r = event.currentTarget.getBoundingClientRect(); setMenu({ x: r.x, y: r.y + r.height }); }}><MoreHorizontal size={17} /></button>
          {dirty ? <button data-save-note-action className="v2-btn" onClick={() => void saveNote()} disabled={saving}>保存备注</button> : null}
          <button data-save-note-action className="v2-btn v2-btn-primary v2-finish-editing" onClick={() => void close()} disabled={saving}>完成编辑</button>
        </footer>
        </div>}
      </div>
    </div>
    {menu ? <ContextMenu {...menu} onClose={() => setMenu(null)} items={[
      { label: app.isFocus(task.id) ? "取消今日重点" : "设为今日重点", onSelect: () => app.toggleFocus(task.id) },
      { label: app.followsProgress(task.id) ? "关闭跟随子任务进度" : "跟随子任务进度", onSelect: () => void app.setFollowsProgress(task.id, !app.followsProgress(task.id)) },
      { label: "移到回收站", danger: true, onSelect: () => setConfirm("delete") },
    ]} /> : null}
    {confirm ? <ConfirmDialog title="移到回收站" message={`「${task.title}」将保留15天，可在回收站恢复。`}
      confirmLabel="移入回收站" danger onCancel={() => setConfirm(null)}
      onConfirm={() => { void app.softDeleteTask(task); setConfirm(null); }} /> : null}
    {stepMenu ? <ContextMenu x={stepMenu.x} y={stepMenu.y} onClose={() => setStepMenu(null)} items={[
      {label:"编辑子任务",onSelect:() => window.dispatchEvent(new CustomEvent("seqra:edit-task",{detail:stepMenu.step.id}))},
      ...(stepMenu.step.status === "待开始" || stepMenu.step.status === "规划中" ? [{label:"开始子任务",onSelect:() => {void app.updateTask({...stepMenu.step,status:"推进中"});}}] : []),
      {label:stepMenu.step.status === "已完成" ? "重新打开子任务" : "完成子任务",onSelect:() => {void app.toggleStepDone(stepMenu.step);}},
      {label:"删除子任务",danger:true,onSelect:() => setStepDelete(stepMenu.step)},
    ]} /> : null}
    {stepDelete ? <ConfirmDialog title="删除子任务" message={`确认删除「${stepDelete.title}」？`} confirmLabel="删除" danger onCancel={() => setStepDelete(null)} onConfirm={() => { void app.deleteStep(stepDelete); setStepDelete(null); }} /> : null}
    {folderOpen ? <Sheet title="工作文件夹" onClose={() => setFolderOpen(false)} width={440}><WorkFolderLink taskId={task.id} /></Sheet> : null}
  </>;
}
