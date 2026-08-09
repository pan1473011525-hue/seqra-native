import { useMemo, useState } from "react";
import { Circle, CheckCircle2 } from "lucide-react";
import { useApp } from "./store";
import { addDays, todayStr } from "./dates";
import { priorityColor, spacePalette } from "./theme";
import { spaceIcons } from "./spaceIcons";
import { PrimaryButton, SecondaryButton, Sheet } from "./ui";

function ColorPicker(props: { value?: string | null; onChange: (color: string | null) => void }) {
  return (
    <div className="v2-space-color-row">
      <button type="button" title="不设置"
        className={`v2-space-color-swatch${!props.value ? " selected" : ""}`}
        style={{ background: "transparent", borderColor: "var(--divider)" }}
        onClick={() => props.onChange(null)}>
        <span className="v2-space-color-swatch-none">—</span>
      </button>
      {spacePalette.map(color => (
        <button key={color} type="button" title={color}
          className={`v2-space-color-swatch${props.value === color ? " selected" : ""}`}
          style={{ background: color }}
          onClick={() => props.onChange(color)} />
      ))}
    </div>
  );
}

function IconPicker(props: { value: string; onChange: (icon: string) => void }) {
  return (
    <div className="v2-space-icon-grid">
      {spaceIcons.map(entry => (
        <button key={entry.id} type="button" title={entry.label}
          className={`v2-space-icon-option${props.value === entry.id ? " selected" : ""}`}
          onClick={() => props.onChange(entry.id)}>
          <entry.icon size={15} />
        </button>
      ))}
    </div>
  );
}

export function SpaceCreateSheet(props: { onClose: () => void; onCreated?: (spaceId: string) => void }) {
  const app = useApp();
  const [name, setName] = useState("");
  const [description, setDescription] = useState("");
  const [color, setColor] = useState<string | null>(null);
  const [icon, setIcon] = useState("folder");
  const submit = async () => {
    const space = await app.createSpace(name, description.trim(), color ?? undefined, icon);
    if (space) { props.onCreated?.(space.id); props.onClose(); }
  };
  return (
    <Sheet title="新建空间" onClose={props.onClose} width={420}
      footer={<>
        <SecondaryButton onClick={props.onClose} height={34}>取消</SecondaryButton>
        <PrimaryButton onClick={() => void submit()} disabled={!name.trim()} height={34}>创建空间</PrimaryButton>
      </>}>
      <div className="v2-form">
        <label className="v2-sheet-field"><span className="v2-sheet-field-label">名称</span>
          <input className="v2-input" autoFocus value={name} placeholder="空间名称" onChange={event => setName(event.target.value)} /></label>
        <label className="v2-sheet-field"><span className="v2-sheet-field-label">描述</span>
          <textarea className="v2-input v2-textarea" value={description} placeholder="空间描述（可选）" onChange={event => setDescription(event.target.value)} /></label>
        <label className="v2-sheet-field"><span className="v2-sheet-field-label">颜色</span>
          <ColorPicker value={color} onChange={setColor} /></label>
        <label className="v2-sheet-field"><span className="v2-sheet-field-label">图标</span>
          <IconPicker value={icon} onChange={setIcon} /></label>
      </div>
    </Sheet>
  );
}

export function SpaceEditSheet(props: { spaceId: string; onClose: () => void }) {
  const app = useApp();
  const space = app.spaceById(props.spaceId);
  const [name, setName] = useState(space?.name ?? "");
  const [description, setDescription] = useState(space?.description ?? "");
  const [color, setColor] = useState<string | null>(space?.color ?? null);
  const [icon, setIcon] = useState(space?.icon ?? "folder");
  if (!space) return null;
  const submit = async () => {
    const trimmed = name.trim();
    if (!trimmed) return;
    await app.renameSpace(space, trimmed);
    if (description !== (space.description ?? "")) await app.updateSpaceDescription(space.id, description);
    if (color !== space.color || icon !== space.icon) await app.updateSpaceAppearance(space.id, { color, icon });
    props.onClose();
  };
  return (
    <Sheet title="编辑空间" onClose={props.onClose} width={420}
      footer={<>
        <SecondaryButton onClick={props.onClose} height={34}>取消</SecondaryButton>
        <PrimaryButton onClick={() => void submit()} disabled={!name.trim()} height={34}>保存修改</PrimaryButton>
      </>}>
      <div className="v2-form">
        <label className="v2-sheet-field"><span className="v2-sheet-field-label">名称</span>
          <input className="v2-input" autoFocus value={name} onChange={event => setName(event.target.value)} /></label>
        <label className="v2-sheet-field"><span className="v2-sheet-field-label">描述</span>
          <textarea className="v2-input v2-textarea" value={description} placeholder="暂无描述" onChange={event => setDescription(event.target.value)} /></label>
        <label className="v2-sheet-field"><span className="v2-sheet-field-label">颜色</span>
          <ColorPicker value={color} onChange={setColor} /></label>
        <label className="v2-sheet-field"><span className="v2-sheet-field-label">图标</span>
          <IconPicker value={icon} onChange={setIcon} /></label>
      </div>
    </Sheet>
  );
}

export function BranchAddTaskSheet(props: { spaceId: string; branchId: string; onClose: () => void; onCreateNew: () => void }) {
  const app = useApp();
  const [mode, setMode] = useState<"pick" | "create">("pick");
  const [picked, setPicked] = useState<Set<string>>(new Set());
  const [title, setTitle] = useState("");
  const [note, setNote] = useState("");

  const candidates = useMemo(() => app.executionTasks
    .filter(task => !task.spaceModuleId && task.status !== "已完成")
    .sort((a, b) => b.updatedAt.localeCompare(a.updatedAt)), [app.executionTasks]);

  const toggle = (id: string) => setPicked(current => {
    const next = new Set(current);
    if (next.has(id)) next.delete(id); else next.add(id);
    return next;
  });

  const submit = async () => {
    if (mode === "pick") {
      if (picked.size === 0) return;
      await app.assignTasksToBranch([...picked], props.spaceId, props.branchId);
      app.showToast(`已挂入 ${picked.size} 个任务`);
    } else {
      if (!title.trim()) return;
      await app.createTask({ title, note, status: "待开始", priority: "中", owner: app.defaultOwner, start: todayStr(), end: addDays(todayStr(), 3), spaceId: props.spaceId, spaceModuleId: props.branchId });
    }
    props.onClose();
  };

  return (
    <Sheet title="添加任务" onClose={props.onClose} width={520}
      footer={<>
        <SecondaryButton onClick={props.onClose} height={34}>取消</SecondaryButton>
        <PrimaryButton onClick={() => void submit()} disabled={mode === "pick" ? picked.size === 0 : !title.trim()} height={34}>{mode === "pick" ? `挂入分支（${picked.size}）` : "创建任务"}</PrimaryButton>
      </>}>
      <div className="v2-segmented v2-branch-tabs">
        <button type="button" className={mode === "pick" ? "selected" : ""} onClick={() => setMode("pick")}>选择未分类任务</button>
        <button type="button" className={mode === "create" ? "selected" : ""} onClick={() => setMode("create")}>新建任务</button>
      </div>
      {mode === "pick" ? (
        <div className="v2-pick-list">
          {candidates.length === 0 ? <div className="v2-pick-empty">没有可选择的未分类任务</div> : candidates.map(task => (
            <button key={task.id} type="button" className={`v2-pick-row${picked.has(task.id) ? " selected" : ""}`} onClick={() => toggle(task.id)}>
              {picked.has(task.id) ? <CheckCircle2 size={17} className="v2-pick-check on" /> : <Circle size={17} className="v2-pick-check" />}
              <span className="v2-pick-title">{task.title}</span>
              <span className="v2-pick-priority" style={{ color: priorityColor(task.priority) }}>● {task.priority}</span>
            </button>
          ))}
        </div>
      ) : (
        <div className="v2-form">
          <label className="v2-sheet-field"><span className="v2-sheet-field-label">标题</span>
            <input className="v2-input" autoFocus value={title} placeholder="任务标题" onChange={event => setTitle(event.target.value)} /></label>
          <label className="v2-sheet-field"><span className="v2-sheet-field-label">备注</span>
            <textarea className="v2-input v2-textarea" value={note} placeholder="补充说明（可选）" onChange={event => setNote(event.target.value)} /></label>
        </div>
      )}
    </Sheet>
  );
}
