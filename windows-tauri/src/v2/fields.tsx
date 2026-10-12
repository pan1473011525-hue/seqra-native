import { useEffect, useRef, useState } from "react";
import type { ReactNode } from "react";
import { CalendarDays, Check, ChevronDown, ChevronsUpDown, Plus, X } from "lucide-react";
import { addDays, fullDate, monthDaySlash, parseDay, toDayStr, todayStr, weekdayShort } from "./dates";

export interface MenuOption { value: string | null; label: string; color?: string; prefix?: string; }

export function MenuField(props: {
  options: MenuOption[];
  value: string | null;
  placeholder: string;
  disabled?: boolean;
  onChange: (value: string | null) => void;
  footerAction?: { label: string; onCreate: (name: string) => void };
}) {
  const [open, setOpen] = useState(false);
  const [creating, setCreating] = useState(false);
  const [draft, setDraft] = useState("");
  const rootRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!open) return;
    const onDown = (event: MouseEvent) => { if (!rootRef.current?.contains(event.target as Node)) { setOpen(false); setCreating(false); } };
    const onKey = (event: KeyboardEvent) => { if (event.key === "Escape") { setOpen(false); setCreating(false); } };
    window.addEventListener("mousedown", onDown);
    window.addEventListener("keydown", onKey);
    return () => { window.removeEventListener("mousedown", onDown); window.removeEventListener("keydown", onKey); };
  }, [open]);

  const selected = props.options.find(option => option.value === props.value);
  const submitCreate = () => {
    const name = draft.trim();
    if (name && props.footerAction) props.footerAction.onCreate(name);
    setDraft(""); setCreating(false); setOpen(false);
  };

  return (
    <div ref={rootRef} className="v2-menufield">
      <button type="button" className="v2-input v2-menufield-trigger" disabled={props.disabled} onClick={() => setOpen(current => !current)}>
        {selected ? (
          <span className="v2-dot-label">
            {selected.color ? <span className="v2-dot" style={{ background: selected.color }} /> : null}
            {selected.prefix ? <span className="v2-dot-prefix">{selected.prefix}</span> : null}
            <span className="v2-dot-text">{selected.label}</span>
          </span>
        ) : <span className="v2-dot-label muted"><span className="v2-dot-text">{props.placeholder}</span></span>}
        <ChevronsUpDown size={13} className="v2-menufield-chevron" />
      </button>
      {open ? (
        <div className="v2-menufield-panel">
          <div className="v2-menufield-scroll">
            {props.options.map(option => (
              <button key={option.value ?? "__none"} type="button" className="v2-menufield-row" onClick={() => { props.onChange(option.value); setOpen(false); }}>
                {option.color ? <span className="v2-dot" style={{ background: option.color }} /> : <span className="v2-dot v2-dot-empty" />}
                {option.prefix ? <span className="v2-dot-prefix">{option.prefix}</span> : null}
                <span className={`v2-dot-text${option.value === null ? " muted" : ""}`}>{option.label}</span>
                {option.value === props.value ? <Check size={13} className="v2-menufield-check" /> : null}
              </button>
            ))}
          </div>
          {props.footerAction ? (
            <div className="v2-menufield-footer">
              {creating ? (
                <div className="v2-menufield-create">
                  <input autoFocus value={draft} placeholder={props.footerAction.label.replace("…", "")}
                    onChange={event => setDraft(event.target.value)}
                    onKeyDown={event => { if (event.key === "Enter") submitCreate(); if (event.key === "Escape") setCreating(false); }} />
                  <button type="button" className="v2-icon-btn" onClick={() => setCreating(false)} aria-label="取消"><X size={13} /></button>
                </div>
              ) : (
                <button type="button" className="v2-menufield-row v2-menufield-footer-btn" onClick={() => setCreating(true)}>
                  <Plus size={13} /><span>{props.footerAction.label}</span>
                </button>
              )}
            </div>
          ) : null}
        </div>
      ) : null}
    </div>
  );
}

export function DateField(props: { value: string; min?: string; compact?: boolean; placeholder?: string; onChange: (value: string) => void }) {
  const [open, setOpen] = useState(false);
  const rootRef = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (!open) return;
    const onDown = (event: MouseEvent) => { if (!rootRef.current?.contains(event.target as Node)) setOpen(false); };
    const onKey = (event: KeyboardEvent) => { if (event.key === "Escape") setOpen(false); };
    window.addEventListener("mousedown", onDown);
    window.addEventListener("keydown", onKey);
    return () => { window.removeEventListener("mousedown", onDown); window.removeEventListener("keydown", onKey); };
  }, [open]);
  return (
    <div ref={rootRef} className="v2-menufield">
      <button type="button" className="v2-input v2-menufield-trigger" onClick={() => setOpen(current => !current)}>
        <CalendarDays size={14} className="v2-datefield-icon" />
        <span className="v2-dot-text">{props.value ? (props.compact ? monthDayOrToday(props.value) : fullDate(props.value)) : (props.placeholder ?? "选择日期")}</span>
        <ChevronDown size={13} className="v2-menufield-chevron" />
      </button>
      {open ? (
        <div className="v2-menufield-panel v2-calendar-panel">
          <CalendarPopover value={props.value} min={props.min} onSelect={value => { props.onChange(value); setOpen(false); }} />
        </div>
      ) : null}
    </div>
  );
}

function CalendarPopover(props: { value: string; min?: string; onSelect: (value: string) => void }) {
  const [cursor, setCursor] = useState(() => (props.value || todayStr()).slice(0, 7));
  const [year, month] = cursor.split("-").map(Number);
  const first = new Date(year, month - 1, 1);
  const daysInMonth = new Date(year, month, 0).getDate();
  const lead = (first.getDay() + 6) % 7;
  const cells: { day: string; inMonth: boolean }[] = [];
  for (let i = lead; i > 0; i--) { const d = new Date(year, month - 1, 1 - i); cells.push({ day: toDayStr(d), inMonth: false }); }
  for (let d = 1; d <= daysInMonth; d++) cells.push({ day: toDayStr(new Date(year, month - 1, d)), inMonth: true });
  while (cells.length % 7 !== 0) { const last = parseDay(cells[cells.length - 1].day); cells.push({ day: addDays(toDayStr(last), 1), inMonth: false }); }

  const shiftMonth = (dir: number) => { const d = new Date(year, month - 1 + dir, 1); setCursor(`${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}`); };
  const today = todayStr();

  return (
    <div className="v2-calendar">
      <div className="v2-calendar-head">
        <button type="button" className="v2-icon-btn v2-calendar-nav" onClick={() => shiftMonth(-1)} aria-label="上个月">‹</button>
        <span className="v2-calendar-title">{year}年{month}月</span>
        <button type="button" className="v2-icon-btn v2-calendar-nav" onClick={() => shiftMonth(1)} aria-label="下个月">›</button>
      </div>
      <div className="v2-calendar-weekdays">{weekdayShort.map(name => <span key={name}>{name}</span>)}</div>
      <div className="v2-calendar-grid">
        {cells.map(cell => {
          const disabled = props.min ? cell.day < props.min : false;
          const classes = ["v2-calendar-cell"];
          if (!cell.inMonth) classes.push("outside");
          if (cell.day === today) classes.push("today");
          if (cell.day === props.value) classes.push("selected");
          return (
            <button key={cell.day} type="button" disabled={disabled} className={classes.join(" ")}
              onClick={() => props.onSelect(cell.day)}>
              {Number(cell.day.slice(8, 10))}
            </button>
          );
        })}
      </div>
      <div className="v2-calendar-foot">
        <button type="button" className="v2-calendar-today" onClick={() => props.onSelect(props.min && today < props.min ? props.min : today)}>今天</button>
      </div>
    </div>
  );
}

export function SheetField(props: { label: string; children: ReactNode }) {
  return (
    <label className="v2-sheet-field">
      <span className="v2-sheet-field-label">{props.label}</span>
      {props.children}
    </label>
  );
}

export function monthDayOrToday(day: string): string {
  return day === todayStr() ? "今天" : monthDaySlash(day).replace("/", "月") + "日";
}
