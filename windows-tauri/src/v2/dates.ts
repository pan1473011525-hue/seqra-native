export type CycleMode = "week" | "month" | "quarter";

export function todayStr(): string { return toDayStr(new Date()); }
export function toDayStr(d: Date): string {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
}
export function parseDay(day: string): Date { const [y, m, d] = day.split("-").map(Number); return new Date(y, m - 1, d); }
export function addDays(day: string, n: number): string { const d = parseDay(day); d.setDate(d.getDate() + n); return toDayStr(d); }
export function weekdayOf(day: string): number { return parseDay(day).getDay(); }
export const weekdayNames = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"];
export const weekdayShort = ["一", "二", "三", "四", "五", "六", "日"];

export function monthDay(day: string): string { const d = parseDay(day); return `${d.getMonth() + 1}月${d.getDate()}日`; }
export function monthDaySlash(day: string): string { const d = parseDay(day); return `${d.getMonth() + 1}/${d.getDate()}`; }
export function fullDate(day: string): string { const d = parseDay(day); return `${d.getFullYear()}年${d.getMonth() + 1}月${d.getDate()}日 ${weekdayNames[d.getDay()]}`; }
export function yearMonth(day: string): string { const d = parseDay(day); return `${d.getFullYear()}年${d.getMonth() + 1}月`; }

export function startOfWeek(day: string): string { const d = parseDay(day); const offset = (d.getDay() + 6) % 7; d.setDate(d.getDate() - offset); return toDayStr(d); }
export function startOfMonth(day: string): string { const d = parseDay(day); return toDayStr(new Date(d.getFullYear(), d.getMonth(), 1)); }
export function endOfMonth(day: string): string { const d = parseDay(day); return toDayStr(new Date(d.getFullYear(), d.getMonth() + 1, 0)); }
export function startOfQuarter(day: string): string { const d = parseDay(day); return toDayStr(new Date(d.getFullYear(), Math.floor(d.getMonth() / 3) * 3, 1)); }
export function endOfQuarter(day: string): string { const d = parseDay(day); return toDayStr(new Date(d.getFullYear(), Math.floor(d.getMonth() / 3) * 3 + 3, 0)); }

export interface CycleRange { start: string; end: string; label: string; }

export function cycleRange(mode: CycleMode, anchor: string): CycleRange {
  if (mode === "week") {
    const start = startOfWeek(anchor); const end = addDays(start, 6);
    return { start, end, label: `${monthDay(start)} – ${monthDay(end)}（第${isoWeekNumber(anchor)}周）` };
  }
  if (mode === "month") {
    const d = parseDay(anchor);
    return { start: startOfMonth(anchor), end: endOfMonth(anchor), label: `${d.getFullYear()}年${d.getMonth() + 1}月` };
  }
  const d = parseDay(anchor);
  return { start: startOfQuarter(anchor), end: endOfQuarter(anchor), label: `${d.getFullYear()}年 Q${Math.floor(d.getMonth() / 3) + 1}` };
}

export function shiftCycle(mode: CycleMode, anchor: string, dir: number): string {
  const d = parseDay(anchor);
  if (mode === "week") d.setDate(d.getDate() + dir * 7);
  else {
    // Date.setMonth carries March 31 into March again when stepping to February.
    // Calendar arithmetic clamps to the last day of the requested target month.
    const day = d.getDate();
    d.setDate(1);
    d.setMonth(d.getMonth() + dir * (mode === "quarter" ? 3 : 1));
    const lastDay = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate();
    d.setDate(Math.min(day, lastDay));
  }
  return toDayStr(d);
}

export interface GanttColumn { start: string; end: string; label: string; sub?: string; isToday: boolean; }

/** Inclusive columns cover every date in the displayed period, including day 92 of a quarter. */
export function cycleColumns(mode: CycleMode, anchor: string, today = todayStr()): GanttColumn[] {
  const range = cycleRange(mode, anchor);
  if (mode === "week") return Array.from({ length: 7 }, (_, i) => {
    const day = addDays(range.start, i);
    return { start: day, end: day, label: monthDaySlash(day), sub: weekdayShort[(weekdayOf(day) + 6) % 7], isToday: day === today };
  });
  const columns: GanttColumn[] = [];
  // Months retain natural Monday weeks; quarters start on the first quarter day,
  // matching the established desktop timeline. Neither uses a fixed week count.
  for (let cursor = mode === "month" ? startOfWeek(range.start) : range.start; cursor <= range.end; cursor = addDays(cursor, 7)) {
    const rawEnd = addDays(cursor, 6);
    const end = rawEnd > range.end ? range.end : rawEnd;
    columns.push({ start: cursor, end, label: monthDaySlash(cursor), isToday: today >= cursor && today <= end });
  }
  return columns;
}

export function isCurrentCycle(mode: CycleMode, anchor: string): boolean {
  const range = cycleRange(mode, anchor); const today = todayStr();
  return range.start <= today && today <= range.end;
}

export function isoWeekNumber(day: string): number {
  const d = parseDay(day);
  const target = new Date(d.getFullYear(), d.getMonth(), d.getDate());
  const dayNr = (target.getDay() + 6) % 7;
  target.setDate(target.getDate() - dayNr + 3);
  const firstThursday = new Date(target.getFullYear(), 0, 4);
  const diff = target.getTime() - firstThursday.getTime();
  return 1 + Math.round(diff / (7 * 24 * 3600 * 1000));
}

export function taskOverlaps(start: string, end: string, rangeStart: string, rangeEnd: string): boolean {
  return start <= rangeEnd && end >= rangeStart;
}

export function isOverdue(end: string, status: string): boolean {
  return status !== "已完成" && end < todayStr();
}
export function overdueDays(end: string): number {
  return Math.round((parseDay(todayStr()).getTime() - parseDay(end).getTime()) / 86400000);
}

// ── 农历（1900–2100 查表法） ──
const lunarInfo = [
  0x04bd8,0x04ae0,0x0a570,0x054d5,0x0d260,0x0d950,0x16554,0x056a0,0x09ad0,0x055d2,
  0x04ae0,0x0a5b6,0x0a4d0,0x0d250,0x1d255,0x0b540,0x0d6a0,0x0ada2,0x095b0,0x14977,
  0x04970,0x0a4b0,0x0b4b5,0x06a50,0x06d40,0x1ab54,0x02b60,0x09570,0x052f2,0x04970,
  0x06566,0x0d4a0,0x0ea50,0x16a95,0x05ad0,0x02b60,0x186e3,0x092e0,0x1c8d7,0x0c950,
  0x0d4a0,0x1d8a6,0x0b550,0x056a0,0x1a5b4,0x025d0,0x092d0,0x0d2b2,0x0a950,0x0b557,
  0x06ca0,0x0b550,0x15355,0x04da0,0x0a5b0,0x14573,0x052b0,0x0a9a8,0x0e950,0x06aa0,
  0x0aea6,0x0ab50,0x04b60,0x0aae4,0x0a570,0x05260,0x0f263,0x0d950,0x05b57,0x056a0,
  0x096d0,0x04dd5,0x04ad0,0x0a4d0,0x0d4d4,0x0d250,0x0d558,0x0b540,0x0b6a0,0x195a6,
  0x095b0,0x049b0,0x0a974,0x0a4b0,0x0b27a,0x06a50,0x06d40,0x0af46,0x0ab60,0x09570,
  0x04af5,0x04970,0x064b0,0x074a3,0x0ea50,0x06b58,0x055c0,0x0ab60,0x096d5,0x092e0,
  0x0c960,0x0d954,0x0d4a0,0x0da50,0x07552,0x056a0,0x0abb7,0x025d0,0x092d0,0x0cab5,
  0x0a950,0x0b4a0,0x0baa4,0x0ad50,0x055d9,0x04ba0,0x0a5b0,0x15176,0x052b0,0x0a930,
  0x07954,0x06aa0,0x0ad50,0x05b52,0x04b60,0x0a6e6,0x0a4e0,0x0d260,0x0ea65,0x0d530,
  0x05aa0,0x076a3,0x096d0,0x04afb,0x04ad0,0x0a4d0,0x1d0b6,0x0d250,0x0d520,0x0dd45,
  0x0b5a0,0x056d0,0x055b2,0x049b0,0x0a577,0x0a4b0,0x0aa50,0x1b255,0x06d20,0x0ada0,
  0x14b63,0x09370,0x049f8,0x04970,0x064b0,0x168a6,0x0ea50,0x06b20,0x1a6c4,0x0aae0,
  0x092e0,0x0d2e3,0x0c960,0x0d557,0x0d4a0,0x0da50,0x05d55,0x056a0,0x0a6d0,0x055d4,
  0x052d0,0x0a9b8,0x0a950,0x0b4a0,0x0b6a6,0x0ad50,0x055a0,0x0aba4,0x0a5b0,0x052b0,
  0x0b273,0x06930,0x07337,0x06aa0,0x0ad50,0x14b55,0x04b60,0x0a570,0x054e4,0x0d160,
  0x0e968,0x0d520,0x0daa0,0x16aa6,0x056d0,0x04ae0,0x0a9d4,0x0a2d0,0x0d150,0x0f252,
  0x0d520,
];
const lunarMonths = ["正月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "冬月", "腊月"];
const lunarDaysA = ["初", "十", "廿", "卅"];
const lunarDaysB = ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十"];

function leapMonth(y: number): number { return lunarInfo[y - 1900] & 0xf; }
function leapDays(y: number): number { return leapMonth(y) ? ((lunarInfo[y - 1900] & 0x10000) ? 30 : 29) : 0; }
function monthDays(y: number, m: number): number { return (lunarInfo[y - 1900] & (0x10000 >> m)) ? 30 : 29; }
function lunarYearDays(y: number): number { let sum = 348; for (let i = 0x8000; i > 0x8; i >>= 1) sum += (lunarInfo[y - 1900] & i) ? 1 : 0; return sum + leapDays(y); }

export function lunarText(day: string): string {
  const date = parseDay(day);
  let offset = Math.floor((Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()) - Date.UTC(1900, 0, 31)) / 86400000);
  if (offset < 0 || offset > 73000) return "";
  let year = 1900; let daysOfYear = 0;
  for (; year < 2101; year++) { daysOfYear = lunarYearDays(year); if (offset < daysOfYear) break; offset -= daysOfYear; }
  const leap = leapMonth(year);
  let month = 1; let daysOfMonth = 0; let isLeap = false;
  for (; month <= 12; month++) {
    if (leap > 0 && month === leap + 1 && !isLeap) { month--; isLeap = true; daysOfMonth = leapDays(year); }
    else daysOfMonth = monthDays(year, month);
    if (offset < daysOfMonth) break;
    offset -= daysOfMonth;
    if (isLeap && month === leap + 1) isLeap = false;
  }
  const dayNum = offset + 1;
  const dayText = dayNum === 10 ? "初十"
    : dayNum === 20 ? "二十"
    : dayNum === 30 ? "三十"
    : lunarDaysA[Math.floor((dayNum - 1) / 10)] + lunarDaysB[(dayNum - 1) % 10];
  return `${isLeap ? "闰" : ""}${lunarMonths[month - 1]}${dayText}`;
}
