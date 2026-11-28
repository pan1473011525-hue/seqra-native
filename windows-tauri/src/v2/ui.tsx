import { useEffect, useRef, useState } from "react";
import type { ReactNode } from "react";
import { X } from "lucide-react";

export function PrimaryButton(props: { children: ReactNode; onClick?: () => void; disabled?: boolean; type?: "button" | "submit"; height?: number }) {
  return <button type={props.type ?? "button"} className="v2-btn v2-btn-primary" style={props.height ? { height: props.height } : undefined} disabled={props.disabled} onClick={props.onClick}>{props.children}</button>;
}
export function SecondaryButton(props: { children: ReactNode; onClick?: () => void; disabled?: boolean; danger?: boolean; height?: number }) {
  return <button type="button" className={`v2-btn v2-btn-secondary${props.danger ? " v2-btn-danger-outline" : ""}`} style={props.height ? { height: props.height } : undefined} disabled={props.disabled} onClick={props.onClick}>{props.children}</button>;
}

export function TagChip(props: { label: string; color?: string }) {
  const color = props.color ?? "var(--text-secondary)";
  return <span className="v2-chip" style={{ color, background: `color-mix(in srgb, ${color} 14%, transparent)` }}>{props.label}</span>;
}

export function ProgressBar(props: { value: number; tint?: string; height?: number }) {
  const pct = Math.max(0, Math.min(100, props.value * 100));
  return (
    <div className="v2-progress" style={{ height: props.height ?? 5 }}>
      <div className="v2-progress-fill" style={{ width: `${pct}%`, background: props.tint ?? "var(--accent)" }} />
    </div>
  );
}

export function EmptyState(props: { icon: ReactNode; title: string; detail?: string; action?: ReactNode }) {
  return (
    <div className="v2-empty">
      <div className="v2-empty-icon">{props.icon}</div>
      <div className="v2-empty-title">{props.title}</div>
      {props.detail ? <div className="v2-empty-detail">{props.detail}</div> : null}
      {props.action ? <div className="v2-empty-action">{props.action}</div> : null}
    </div>
  );
}

export function Segmented<T extends string>(props: { options: { value: T; label: string }[]; value: T; onChange: (value: T) => void }) {
  return (
    <div className="v2-segmented" role="group">
      {props.options.map(option => (
        <button key={option.value} type="button" aria-pressed={option.value === props.value} className={option.value === props.value ? "selected" : ""} onClick={() => props.onChange(option.value)}>{option.label}</button>
      ))}
    </div>
  );
}

export function StatCard(props: { label: string; value: string; unit?: string; trend?: string; trendKind?: "up" | "down" | "plain" | "warn"; bars?: number[]; barColor?: string; onClick?: () => void }) {
  return (
    <div className={`v2-stat-card${props.onClick ? " clickable" : ""}`} role={props.onClick ? "button" : undefined} tabIndex={props.onClick ? 0 : undefined}
      onClick={props.onClick}
      onKeyDown={props.onClick ? event => { if (event.target === event.currentTarget && (event.key === "Enter" || event.key === " ")) { event.preventDefault(); props.onClick?.(); } } : undefined}>
      <div className="v2-stat-label">{props.label}</div>
      <div className="v2-stat-value">{props.value}{props.unit ? <span className="v2-stat-unit">{props.unit}</span> : null}</div>
      <div className="v2-stat-foot">
        {props.trend ? <span className={`v2-stat-trend ${props.trendKind ?? "plain"}`}>{props.trend}</span> : <span />}
        {props.bars && props.bars.length > 0 ? <MiniBars values={props.bars} color={props.barColor ?? "var(--accent)"} /> : null}
      </div>
    </div>
  );
}

function MiniBars(props: { values: number[]; color: string }) {
  const max = Math.max(...props.values, 0);
  if (max <= 0) return <div className="v2-minibars"><span className="v2-minibars-flat" /></div>;
  return (
    <div className="v2-minibars">
      {props.values.map((value, index) => (
        <span key={index} style={{ height: Math.max(2, (value / max) * 20), background: props.color }} />
      ))}
    </div>
  );
}

export interface MenuItem { label: string; danger?: boolean; onSelect: () => void; }

export function ContextMenu(props: { x: number; y: number; items: MenuItem[]; onClose: () => void }) {
  const ref = useRef<HTMLDivElement>(null);
  const originRef = useRef<HTMLElement | null>(null);
  const closeRef = useRef(props.onClose); closeRef.current = props.onClose;
  useEffect(() => { const menu = ref.current; if (!menu) return; const r = menu.getBoundingClientRect(); menu.style.left = `${Math.max(8, Math.min(props.x, innerWidth - r.width - 8))}px`; menu.style.top = `${Math.max(8, Math.min(props.y, innerHeight - r.height - 8))}px`; }, [props.x, props.y]);
  useEffect(() => {
    const source = originRef.current ?? document.activeElement as HTMLElement | null;
    originRef.current = source;
    const menu = ref.current;
    ref.current?.querySelector<HTMLButtonElement>('button')?.focus();
    const onDown = (event: MouseEvent) => { if (!ref.current?.contains(event.target as Node)) closeRef.current(); };
    const onKey = (event: KeyboardEvent) => {
      if (event.key === "Escape") { event.preventDefault(); event.stopImmediatePropagation(); closeRef.current(); return; }
      const items = Array.from(ref.current?.querySelectorAll<HTMLButtonElement>('button:not(:disabled)') ?? []);
      if (!items.length || !["ArrowDown", "ArrowUp", "Home", "End", "Tab"].includes(event.key)) return;
      event.preventDefault(); event.stopImmediatePropagation();
      const index = items.indexOf(document.activeElement as HTMLButtonElement);
      const next = event.key === "Home" ? 0 : event.key === "End" ? items.length - 1
        : (index + ((event.key === "ArrowUp" || (event.key === "Tab" && event.shiftKey)) ? -1 : 1) + items.length) % items.length;
      items[next].focus();
    };
    window.addEventListener("mousedown", onDown);
    window.addEventListener("keydown", onKey, true);
    return () => {
      window.removeEventListener("mousedown", onDown); window.removeEventListener("keydown", onKey, true);
      queueMicrotask(() => { if (menu?.isConnected) return; const dialogs = document.querySelectorAll('[role="dialog"]'); const top = dialogs[dialogs.length - 1]; if (source?.isConnected && (!top || top.contains(source))) source.focus(); });
    };
  }, []);
  return (
    <div ref={ref} className="v2-menu" style={{ left: props.x, top: props.y }} role="menu">
      {props.items.map((item, index) => (
        <button key={index} type="button" role="menuitem" className={item.danger ? "danger" : ""} onClick={() => { if (originRef.current?.isConnected) originRef.current.focus(); props.onClose(); item.onSelect(); }}>{item.label}</button>
      ))}
    </div>
  );
}

export function Sheet(props: { title: string; onClose: () => void; children: ReactNode; footer?: ReactNode; width?: number; embedded?: boolean }) {
  const sheetRef = useRef<HTMLDivElement>(null);
  const originRef = useRef<HTMLElement | null>(null);
  const closeRef = useRef(props.onClose); closeRef.current = props.onClose;
  useEffect(() => {
    if (props.embedded) return;
    const source = originRef.current ?? document.activeElement as HTMLElement | null;
    originRef.current = source;
    const sheet = sheetRef.current;
    if (!sheetRef.current?.contains(source)) sheetRef.current?.focus();
    return () => { queueMicrotask(() => { if (sheet?.isConnected) return; if (source?.isConnected) source.focus(); }); };
  }, []);
  useEffect(() => {
    if (props.embedded) return;
    const onKey = (event: KeyboardEvent) => {
      const dialogs = document.querySelectorAll('[role="dialog"]');
      if (dialogs[dialogs.length - 1] !== sheetRef.current || event.defaultPrevented) return;
      if (event.key === "Escape") { event.preventDefault(); closeRef.current(); return; }
      if (event.key !== "Tab") return;
      const focusable = sheetRef.current?.querySelectorAll<HTMLElement>('button:not([disabled]), input:not([disabled]), textarea:not([disabled]), select:not([disabled]), [tabindex]:not([tabindex="-1"])');
      if (!focusable?.length) return;
      const first = focusable[0]; const last = focusable[focusable.length - 1];
      if (event.shiftKey && (document.activeElement === first || document.activeElement === sheetRef.current)) { event.preventDefault(); last.focus(); }
      if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [props]);
  if (props.embedded) return <div className="v2-task-editor">
    <header className="v2-sheet-header"><h2>{props.title}</h2></header>
    <div className="v2-sheet-body">{props.children}</div>
    {props.footer ? <footer className="v2-sheet-footer">{props.footer}</footer> : null}
  </div>;
  return (
    <div className="v2-sheet-backdrop" onMouseDown={event => { if (event.target === event.currentTarget) props.onClose(); }}>
      <div ref={sheetRef} className="v2-sheet" style={{ width: props.width ?? 560 }} role="dialog" aria-modal="true" aria-label={props.title} tabIndex={-1}>
        <header className="v2-sheet-header">
          <h2>{props.title}</h2>
          <button type="button" className="v2-icon-btn" onClick={props.onClose} aria-label="关闭"><X size={16} /></button>
        </header>
        <div className="v2-sheet-body">{props.children}</div>
        {props.footer ? <footer className="v2-sheet-footer">{props.footer}</footer> : null}
      </div>
    </div>
  );
}

export function ConfirmDialog(props: { title: string; message: string; confirmLabel: string; danger?: boolean; onConfirm: () => void; onCancel: () => void }) {
  return (
    <Sheet title={props.title} onClose={props.onCancel} width={380}
      footer={<>
        <SecondaryButton onClick={props.onCancel} height={34}>取消</SecondaryButton>
        <button type="button" className={`v2-btn ${props.danger ? "v2-btn-danger" : "v2-btn-primary"}`} style={{ height: 34 }} onClick={props.onConfirm}>{props.confirmLabel}</button>
      </>}>
      <p className="v2-dialog-message">{props.message}</p>
    </Sheet>
  );
}

export function PromptDialog(props: { title: string; placeholder?: string; initialValue?: string; confirmLabel: string; onConfirm: (value: string) => void; onCancel: () => void }) {
  const [value, setValue] = useState(props.initialValue ?? "");
  const submit = () => { if (value.trim()) props.onConfirm(value.trim()); };
  return (
    <Sheet title={props.title} onClose={props.onCancel} width={380}
      footer={<>
        <SecondaryButton onClick={props.onCancel} height={34}>取消</SecondaryButton>
        <PrimaryButton onClick={submit} disabled={!value.trim()} height={34}>{props.confirmLabel}</PrimaryButton>
      </>}>
      <input
        className="v2-input" autoFocus value={value} placeholder={props.placeholder}
        onChange={event => setValue(event.target.value)}
        onKeyDown={event => { if (event.key === "Enter") submit(); }}
      />
    </Sheet>
  );
}

export function DotLabel(props: { color?: string; label: string; muted?: boolean; prefix?: string }) {
  return (
    <span className={`v2-dot-label${props.muted ? " muted" : ""}`}>
      {props.color ? <span className="v2-dot" style={{ background: props.color }} /> : null}
      {props.prefix ? <span className="v2-dot-prefix">{props.prefix}</span> : null}
      <span className="v2-dot-text">{props.label}</span>
    </span>
  );
}
