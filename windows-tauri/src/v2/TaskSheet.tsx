import { useEffect, useMemo, useRef, useState } from "react";
import type { TaskV2 } from "../domain/plannerV2";
import type { NoteColor, TaskPriority, TaskStatus } from "../types";
import { useApp, type TaskDraft } from "./store";
import { noteColors, priorityColor, spaceColor, statusColor } from "./theme";
import { addDays, todayStr } from "./dates";
import { MenuField, DateField, SheetField } from "./fields";
import { PrimaryButton, SecondaryButton, Sheet } from "./ui";

const statuses: TaskStatus[] = ["待开始", "规划中", "推进中", "已完成"];
const priorities: TaskPriority[] = ["高", "中", "低"];

export function TaskSheet(props: { task?: TaskV2; embedded?: boolean; defaultSpaceId?: string | null; defaultBranchId?: string | null; defaultStart?: string; onClose: () => void }) {
  const app = useApp();
  const editing = props.task;
  const [saving, setSaving] = useState(false);
  const savingRef = useRef(false);
  const [title, setTitle] = useState(editing?.title ?? "");
  const [note, setNote] = useState(editing?.note ?? "");
  const [spaceId, setSpaceId] = useState<string | null>(editing?.spaceId ?? props.defaultSpaceId ?? null);
  const [branchId, setBranchId] = useState<string | null>(editing?.spaceModuleId ?? props.defaultBranchId ?? null);
  const [status, setStatus] = useState<TaskStatus>(editing?.status ?? "待开始");
  const [priority, setPriority] = useState<TaskPriority>(editing?.priority ?? "中");
  const [owner, setOwner] = useState(editing?.owner ?? app.defaultOwner);
  const [noteColor, setNoteColor] = useState<NoteColor>(editing?.noteColor ?? "paper");
  const [start, setStart] = useState(editing?.start ?? props.defaultStart ?? todayStr());
  const [end, setEnd] = useState(editing?.end ?? addDays(props.defaultStart ?? todayStr(), 3));

  const spaces = app.data.spaces.filter(s => !s.deletedAt);
  const branches = useMemo(() => app.branchesOf(spaceId ?? ""), [app, spaceId]);

  const spaceOptions = [
    { value: null, label: "暂不关联" },
    ...spaces.map(space => ({ value: space.id as string | null, label: space.name, color: space.color || spaceColor(app.spaceIndex(space.id)) })),
  ];
  const branchOptions = [
    { value: null, label: "暂不分配" },
    ...branches.map(branch => ({ value: branch.id as string | null, label: branch.name, prefix: "⑂" })),
  ];
  const statusOptions = statuses.map(value => ({ value: value as string | null, label: value, color: statusColor(value) }));
  const priorityOptions = priorities.map(value => ({ value: value as string | null, label: value, color: priorityColor(value) }));

  const submit = async () => {
    const trimmed = title.trim();
    if (!trimmed || savingRef.current) return;
    savingRef.current = true; setSaving(true);
    let saved = false;
    const clampedEnd = end < start ? start : end;
    if (editing) {
      const live = app.data.tasks.find(task => task.id === editing.id && !task.deletedAt);
      if (live) saved = await app.updateTask({ ...live, title: trimmed, note, spaceId, spaceModuleId: branchId, status, priority, owner: owner.trim() || app.defaultOwner, start, end: clampedEnd, noteColor });
      if (saved) app.showToast("任务已保存");
    } else {
      const draft: TaskDraft = { title: trimmed, note, spaceId, spaceModuleId: branchId, status, priority, owner: owner.trim() || app.defaultOwner, start, end: clampedEnd, noteColor };
      saved = await app.createTask(draft);
    }
    savingRef.current = false; setSaving(false);
    if (saved) props.onClose();
  };
  const submitRef = useRef(submit);
  submitRef.current = submit;
  useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      if ((event.metaKey || event.ctrlKey) && event.key === "Enter") { event.preventDefault(); void submitRef.current(); }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, []);

  return (
    <Sheet embedded={props.embedded} title={editing?.parentTaskId ? "编辑子任务" : editing ? "编辑任务" : "新建任务"} onClose={props.onClose} width={560}
      footer={<>
        <SecondaryButton onClick={props.onClose} height={34}>取消</SecondaryButton>
        <PrimaryButton onClick={() => void submit()} disabled={!title.trim() || saving} height={34}>{saving ? "保存中…" : editing ? "保存修改" : "创建任务"}</PrimaryButton>
      </>}>
      <div className="v2-form">
        <SheetField label="标题">
          <input className="v2-input" autoFocus value={title} placeholder="任务标题" onChange={event => setTitle(event.target.value)} />
        </SheetField>
        <SheetField label="备注">
          <textarea className="v2-input v2-textarea" value={note} placeholder="补充说明（可选）" onChange={event => setNote(event.target.value)} />
        </SheetField>
        <div className="v2-form-row">
          <SheetField label="空间">
            <MenuField disabled={!!editing?.parentTaskId} options={spaceOptions} value={spaceId} placeholder="暂不关联"
              onChange={value => { setSpaceId(value); setBranchId(null); }}
              footerAction={{ label: "新建空间…", onCreate: name => { void app.createSpace(name, "").then(space => { if (space) setSpaceId(space.id); }); } }} />
          </SheetField>
          <SheetField label="分支">
            <MenuField options={branchOptions} value={branchId} placeholder={spaceId ? "暂不分配" : "先选择空间"} disabled={!spaceId || !!editing?.parentTaskId}
              onChange={setBranchId}
              footerAction={spaceId ? { label: "新建分支…", onCreate: name => { void app.createBranch(spaceId, name); } } : undefined} />
          </SheetField>
        </div>
        <div className="v2-form-row">
          <SheetField label="状态">
            <MenuField options={statusOptions} value={status} placeholder="待开始" onChange={value => setStatus((value as TaskStatus) ?? "待开始")} />
          </SheetField>
          <SheetField label="优先级">
            <MenuField options={priorityOptions} value={priority} placeholder="中" onChange={value => setPriority((value as TaskPriority) ?? "中")} />
          </SheetField>
        </div>
        <SheetField label="负责人">
          <input className="v2-input" value={owner} placeholder="我" onChange={event => setOwner(event.target.value)} />
        </SheetField>
        <SheetField label="卡片颜色">
          <div className="v2-note-color-row">
            {Object.entries(noteColors).map(([key, color]) => (
              <button key={key} type="button" title={color.label}
                className={`v2-note-color-swatch${noteColor === key ? " selected" : ""}`}
                style={{ background: color.soft, borderColor: noteColor === key ? color.strong : "var(--divider)" }}
                onClick={() => setNoteColor(key as NoteColor)}>
                <span className="v2-note-color-dot" style={{ background: color.strong }} />
              </button>
            ))}
          </div>
        </SheetField>
        <div className="v2-form-row">
          <SheetField label="开始日期">
            <DateField value={start} onChange={value => { setStart(value); if (end < value) setEnd(value); }} />
          </SheetField>
          <SheetField label="截止日期">
            <DateField value={end} min={start} onChange={setEnd} />
          </SheetField>
        </div>
      </div>
    </Sheet>
  );
}
