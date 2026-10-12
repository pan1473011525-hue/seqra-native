import { useEffect, useRef, useState } from "react";
import { invoke } from "@tauri-apps/api/core";
import { useApp } from "./store";
import { themePresets } from "./theme";
import { DesktopSettings } from "./DesktopSettings";
import { SummarySettings } from "./SummarySettings";
import { SecureSyncSection } from "./SecureSyncSection";
import { ConfirmDialog, PrimaryButton, SecondaryButton } from "./ui";

const autoBackupKey = "seqra.v2.autoBackup";
const backupRetentionKey = "seqra.v2.backupRetention";

export function SettingsPage() {
  const [category, setCategory] = useState("general");
  return (
    <div className="v2-page"><div className={`v2-page-inner v2-settings v2-settings-${category}`}>
      <div className="v2-settings-tabs" role="tablist" aria-label="设置分类">
        {[['general','外观与通用'],['sync','手机同步'],['model','总结模型'],['data','数据与关于']].map(([id,label]) => <button key={id} role="tab" aria-selected={category === id} onClick={() => setCategory(id)}>{label}</button>)}
      </div>
      {category === "general" ? <><AppearanceSection /><DesktopSettings /><TaskSection /></> : null}
      {category === "sync" ? <SecureSyncSection /> : null}
      {category === "model" ? <SummarySettings /> : null}
      {category === "data" ? <><BackupSection /><section className="v2-panel-card v2-settings-section">
        <h3 className="v2-context-heading">关于</h3>
        <div className="v2-settings-row"><span className="v2-settings-label">序格 Seqra</span><span className="v2-settings-detail">2.8.0 · Windows</span></div>
      </section></> : null}
    </div></div>
  );
}

function AppearanceSection() {
  const app = useApp();
  return (
    <section className="v2-panel-card v2-settings-section">
      <h3 className="v2-context-heading v2-theme-heading">主题</h3>
      <div className="v2-preset-grid">
        {themePresets.map(preset => (
          <button key={preset.id} type="button"
            className={`v2-preset-card${app.theme.presetId === preset.id ? " selected" : ""}`}
            aria-pressed={app.theme.presetId === preset.id}
            style={{ background: preset.background, color: ["night-blue", "ink-green"].includes(preset.id) ? "#F2F3F7" : "#282725" }}
            onClick={() => app.setTheme({ presetId: preset.id, accent: preset.accent, background: preset.background, foreground: preset.foreground })}>
            <span className="v2-preset-swatches">
              <span style={{ background: preset.accent }} /><span style={{ background: ["night-blue", "ink-green"].includes(preset.id) ? "#526365" : "#CEC7BD" }} />
            </span>
            <span className="v2-preset-name">{preset.name}</span>
          </button>
        ))}
      </div>
    </section>
  );
}

function TaskSection() {
  const app = useApp();
  return (
    <section className="v2-panel-card v2-settings-section">
      <h3 className="v2-context-heading">任务</h3>
      <div className="v2-settings-row">
        <div className="v2-settings-copy"><span className="v2-settings-label">新任务默认负责人</span><span className="v2-settings-detail">新增任务时预先填入负责人</span></div>
        <input className="v2-input v2-settings-input" aria-label="新任务默认负责人" value={app.defaultOwner} onChange={event => app.setDefaultOwner(event.target.value || "我")} />
      </div>
    </section>
  );
}

interface BackupInfo { fileName: string; path: string; fileSize: number; createdAt: string; }

/** 数据与备份 — mirrors the macOS SettingsView backup section. */
function BackupSection() {
  const app = useApp();
  const [autoBackup, setAutoBackup] = useState(() => window.localStorage.getItem(autoBackupKey) !== "false");
  const [retention, setRetention] = useState(() => {
    const parsed = Number(window.localStorage.getItem(backupRetentionKey));
    return Number.isInteger(parsed) && parsed >= 1 && parsed <= 60 ? parsed : 14;
  });
  const [backups, setBackups] = useState<BackupInfo[]>([]);
  const [running, setRunning] = useState(false);
  const busyRef = useRef(false);
  const [backupError, setBackupError] = useState("");
  const [pendingRestore, setPendingRestore] = useState<BackupInfo | null>(null);
  const [restoring, setRestoring] = useState<string | null>(null);

  const refresh = async () => {
    try {
      const rows = await invoke<BackupInfo[]>("list_backups");
      setBackups(rows.filter(row => row.fileName.startsWith("seqra-v2-")));
      setBackupError("");
    } catch (reason) { setBackupError(`无法读取备份列表：${String(reason)}`); }
  };
  useEffect(() => { void refresh(); }, []);

  const toggleAuto = (enabled: boolean) => {
    setAutoBackup(enabled);
    window.localStorage.setItem(autoBackupKey, String(enabled));
    if (enabled) invoke("run_daily_backup_if_needed", { retention }).then(refresh).catch(reason => {
      setBackupError(`自动备份未完成：${String(reason)}`);
      app.showToast(`自动备份未完成：${String(reason)}`, "error");
    });
  };
  const changeRetention = (value: number) => {
    const clamped = Math.min(60, Math.max(1, Math.trunc(value) || 14));
    setRetention(clamped);
    window.localStorage.setItem(backupRetentionKey, String(clamped));
  };
  const createBackup = async () => {
    if (busyRef.current || app.syncing) return;
    busyRef.current = true;
    setRunning(true);
    try {
      await app.createBackup(retention);
      app.showToast("已创建备份");
      refresh();
    } catch (err) {
      app.showToast(`备份失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    } finally { busyRef.current = false; setRunning(false); }
  };
  const restore = async (backup: BackupInfo) => {
    if (busyRef.current || app.syncing) return;
    busyRef.current = true;
    setPendingRestore(null);
    setRestoring(backup.path);
    try {
      await app.restoreBackup(backup.path);
      app.showToast("已恢复备份");
      refresh();
    } catch (err) {
      app.showToast(`恢复失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    } finally { busyRef.current = false; setRestoring(null); }
  };

  const openDirectory = async (kind: "data" | "backups") => {
    try { await invoke("open_seqra_data_directory", { kind }); }
    catch (reason) { app.showToast(`无法打开目录：${String(reason)}`, "error"); }
  };
  const busy = running || restoring !== null || app.syncing;
  return (
    <section className="v2-panel-card v2-settings-section" aria-busy={busy}>
      <h3 className="v2-context-heading">数据与备份</h3>
      <div className="v2-settings-row">
        <div className="v2-settings-copy"><span className="v2-settings-label">自动每日备份</span><span className="v2-settings-detail">为本机数据保留一份可恢复的副本</span></div>
        <label className="v2-toggle">
          <input type="checkbox" aria-label="自动每日备份" disabled={busy} checked={autoBackup} onChange={event => toggleAuto(event.target.checked)} />
          <span className="v2-toggle-track" />
        </label>
      </div>
      <div className="v2-settings-row">
        <div className="v2-settings-copy"><span className="v2-settings-label">保留备份数量</span><span className="v2-settings-detail">可设置 1–60 份</span></div>
        <div className="v2-retention-stepper"><button type="button" aria-label="减少备份数量" disabled={busy || retention <= 1} onClick={() => changeRetention(retention - 1)}>−</button>
        <input className="v2-input v2-settings-port" type="number" aria-label="保留备份数量" disabled={busy} min={1} max={60} value={retention}
          onChange={event => changeRetention(Number(event.target.value))} />
        <button type="button" aria-label="增加备份数量" disabled={busy || retention >= 60} onClick={() => changeRetention(retention + 1)}>＋</button></div>
      </div>
      <div className="v2-settings-row v2-settings-actions">
        <span className="v2-settings-label">本机数据</span><span className="v2-settings-data-spacer" />
        <SecondaryButton onClick={() => void openDirectory("data")}>数据目录</SecondaryButton>
        <SecondaryButton onClick={() => void openDirectory("backups")}>备份目录</SecondaryButton>
      </div>
      <div className="v2-settings-row"><span className="v2-settings-detail">{backups.length ? `最近备份：${new Date(backups[0].createdAt).toLocaleString("zh-CN")}` : "还没有本机备份"}</span><span className="v2-settings-data-spacer" /><PrimaryButton onClick={() => void createBackup()} disabled={busy}>{running ? "备份中…" : "立即备份"}</PrimaryButton></div>
      {backupError ? <div className="v2-settings-native-error" role="alert">{backupError}<button type="button" onClick={() => void refresh()} disabled={busy}>重试</button></div> : null}
      {backups.length > 0 ? (
        <div className="v2-backup-list">
          {backups.slice(0, 10).map(backup => (
            <div key={backup.path} className="v2-backup-row">
              <span className="v2-backup-name">{backup.fileName}</span>
              <span className="v2-backup-meta">{new Date(backup.createdAt).toLocaleString("zh-CN")} · {(backup.fileSize / 1024).toFixed(0)} KB</span>
              <SecondaryButton height={24} onClick={() => setPendingRestore(backup)} disabled={busy}>{restoring === backup.path ? "恢复中…" : "恢复"}</SecondaryButton>
            </div>
          ))}
        </div>
      ) : null}
      {pendingRestore ? <ConfirmDialog title="恢复备份" message={`确认用「${pendingRestore.fileName}」恢复？恢复前会自动保存当前数据的安全备份。恢复后当前撤销历史会清空。`} confirmLabel="恢复备份" onCancel={() => setPendingRestore(null)} onConfirm={() => void restore(pendingRestore)} /> : null}
    </section>
  );
}
