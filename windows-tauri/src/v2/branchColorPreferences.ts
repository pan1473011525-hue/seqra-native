// Local appearance preference, matching Mac BranchColorPreferences. It follows
// the stable branch ID and does not alter or sync business data.
export const branchColorPreferenceKey = "seqra.appearance.branchColors.v1";

export const branchColorPresets = [
  { id: "terracotta", title: "陶橙", light: "#9E4B2E", dark: "#E5AA8D" },
  { id: "wheat", title: "麦金", light: "#826323", dark: "#D5BF84" },
  { id: "sage", title: "苔绿", light: "#426D5D", dark: "#9BC5AE" },
  { id: "mist", title: "雾蓝", light: "#426A80", dark: "#9DBED1" },
  { id: "mauve", title: "灰紫", light: "#70607F", dark: "#BEACD1" },
  { id: "rose", title: "豆沙", light: "#935D69", dark: "#D7A6B2" },
] as const;

export type BranchColorId = typeof branchColorPresets[number]["id"];
export type BranchColors = Record<string, BranchColorId>;
type PreferenceStorage = Pick<Storage, "getItem" | "setItem">;

export function parseBranchColors(raw: string | null): BranchColors {
  const result: BranchColors = Object.create(null);
  try {
    const parsed: unknown = JSON.parse(raw ?? "{}");
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return result;
    for (const [id, value] of Object.entries(parsed)) {
      if (id && branchColorPresets.some(preset => preset.id === value)) result[id] = value as BranchColorId;
    }
  } catch { /* Damaged preferences fall back to the automatic palette. */ }
  return result;
}

export function loadBranchColors(storage: PreferenceStorage = window.localStorage): BranchColors {
  try { return parseBranchColors(storage.getItem(branchColorPreferenceKey)); }
  catch { return Object.create(null); }
}

export function saveBranchColor(id: string, preset: BranchColorId | null, storage: PreferenceStorage = window.localStorage): BranchColors {
  if (!id || (preset !== null && !branchColorPresets.some(value => value.id === preset))) throw new Error("无效的分支颜色");
  // Read at write time so updating one branch preserves all other selections.
  const next = parseBranchColors(storage.getItem(branchColorPreferenceKey));
  if (preset === null) delete next[id]; else next[id] = preset;
  storage.setItem(branchColorPreferenceKey, JSON.stringify(next));
  return next;
}

export function resolvedBranchColor(colors: BranchColors, id: string, index: number, dark: boolean): string {
  const preset = branchColorPresets.find(value => value.id === colors[id])
    ?? branchColorPresets[((Math.trunc(index) % branchColorPresets.length) + branchColorPresets.length) % branchColorPresets.length];
  return dark ? preset.dark : preset.light;
}

export function branchThemeIsDark(presetId: string): boolean {
  return presetId === "night-blue" || presetId === "ink-green";
}
