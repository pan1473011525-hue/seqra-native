export interface ThemePreset { id: string; name: string; accent: string; background: string; foreground: string; }

export const themePresets: ThemePreset[] = [
  { id: "seqra-purple", name: "序格紫", accent: "#7C6CF0", background: "#F6F7FB", foreground: "#FFFFFF" },
  { id: "night-blue", name: "暗夜蓝", accent: "#339CFF", background: "#181A1F", foreground: "#23262D" },
  { id: "paper", name: "米纸", accent: "#C96F2B", background: "#F5F1E8", foreground: "#FFFDF8" },
  { id: "ink-green", name: "墨绿", accent: "#2FA46F", background: "#171A1A", foreground: "#242827" },
  { id: "sakura", name: "樱粉", accent: "#E15A9B", background: "#FBF3F6", foreground: "#FFFFFF" },
  { id: "graphite", name: "石墨", accent: "#8E96A8", background: "#F2F3F5", foreground: "#FFFFFF" },
];

export const semanticColors = { success: "#34C08B", warning: "#F5A623", danger: "#F2635B", info: "#4C8DFF" };
export const branchHeaderColors = ["#F7B733", "#8A63F6", "#4C8DFF", "#34C08B"];
export const spacePalette = ["#7C6CF0", "#4C8DFF", "#34C08B", "#F5A623", "#F2635B", "#E15A9B", "#1FA9A0", "#6B7288"];
export const connectorColor = "#D8DAE6";

/** Task card note colors — hex values taken from the macOS PlannerModels.swift
 *  NoteColor (soft tint + strong accent), so cards render identically. */
export const noteColors: Record<string, { label: string; soft: string; strong: string }> = {
  paper: { label: "雾钢蓝", soft: "#EDF5FA", strong: "#8FA1B5" },
  sage: { label: "月雾青", soft: "#E8FAF2", strong: "#78C7A1" },
  sky: { label: "冷湖蓝", soft: "#E6F7FF", strong: "#70B8DE" },
  lavender: { label: "薄藤紫", soft: "#F2EDFF", strong: "#A899E8" },
  wheat: { label: "烛金琥珀", soft: "#FFF5E0", strong: "#E0AD70" },
  peach: { label: "樱雾粉", soft: "#FFEBF2", strong: "#DE8FA3" },
};

export interface ThemeSetting { accent: string; background: string; foreground: string; presetId: string; }

const storageKey = "seqra.v2.theme";

export function loadThemeSetting(): ThemeSetting {
  try {
    const raw = window.localStorage.getItem(storageKey);
    if (raw) {
      const parsed = JSON.parse(raw) as Partial<ThemeSetting>;
      if (parsed.accent && parsed.background && parsed.foreground) {
        // macOS-aligned: only the six built-in presets are selectable. A
        // previously saved custom theme falls back to the default preset.
        const presetId = parsed.presetId && themePresets.some(p => p.id === parsed.presetId) ? parsed.presetId : themePresets[0].id;
        const preset = themePresets.find(p => p.id === presetId) ?? themePresets[0];
        return { accent: preset.accent, background: preset.background, foreground: preset.foreground, presetId };
      }
    }
  } catch { /* ignore */ }
  const preset = themePresets[0];
  return { accent: preset.accent, background: preset.background, foreground: preset.foreground, presetId: preset.id };
}

export function saveThemeSetting(setting: ThemeSetting) {
  window.localStorage.setItem(storageKey, JSON.stringify(setting));
}

function parseHex(hex: string): [number, number, number] {
  const value = hex.replace("#", "");
  const full = value.length === 3 ? value.split("").map(c => c + c).join("") : value;
  return [parseInt(full.slice(0, 2), 16), parseInt(full.slice(2, 4), 16), parseInt(full.slice(4, 6), 16)];
}
function toHex(r: number, g: number, b: number): string {
  const c = (v: number) => Math.round(Math.max(0, Math.min(255, v))).toString(16).padStart(2, "0");
  return `#${c(r)}${c(g)}${c(b)}`;
}
function mix(a: string, b: string, t: number): string {
  const [ar, ag, ab] = parseHex(a); const [br, bg, bb] = parseHex(b);
  return toHex(ar + (br - ar) * t, ag + (bg - ag) * t, ab + (bb - ab) * t);
}
function darken(hex: string, t: number): string { const [r, g, b] = parseHex(hex); return toHex(r * (1 - t), g * (1 - t), b * (1 - t)); }
function alpha(hex: string, a: number): string { const [r, g, b] = parseHex(hex); return `rgba(${r}, ${g}, ${b}, ${a})`; }
function luminance(hex: string): number {
  const [r, g, b] = parseHex(hex).map(value => value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}
function contrast(a: string, b: string): number { const [light, dark] = [luminance(a), luminance(b)].sort((x, y) => y - x); return (light + 0.05) / (dark + 0.05); }
function readableOn(color: string): string { return contrast(color, "#FFFFFF") >= contrast(color, "#15171D") ? "#FFFFFF" : "#15171D"; }

export function applyTheme(setting: ThemeSetting) {
  const { accent, background, foreground } = setting;
  const ink = luminance(foreground) > 0.5 ? "#20242F" : "#F2F3F7";
  const root = document.documentElement;
  root.dataset.dark = luminance(background) < 0.5 ? "true" : "false";
  root.dataset.reduceMotion = window.localStorage.getItem("seqra.v2.reduceMotion") === "true" ? "true" : "false";
  const vars: Record<string, string> = {
    "--accent": accent,
    "--on-accent": readableOn(accent),
    "--accent-deep": darken(accent, 0.1),
    "--accent-soft": alpha(accent, 0.12),
    "--app-background": background,
    "--sidebar-background": mix(background, ink, 0.06),
    "--card-background": foreground,
    "--panel-background": foreground.toLowerCase() === background.toLowerCase() ? mix(foreground, ink, 0.025) : foreground,
    "--text-primary": ink,
    "--text-secondary": alpha(ink, 0.62),
    "--text-tertiary": alpha(ink, 0.38),
    "--divider": mix(foreground, ink, 0.13),
    "--card-border": mix(foreground, ink, 0.09),
    "--progress-track": mix(foreground, ink, 0.06),
    "--field-background": mix(foreground, ink, 0.045),
    "--field-stroke": mix(foreground, ink, 0.16),
    "--control-fill": mix(foreground, ink, 0.06),
    "--control-stroke": mix(foreground, ink, 0.14),
    "--success": semanticColors.success,
    "--on-success": readableOn(semanticColors.success),
    "--warning": semanticColors.warning,
    "--on-warning": readableOn(semanticColors.warning),
    "--danger": semanticColors.danger,
    "--on-danger": readableOn(semanticColors.danger),
    "--info": semanticColors.info,
    "--on-info": readableOn(semanticColors.info),
  };
  for (const [key, value] of Object.entries(vars)) root.style.setProperty(key, value);
}

export function statusColor(status: string): string {
  switch (status) {
    case "规划中": return semanticColors.info;
    case "推进中": return semanticColors.warning;
    case "已完成": return semanticColors.success;
    default: return "var(--text-secondary)";
  }
}
export function priorityColor(priority: string): string {
  switch (priority) {
    case "高": return semanticColors.danger;
    case "中": return semanticColors.warning;
    default: return semanticColors.success;
  }
}
export function spaceColor(index: number): string { return spacePalette[index % spacePalette.length]; }
export function branchColor(index: number): string { return branchHeaderColors[index % branchHeaderColors.length]; }
