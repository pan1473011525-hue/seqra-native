import { useEffect, useLayoutEffect, useRef, useState } from "react";
import type { ReactNode, RefObject } from "react";
import { CalendarDays, Check, ChevronDown, ChevronsUpDown, Plus, X } from "lucide-react";
import { addDays, fullDate, monthDaySlash, parseDay, shiftCycle, startOfWeek, toDayStr, todayStr, weekdayShort } from "./dates";

export interface MenuOption { value: string | null; label: string; color?: string; prefix?: string; }

// Keep field popovers clear of the sheet's scroll container and window edges.
function useFieldPopover(open: boolean, root: RefObject<HTMLDivElement | null>, panel: RefObject<HTMLDivElement | null>, width?: number) {
  useLayoutEffect(() => {
    if (!open) return;
    const place = () => {
      const trigger = root.current?.querySelector<HTMLButtonElement>(".v2-menufield-trigger");
      const popup = panel.current;
      if (!trigger || !popup) return;
      const rect = trigger.getBoundingClientRect();
      popup.style.position = "fixed";
      popup.style.width = `${Math.min(width ?? Math.max(180, rect.width), innerWidth - 24)}px`;
      popup.style.maxHeight = `${innerHeight - 24}px`;
      popup.style.overflowY = "auto";
      popup.style.zIndex = "130";
      const height = popup.offsetHeight;
      const below = rect.bottom + 4;
      popup.style.top = `${Math.max(12, below + height <= innerHeight - 12 ? below : rect.top - height - 4)}px`;
      popup.style.left = `${Math.max(12, Math.min(rect.left, innerWidth - popup.offsetWidth - 12))}px`;
    };
    place();
    const observer = new ResizeObserver(place);
    if (panel.current) observer.observe(panel.current);
    window.addEventListener("resize", place);
    window.addEventListener("scroll", place, true);
    return () => { observer.disconnect(); window.removeEventListener("resize", place); window.removeEventListener("scroll", place, true); };
  }, [open, root, panel, width]);
}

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
  const panelRef = useRef<HTMLDivElement>(null);
  useFieldPopover(open, rootRef, panelRef);

  useEffect(() => {
    if (!open) return;
    const onDown = (event: MouseEvent) => { if (!rootRef.current?.contains(event.target as Node)) { setOpen(false); setCreating(false); } };
    const onKey = (event: KeyboardEvent) => {
      if (event.key === "Escape" && !event.defaultPrevented) {
        event.preventDefault(); event.stopPropagation(); setOpen(false); setCreating(false);
        rootRef.current?.querySelector<HTMLButtonElement>(".v2-menufield-trigger")?.focus();
      }
    };
    (rootRef.current?.querySelector<HTMLButtonElement>('[role="option"][aria-selected="true"]') ?? rootRef.current?.querySelector<HTMLButtonElement>('[role="option"]'))?.focus();
    window.addEventListener("mousedown", onDown);
    window.addEventListener("keydown", onKey, true);
    return () => { window.removeEventListener("mousedown", onDown); window.removeEventListener("keydown", onKey, true); };
  }, [open]);

  const selected = props.options.find(option => option.value === props.value);
  const submitCreate = () => {
    const name = draft.trim();
    if (name && props.footerAction) props.footerAction.onCreate(name);
    setDraft(""); setCreating(false); setOpen(false);
  };

  return (
    <div ref={rootRef} className="v2-menufield">
      <button type="button" className="v2-input v2-menufield-trigger" disabled={props.disabled} aria-haspopup="listbox" aria-expanded={open} onKeyDown={event => { if (event.key === "ArrowDown" || event.key === "ArrowUp") { event.preventDefault(); setOpen(true); } }} onClick={() => setOpen(current => !current)}>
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
        <div ref={panelRef} className="v2-menufield-panel" role="listbox" aria-label={props.placeholder} onKeyDown={event => {
          if (event.target instanceof HTMLInputElement) return;
          const options = Array.from(event.currentTarget.querySelectorAll<HTMLButtonElement>('[role="option"]'));
          const current = options.indexOf(document.activeElement as HTMLButtonElement);
          let index = current;
          if (event.key === "ArrowDown") index = (current + 1) % options.length;
          else if (event.key === "ArrowUp") index = (current - 1 + options.length) % options.length;
          else if (event.key === "Home") index = 0;
          else if (event.key === "End") index = options.length - 1;
          else return;
          event.preventDefault(); options[index]?.focus();
        }}>
          <div className="v2-menufield-scroll">
            {props.options.map(option => (
              <button key={option.value ?? "__none"} type="button" className="v2-menufield-row" role="option" aria-selected={option.value === props.value} onClick={() => { props.onChange(option.value); setOpen(false); rootRef.current?.querySelector<HTMLButtonElement>(".v2-menufield-trigger")?.focus(); }}>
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
                    onKeyDown={event => { if (event.key === "Enter") { event.preventDefault(); submitCreate(); } }} />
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

export function DateField(props: { value: string; min?: string; compact?: boolean; iconOnly?: boolean; placeholder?: string; onChange: (value: string) => void }) {
  const [open, setOpen] = useState(false);
  const rootRef = useRef<HTMLDivElement>(null);
  const panelRef = useRef<HTMLDivElement>(null);
  useFieldPopover(open, rootRef, panelRef, 288);
  useEffect(() => {
    if (!open) return;
    const onDown = (event: MouseEvent) => { if (!rootRef.current?.contains(event.target as Node)) setOpen(false); };
    const onKey = (event: KeyboardEvent) => {
      if (event.defaultPrevented) return;
      if (event.key === "Escape") {
        event.preventDefault(); event.stopPropagation(); setOpen(false);
        rootRef.current?.querySelector<HTMLButtonElement>(".v2-menufield-trigger")?.focus();
      } else if (event.key === "Tab") {
        const buttons = rootRef.current?.querySelectorAll<HTMLButtonElement>('.v2-calendar-panel button:not([disabled])');
        if (!buttons?.length) return;
        const first = buttons[0], last = buttons[buttons.length - 1];
        if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus(); }
        else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
      }
    };
    window.addEventListener("mousedown", onDown);
    window.addEventListener("keydown", onKey, true);
    return () => { window.removeEventListener("mousedown", onDown); window.removeEventListener("keydown", onKey, true); };
  }, [open]);
  return (
    <div ref={rootRef} className={`v2-menufield${props.iconOnly ? " v2-date-icon-only" : ""}`}>
      <button type="button" className="v2-input v2-menufield-trigger" aria-haspopup="dialog" aria-expanded={open} aria-label={props.value ? `选择日期：${fullDate(props.value)}` : (props.placeholder ?? "选择日期")} onClick={() => setOpen(current => !current)}>
        <CalendarDays size={14} className="v2-datefield-icon" />
        {!props.iconOnly ? <><span className="v2-dot-text">{props.value ? (props.compact ? monthDayOrToday(props.value) : fullDate(props.value)) : (props.placeholder ?? "选择日期")}</span>
        <ChevronDown size={13} className="v2-menufield-chevron" /></> : null}
      </button>
      {open ? (
        <div ref={panelRef} className="v2-menufield-panel v2-calendar-panel" role="dialog" aria-label="选择日期">
          <CalendarPopover value={props.value} min={props.min} onSelect={value => { props.onChange(value); setOpen(false); rootRef.current?.querySelector<HTMLButtonElement>(".v2-menufield-trigger")?.focus(); }} />
        </div>
      ) : null}
    </div>
  );
}

function CalendarPopover(props: { value: string; min?: string; onSelect: (value: string) => void }) {
  const [cursor, setCursor] = useState(() => (props.value || todayStr()).slice(0, 7));
  const gridRef = useRef<HTMLDivElement>(null);
  const pendingFocus = useRef<string | null>(props.value || todayStr());
  useEffect(() => {
    if (!pendingFocus.current) return;
    const target = gridRef.current?.querySelector<HTMLButtonElement>(`[data-calendar-day="${pendingFocus.current}"]:not([disabled])`) ?? gridRef.current?.querySelector<HTMLButtonElement>("button:not([disabled])");
    target?.focus(); pendingFocus.current = null;
  }, [cursor]);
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
      <div className="v2-calendar-grid" ref={gridRef}>
        {cells.map(cell => {
          const disabled = props.min ? cell.day < props.min : false;
          const classes = ["v2-calendar-cell"];
          if (!cell.inMonth) classes.push("outside");
          if (cell.day === today) classes.push("today");
          if (cell.day === props.value) classes.push("selected");
          return (
            <button key={cell.day} type="button" disabled={disabled} className={classes.join(" ")} data-calendar-day={cell.day} aria-label={fullDate(cell.day)} aria-pressed={cell.day === props.value}
              onKeyDown={event => {
                let target: string | undefined;
                if (event.key === "ArrowLeft") target = addDays(cell.day, -1);
                else if (event.key === "ArrowRight") target = addDays(cell.day, 1);
                else if (event.key === "ArrowUp") target = addDays(cell.day, -7);
                else if (event.key === "ArrowDown") target = addDays(cell.day, 7);
                else if (event.key === "Home") target = startOfWeek(cell.day);
                else if (event.key === "End") target = addDays(startOfWeek(cell.day), 6);
                else if (event.key === "PageUp") target = shiftCycle("month", cell.day, -1);
                else if (event.key === "PageDown") target = shiftCycle("month", cell.day, 1);
                if (!target) return;
                event.preventDefault();
                if (props.min && target < props.min) return;
                const button = gridRef.current?.querySelector<HTMLButtonElement>(`[data-calendar-day="${target}"]`);
                if (button) button.focus();
                else { pendingFocus.current = target; setCursor(target.slice(0, 7)); }
              }} onClick={() => props.onSelect(cell.day)}>
              {Number(cell.day.slice(8, 10))}
            </button>
          );
        })}
      </div>
      <div className="v2-calendar-foot">
        <button type="button" className="v2-calendar-today" disabled={!!props.min && today < props.min} onClick={() => props.onSelect(today)}>今天</button>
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
