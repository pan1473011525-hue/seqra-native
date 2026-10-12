import { useEffect, useState } from "react";
import { QRCodeSVG } from "qrcode.react";
import { invoke } from "@tauri-apps/api/core";
import { useApp } from "./store";
import { themePresets } from "./theme";
import { lanSyncService } from "../services/lanSyncService";
import { localLanServerService, localNetworkService } from "../services/localNetworkService";
import { getDeviceIdentity } from "../services/seqraRequest";
import type { LocalLanServerStatus } from "../types";
import { ConfirmDialog, PrimaryButton, SecondaryButton } from "./ui";

const autoBackupKey = "seqra.v2.autoBackup";
const backupRetentionKey = "seqra.v2.backupRetention";

export function SettingsPage() {
  const [category, setCategory] = useState("general");
  return (
    <div className="v2-page"><div className="v2-page-inner v2-settings">
      <div className="v2-settings-tabs" role="tablist" aria-label="设置分类">
        {[['general','外观与通用'],['sync','手机同步'],['data','数据与关于']].map(([id,label]) => <button key={id} role="tab" aria-selected={category === id} onClick={() => setCategory(id)}>{label}</button>)}
      </div>
      {category === "general" ? <><AppearanceSection /><TaskSection /></> : null}
      {category === "sync" ? <SyncSection /> : null}
      {category === "data" ? <><BackupSection /><section className="v2-panel-card v2-settings-section">
        <h3 className="v2-context-heading">关于</h3>
        <div className="v2-settings-row"><span className="v2-settings-label">序格 Seqra</span><span className="v2-settings-detail">2.8.0 · Windows</span></div>
      </section></> : null}
    </div></div>
  );
}

function AppearanceSection() {
  const app = useApp();
  const [reduceMotion, setReduceMotion] = useState(() => window.localStorage.getItem("seqra.v2.reduceMotion") === "true");
  const toggleReduceMotion = (enabled: boolean) => {
    setReduceMotion(enabled);
    window.localStorage.setItem("seqra.v2.reduceMotion", String(enabled));
    document.documentElement.dataset.reduceMotion = enabled ? "true" : "false";
  };
  return (
    <section className="v2-panel-card v2-settings-section">
      <h3 className="v2-context-heading">外观</h3>
      <div className="v2-preset-grid">
        {themePresets.map(preset => (
          <button key={preset.id} type="button"
            className={`v2-preset-card${app.theme.presetId === preset.id ? " selected" : ""}`}
            onClick={() => app.setTheme({ presetId: preset.id, accent: preset.accent, background: preset.background, foreground: preset.foreground })}>
            <span className="v2-preset-swatches">
              <span style={{ background: preset.accent }} /><span style={{ background: preset.background }} /><span style={{ background: preset.foreground }} />
            </span>
            <span className="v2-preset-name">{preset.name}</span>
          </button>
        ))}
      </div>
      <div className="v2-settings-row">
        <span className="v2-settings-label">减弱动效</span>
        <label className="v2-toggle">
          <input type="checkbox" checked={reduceMotion} onChange={event => toggleReduceMotion(event.target.checked)} />
          <span className="v2-toggle-track" />
        </label>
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
        <span className="v2-settings-label">默认负责人</span>
        <input className="v2-input v2-settings-input" value={app.defaultOwner} onChange={event => app.setDefaultOwner(event.target.value || "我")} />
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
    return Number.isFinite(parsed) && parsed >= 1 && parsed <= 60 ? parsed : 14;
  });
  const [backups, setBackups] = useState<BackupInfo[]>([]);
  const [running, setRunning] = useState(false);
  const [pendingRestore, setPendingRestore] = useState<BackupInfo | null>(null);
  const [restoring, setRestoring] = useState<string | null>(null);

  const refresh = () => { invoke<BackupInfo[]>("list_backups").then(rows => setBackups(rows.filter(row => row.fileName.startsWith("seqra-v2-")))).catch(() => undefined); };
  useEffect(() => { refresh(); }, []);

  const toggleAuto = (enabled: boolean) => {
    setAutoBackup(enabled);
    window.localStorage.setItem(autoBackupKey, String(enabled));
    if (enabled) invoke("run_daily_backup_if_needed", { retention }).then(refresh).catch(() => undefined);
  };
  const changeRetention = (value: number) => {
    const clamped = Math.min(60, Math.max(1, value || 14));
    setRetention(clamped);
    window.localStorage.setItem(backupRetentionKey, String(clamped));
  };
  const createBackup = async () => {
    setRunning(true);
    try {
      await invoke<BackupInfo>("create_manual_backup", { retention });
      app.showToast("已创建备份");
      refresh();
    } catch (err) {
      app.showToast(`备份失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    } finally { setRunning(false); }
  };
  const restore = async (backup: BackupInfo) => {
    setPendingRestore(null);
    setRestoring(backup.path);
    try {
      if (backup.fileName.startsWith("seqra-v2-")) {
        await invoke("restore_v2_backup", { backupPath: backup.path });
        await app.reload();
        app.showToast("已恢复备份");
      } else {
        await invoke("restore_sqlite_backup", { backupPath: backup.path });
        app.showToast("已恢复数据，请重启应用查看", "error");
      }
      refresh();
    } catch (err) {
      app.showToast(`恢复失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    } finally { setRestoring(null); }
  };

  return (
    <section className="v2-panel-card v2-settings-section">
      <h3 className="v2-context-heading">数据与备份</h3>
      <div className="v2-settings-row">
        <span className="v2-settings-label">自动每日备份</span>
        <label className="v2-toggle">
          <input type="checkbox" checked={autoBackup} onChange={event => toggleAuto(event.target.checked)} />
          <span className="v2-toggle-track" />
        </label>
      </div>
      <div className="v2-settings-row">
        <span className="v2-settings-label">保留备份数量</span>
        <input className="v2-input v2-settings-port" type="number" min={1} max={60} value={retention}
          onChange={event => changeRetention(Number(event.target.value))} />
        <span className="v2-settings-detail">1–60 份</span>
      </div>
      <div className="v2-settings-row v2-settings-actions">
        <PrimaryButton onClick={() => void createBackup()} disabled={running}>{running ? "备份中…" : "立即备份"}</PrimaryButton>
      </div>
      {backups.length > 0 ? (
        <div className="v2-backup-list">
          {backups.slice(0, 10).map(backup => (
            <div key={backup.path} className="v2-backup-row">
              <span className="v2-backup-name">{backup.fileName}</span>
              <span className="v2-backup-meta">{new Date(backup.createdAt).toLocaleString("zh-CN")} · {(backup.fileSize / 1024).toFixed(0)} KB</span>
              <SecondaryButton height={24} onClick={() => setPendingRestore(backup)} disabled={restoring !== null}>恢复</SecondaryButton>
            </div>
          ))}
        </div>
      ) : null}
      {pendingRestore ? <ConfirmDialog title="恢复备份" message={`确认用「${pendingRestore.fileName}」恢复？恢复前会自动保存当前数据的安全备份。`} confirmLabel="恢复备份" onCancel={() => setPendingRestore(null)} onConfirm={() => void restore(pendingRestore)} /> : null}
    </section>
  );
}

function SyncSection() {
  const app = useApp();
  const [host, setHost] = useState(app.lanConfig.host);
  const [port, setPort] = useState(app.lanConfig.port);
  const [pairCode, setPairCode] = useState("");
  const [pairing, setPairing] = useState(false);
  const [serverStatus, setServerStatus] = useState<LocalLanServerStatus | null>(null);
  const [networkUrl, setNetworkUrl] = useState<string | null>(null);
  const [qrPayload, setQrPayload] = useState<string | null>(null);
  const [pairingCode, setPairingCode] = useState<string | null>(null);
  const [testing, setTesting] = useState(false);

  useEffect(() => { localLanServerService.status().then(setServerStatus).catch(() => undefined); }, []);

  const save = () => { app.saveLanConfig({ host, port, deviceId: app.lanConfig.deviceId }); app.showToast("已保存 LAN 服务器地址"); };
  const test = async () => {
    setTesting(true);
    try {
      await lanSyncService.checkHealth({ host, port });
      app.saveLanConfig({ host, port, deviceId: app.lanConfig.deviceId });
      app.showToast("LAN 服务器连接成功");
    } catch (err) {
      app.showToast(`连接失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    } finally { setTesting(false); }
  };
  const pairRemote = async () => {
    if (!pairCode.trim()) { app.showToast("请输入配对码", "error"); return; }
    setPairing(true);
    try {
      const identity = await getDeviceIdentity();
      const result = await lanSyncService.pairWithCode({ host, port }, pairCode, identity.publicKeyRawBase64);
      app.saveLanConfig({ host, port, deviceId: result.deviceId });
      setPairCode("");
      app.showToast("配对成功，后续同步将使用设备签名");
    } catch (err) {
      app.showToast(`配对失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    } finally { setPairing(false); }
  };
  const toggleServer = async () => {
    try {
      if (serverStatus?.running) {
        setServerStatus(await localLanServerService.stop());
        setNetworkUrl(null);
        setQrPayload(null);
        setPairingCode(null);
      } else {
        const status = await localLanServerService.start();
        setServerStatus(status);
        const info = await localNetworkService.discover(3100);
        setNetworkUrl(info.resolvedServerUrl);
        const pairing = await lanSyncService.generatePairing(`http://127.0.0.1:3100`, info.resolvedServerUrl);
        setQrPayload(pairing.qrPayload);
        setPairingCode(pairing.pairingCode);
      }
    } catch (err) {
      app.showToast(`LAN 服务操作失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  };

  return (
    <section className="v2-panel-card v2-settings-section">
      <h3 className="v2-context-heading">手机同步</h3>
      <div className="v2-settings-row">
        <span className="v2-settings-label">服务器地址</span>
        <input className="v2-input v2-settings-input" placeholder="例如 192.168.1.10" value={host} onChange={event => setHost(event.target.value)} />
        <input className="v2-input v2-settings-port" value={port} onChange={event => setPort(event.target.value)} />
      </div>
      <div className="v2-settings-row v2-settings-actions">
        <SecondaryButton onClick={save}>保存地址</SecondaryButton>
        <SecondaryButton onClick={() => void test()} disabled={testing}>{testing ? "测试中…" : "测试连接"}</SecondaryButton>
        <PrimaryButton onClick={() => void app.syncPull()} disabled={app.syncing}>拉取</PrimaryButton>
        <PrimaryButton onClick={() => void app.syncPush()} disabled={app.syncing}>推送</PrimaryButton>
      </div>
      <div className="v2-settings-row">
        <span className="v2-settings-label">配对码</span>
        <input className="v2-input v2-settings-input v2-pair-code-input" placeholder="6 位配对码（由 Mac 端生成）" value={pairCode} onChange={event => setPairCode(event.target.value)} />
        <SecondaryButton onClick={() => void pairRemote()} disabled={pairing}>{pairing ? "配对中…" : "配对 Mac 端"}</SecondaryButton>
      </div>
      {app.lanConfig.deviceId ? (
        <div className="v2-settings-row"><span className="v2-settings-label">已配对</span><span className="v2-settings-detail">本机已注册为可信设备，同步请求使用设备签名</span></div>
      ) : null}
      <div className="v2-settings-row">
        <span className="v2-settings-label">本机 LAN 服务</span>
        <span className="v2-settings-detail">{serverStatus?.running ? `运行中 · 端口 ${serverStatus.port}` : "未运行"}</span>
        <SecondaryButton onClick={() => void toggleServer()}>{serverStatus?.running ? "停止服务" : "启动服务"}</SecondaryButton>
      </div>
      {serverStatus?.running && qrPayload ? (
        <div className="v2-settings-row v2-qr-row">
          <QRCodeSVG value={qrPayload} size={96} />
          <span className="v2-settings-detail">手机端 Seqra 扫码配对{pairingCode ? ` · 配对码 ${pairingCode}` : ""}（2 分钟内有效）</span>
        </div>
      ) : null}
      {app.lastSyncAt ? <div className="v2-settings-row"><span className="v2-settings-label">上次同步</span><span className="v2-settings-detail">{new Date(app.lastSyncAt).toLocaleString("zh-CN")}</span></div> : null}
      {app.syncConflicts.length > 0 ? (
        <div className="v2-sync-conflicts">
          <span className="v2-settings-label">待处理冲突（{app.syncConflicts.length}）</span>
          {app.syncConflicts.map((conflict, index) => (
            <div key={index} className="v2-sync-conflict-row">
              <span className="v2-sync-conflict-id">{conflict.entity} · {conflict.id ?? "未知"}</span>
              <span className="v2-sync-conflict-reason">{conflict.reason}</span>
              <SecondaryButton height={26} onClick={() => void app.acceptRemoteConflict(conflict)} disabled={!conflict.remote}>采用服务端版本</SecondaryButton>
            </div>
          ))}
        </div>
      ) : null}
    </section>
  );
}
