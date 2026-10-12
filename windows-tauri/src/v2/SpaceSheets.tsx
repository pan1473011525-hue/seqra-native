import { useMemo, useRef, useState } from "react";
import { Circle, CheckCircle2 } from "lucide-react";
import { useApp } from "./store";
import { todayStr } from "./dates";
import { priorityColor, spacePalette } from "./theme";
import { spaceIcons } from "./spaceIcons";
import { PrimaryButton, SecondaryButton, Sheet } from "./ui";

// The ref closes the same-frame double-click window before React paints disabled.
// A failed write leaves the sheet, text and selection intact for a retry.
function useSheetSave(onClose: () => void) {
  const app = useApp();
  const busy = useRef(false);
  const [saving, setSaving] = useState(false);
  const close = () => { if (!busy.current) onClose(); };
  const save = async (write: () => Promise<boolean>) => {
    if (busy.current) return;
    busy.current = true;
    setSaving(true);
    try {
      if (await write()) onClose();
    } catch (error) {
      app.showToast(`保存失败：${String(error)}`, "error");
    } finally {
      busy.current = false;
      setSaving(false);
    }
  };
  return { saving, save, close };
}
const fieldsetStyle = { border: 0, padding: 0, margin: 0, minWidth: 0 };

function ColorPicker(props: { value?: string | null; onChange: (color: string | null) => void }) {
  return (
    <div className="v2-space-color-row">
      <button type="button" title="不设置" aria-pressed={!props.value}
        className={`v2-space-color-swatch${!props.value ? " selected" : ""}`}
        style={{ background: "transparent", borderColor: "var(--divider)" }}
        onClick={() => props.onChange(null)}>
        <span className="v2-space-color-swatch-none">—</span>
      </button>
      {spacePalette.map(color => (
        <button key={color} type="button" title={color} aria-pressed={props.value === color}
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
        <button key={entry.id} type="button" title={entry.label} aria-pressed={props.value === entry.id}
          className={`v2-space-icon-option${props.value === entry.id ? " selected" : ""}`}
          onClick={() => props.onChange(entry.id)}>
          <entry.icon size={15} />
        </button>
      ))}
    </div>
  );
}

export function SpaceNameSheet(props: { title: string; initialValue?: string; placeholder?: string; confirmLabel: string; onSave: (name: string) => Promise<boolean>; onClose: () => void }) {
  const [name, setName] = useState(props.initialValue ?? "");
  const { saving, save, close } = useSheetSave(props.onClose);
  const submit = () => { if (name.trim()) void save(() => props.onSave(name.trim())); };
  return <Sheet title={props.title} onClose={close} width={420} footer={<>
    <SecondaryButton onClick={close} disabled={saving} height={34}>取消</SecondaryButton>
    <PrimaryButton onClick={submit} disabled={saving || !name.trim()} height={34}>{saving ? "保存中…" : props.confirmLabel}</PrimaryButton>
  </>}>
    <label className="v2-sheet-field"><span className="v2-sheet-field-label">名称</span>
      <input className="v2-input" autoFocus disabled={saving} value={name} placeholder={props.placeholder}
        onChange={event => setName(event.target.value)} onKeyDown={event => { if (event.key === "Enter" && !event.nativeEvent.isComposing) { event.preventDefault(); submit(); } }} /></label>
  </Sheet>;
}

export function SpaceCreateSheet(props: { onClose: () => void; onCreated?: (spaceId: string) => void }) {
  const app = useApp();
  const [name, setName] = useState("");
  const [description, setDescription] = useState("");
  const [color, setColor] = useState<string | null>(null);
  const [icon, setIcon] = useState("folder");
  const { saving, save, close } = useSheetSave(props.onClose);
  const submit = () => {
    if (!name.trim()) return;
    void save(async () => {
      const space = await app.createSpace(name, description.trim(), color ?? undefined, icon);
      if (!space) return false;
      props.onCreated?.(space.id);
      return true;
    });
  };
  return (
    <Sheet title="新建空间" onClose={close} width={420}
      footer={<>
        <SecondaryButton onClick={close} disabled={saving} height={34}>取消</SecondaryButton>
        <PrimaryButton onClick={submit} disabled={saving || !name.trim()} height={34}>{saving ? "创建中…" : "创建空间"}</PrimaryButton>
      </>}>
      <fieldset className="v2-form" disabled={saving} style={fieldsetStyle}>
        <label className="v2-sheet-field"><span className="v2-sheet-field-label">名称</span>
          <input className="v2-input" autoFocus value={name} placeholder="空间名称" onChange={event => setName(event.target.value)} /></label>
        <label className="v2-sheet-field"><span className="v2-sheet-field-label">描述</span>
          <textarea className="v2-input v2-textarea" value={description} placeholder="空间描述（可选）" onChange={event => setDescription(event.target.value)} /></label>
        <label className="v2-sheet-field"><span className="v2-sheet-field-label">颜色</span>
          <ColorPicker value={color} onChange={setColor} /></label>
        <label className="v2-sheet-field"><span className="v2-sheet-field-label">图标</span>
          <IconPicker value={icon} onChange={setIcon} /></label>
      </fieldset>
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
  const { saving, save, close } = useSheetSave(props.onClose);
  if (!space) return null;
  const submit = () => {
    if (name.trim()) void save(() => app.updateSpace(space.id, { name: name.trim(), description, color, icon }));
  };
  return (
    <Sheet title="编辑空间" onClose={close} width={420}
      footer={<>
        <SecondaryButton onClick={close} disabled={saving} height={34}>取消</SecondaryButton>
        <PrimaryButton onClick={submit} disabled={saving || !name.trim()} height={34}>{saving ? "保存中…" : "保存修改"}</PrimaryButton>
      </>}>
      <fieldset className="v2-form" disabled={saving} style={fieldsetStyle}>
        <label className="v2-sheet-field"><span className="v2-sheet-field-label">名称</span>
          <input className="v2-input" autoFocus value={name} onChange={event => setName(event.target.value)} /></label>
        <label className="v2-sheet-field"><span className="v2-sheet-field-label">描述</span>
          <textarea className="v2-input v2-textarea" value={description} placeholder="暂无描述" onChange={event => setDescription(event.target.value)} /></label>
        <label className="v2-sheet-field"><span className="v2-sheet-field-label">颜色</span>
          <ColorPicker value={color} onChange={setColor} /></label>
        <label className="v2-sheet-field"><span className="v2-sheet-field-label">图标</span>
          <IconPicker value={icon} onChange={setIcon} /></label>
      </fieldset>
    </Sheet>
  );
}

export function BranchAddTaskSheet(props: { spaceId: string; branchId: string; onClose: () => void; onCreateNew: () => void }) {
  const app = useApp();
  const [mode, setMode] = useState<"pick" | "create">("pick");
  const [picked, setPicked] = useState<Set<string>>(new Set());
  const [title, setTitle] = useState("");
  const [note, setNote] = useState("");
  const { saving, save, close } = useSheetSave(props.onClose);

  const candidates = useMemo(() => app.executionTasks
    .filter(task => !task.spaceId)
    .sort((a, b) => a.order - b.order), [app.executionTasks]);

  const toggle = (id: string) => setPicked(current => {
    const next = new Set(current);
    if (next.has(id)) next.delete(id); else next.add(id);
    return next;
  });

  const submit = () => {
    if (mode === "pick" ? picked.size === 0 : !title.trim()) return;
    void save(async () => {
      if (mode === "pick") {
        const ids = [...picked].filter(id => candidates.some(task => task.id === id));
        if (ids.length === 0) return false;
        if (!await app.assignTasksToBranch(ids, props.spaceId, props.branchId)) return false;
        app.showToast(`已挂入 ${ids.length} 个任务`);
        return true;
      }
      return app.createTask({ title, note, status: "待开始", priority: "中", owner: app.defaultOwner, start: todayStr(), end: todayStr(), spaceId: props.spaceId, spaceModuleId: props.branchId });
    });
  };

  return (
    <Sheet title="添加任务" onClose={close} width={520}
      footer={<>
        <SecondaryButton onClick={close} disabled={saving} height={34}>取消</SecondaryButton>
        <PrimaryButton onClick={submit} disabled={saving || (mode === "pick" ? picked.size === 0 : !title.trim())} height={34}>{saving ? "保存中…" : mode === "pick" ? `挂入分支（${picked.size}）` : "创建任务"}</PrimaryButton>
      </>}>
      <fieldset disabled={saving} style={fieldsetStyle}>
        <div className="v2-segmented v2-branch-tabs">
          <button type="button" className={mode === "pick" ? "selected" : ""} onClick={() => setMode("pick")}>选择未分类任务</button>
          <button type="button" className={mode === "create" ? "selected" : ""} onClick={() => setMode("create")}>新建任务</button>
        </div>
        {mode === "pick" ? (
          <div className="v2-pick-list">
            {candidates.length === 0 ? <div className="v2-pick-empty">没有可选择的未分类任务</div> : candidates.map(task => (
              <button key={task.id} type="button" aria-pressed={picked.has(task.id)} className={`v2-pick-row${picked.has(task.id) ? " selected" : ""}`} onClick={() => toggle(task.id)}>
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
      </fieldset>
    </Sheet>
  );
}
