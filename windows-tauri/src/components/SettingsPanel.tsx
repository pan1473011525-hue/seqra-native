import { useEffect, useMemo, useState } from "react";
import { Archive, ChevronLeft, Database, FolderSync, Info, Monitor, RefreshCw, Server, SlidersHorizontal, Wifi } from "lucide-react";
import { QRCodeCanvas } from "qrcode.react";
import { localLanServerService, localNetworkService } from "../services/localNetworkService";
import { lanSyncService } from "../services/lanSyncService";
import type { BackupInfo, LanPairingInfo, LanSyncConfig, LanSyncHealth, LocalLanServerStatus, LocalNetworkInfo, SyncOverview, TaskSyncConflict, ThemeMode } from "../types";

type SettingsTab = "通用" | "任务" | "数据" | "备份" | "同步" | "关于";
const themeOptions: { value: ThemeMode; label: string }[] = [
  { value: "system", label: "跟随系统" },
  { value: "light", label: "浅色" },
  { value: "dark", label: "深色" },
];

const tabs: { value: SettingsTab; icon: typeof Monitor }[] = [
  { value: "通用", icon: Monitor },
  { value: "任务", icon: SlidersHorizontal },
  { value: "数据", icon: Database },
  { value: "备份", icon: Archive },
  { value: "同步", icon: FolderSync },
  { value: "关于", icon: Info },
];

export function SettingsPanel(props: {
  onClose: () => void;
  onExport: () => Promise<void>;
  onImport: () => Promise<void>;
  onCreateBackup: () => Promise<BackupInfo | null>;
  onListBackups: () => Promise<BackupInfo[] | null>;
  onRestoreBackup: (backup: BackupInfo) => Promise<boolean>;
  themeMode: ThemeMode;
  onThemeModeChange: (mode: ThemeMode) => void;
  initialLanSyncConfig: LanSyncConfig;
  onSaveLanSyncConfig: (config: LanSyncConfig) => LanSyncConfig;
  onTestLanSync: (config: LanSyncConfig) => Promise<LanSyncHealth | null>;
  onPullLanSync: (config: LanSyncConfig) => Promise<string | null>;
  onPushLanSync: (config: LanSyncConfig) => Promise<string | null>;
  syncOverview: SyncOverview;
  syncConflicts: TaskSyncConflict[];
  onResolveSyncConflict: (conflict: TaskSyncConflict, choice: "local" | "server") => Promise<void>;
}) {
  const [activeTab, setActiveTab] = useState<SettingsTab>("通用");
  const [backups, setBackups] = useState<BackupInfo[] | null>(null);
  const [backupLoading, setBackupLoading] = useState(false);
  const [restoreTarget, setRestoreTarget] = useState<BackupInfo | null>(null);
  const [restoreLoading, setRestoreLoading] = useState(false);
  const [lanConfig, setLanConfig] = useState<LanSyncConfig>(props.initialLanSyncConfig);
  const [lanHealth, setLanHealth] = useState<LanSyncHealth | null>(null);
  const [lanStatus, setLanStatus] = useState("尚未测试连接");
  const [lanLoading, setLanLoading] = useState<"test" | "pull" | "push" | "resolve" | null>(null);
  const [localNetwork, setLocalNetwork] = useState<LocalNetworkInfo | null>(null);
  const [localServer, setLocalServer] = useState<LocalLanServerStatus | null>(null);
  const [lanServiceError, setLanServiceError] = useState<string | null>(null);
  const [pairing, setPairing] = useState<LanPairingInfo | null>(null);
  const [lanServiceLoading, setLanServiceLoading] = useState<"start" | "stop" | "refresh" | "pair" | null>(null);

  useEffect(() => {
    function handleKeyDown(event: KeyboardEvent) {
      if (event.key === "Escape") props.onClose();
    }
    window.addEventListener("keydown", handleKeyDown);
    return () => window.removeEventListener("keydown", handleKeyDown);
  }, [props]);

  useEffect(() => {
    if (activeTab !== "同步") return;
    void refreshLocalNetwork();
  }, [activeTab]);

  async function refreshBackups() {
    setBackupLoading(true);
    const list = await props.onListBackups();
    if (list) setBackups(list);
    setBackupLoading(false);
  }

  async function createBackup() {
    const info = await props.onCreateBackup();
    if (!info) return;
    const list = await props.onListBackups();
    setBackups(list ?? [info]);
  }

  async function confirmRestore() {
    if (!restoreTarget) return;
    setRestoreLoading(true);
    const restored = await props.onRestoreBackup(restoreTarget);
    if (restored) {
      const list = await props.onListBackups();
      if (list) setBackups(list);
      setRestoreTarget(null);
    }
    setRestoreLoading(false);
  }

  function saveLanConfig() {
    const saved = props.onSaveLanSyncConfig(lanConfig);
    setLanConfig(saved);
    setLanStatus("已保存服务器地址");
  }

  async function testLanConnection() {
    setLanLoading("test");
    const health = await props.onTestLanSync(lanConfig);
    setLanHealth(health);
    setLanStatus(health ? `连接成功，schema ${health.schemaVersion ?? "unknown"}` : "连接失败");
    setLanLoading(null);
  }

  async function pullLanTasks() {
    setLanLoading("pull");
    const message = await props.onPullLanSync(lanConfig);
    if (message) setLanStatus(message);
    setLanLoading(null);
  }

  async function pushLanTasks() {
    setLanLoading("push");
    const message = await props.onPushLanSync(lanConfig);
    if (message) setLanStatus(message);
    setLanLoading(null);
  }

  async function resolveConflict(conflict: TaskSyncConflict, choice: "local" | "server") {
    setLanLoading("resolve");
    await props.onResolveSyncConflict(conflict, choice);
    setLanLoading(null);
  }

  function configFromNetwork(network: LocalNetworkInfo): LanSyncConfig {
    return { host: network.address, port: String(network.port) };
  }

  async function refreshLocalNetwork() {
    setLanServiceLoading("refresh");
    setLanServiceError(null);
    setLanStatus("正在刷新局域网服务…");
    try {
      const [network, status] = await Promise.all([
        localNetworkService.discover(),
        localLanServerService.status(),
      ]);
      setLocalNetwork(network);
      setLocalServer(status);
      if (status.running) {
        const config = props.onSaveLanSyncConfig(configFromNetwork(network));
        setLanConfig(config);
        setLanStatus(status.message);
      }
    } catch (error) {
      console.error("[LAN] refreshLocalNetwork failed:", error);
      const detail = error instanceof Error ? error.message : String(error);
      setLanServiceError(detail);
      setLanStatus(`刷新失败: ${detail}`);
      setLocalServer(null);
    } finally {
      setLanServiceLoading(null);
    }
  }

  async function startLocalServer() {
    setLanServiceLoading("start");
    setLanServiceError(null);
    setLanStatus("正在启动局域网同步服务…");
    try {
      const network = await localNetworkService.discover();
      setLocalNetwork(network);
      const config = props.onSaveLanSyncConfig(configFromNetwork(network));
      setLanConfig(config);
      await localLanServerService.start();
      const health = await waitForLocalHealth({ host: "127.0.0.1", port: String(network.port) });
      setLanHealth(health);
      setLocalServer({ running: true, port: network.port, message: "局域网同步服务运行中" });
      setLanStatus(`同步服务运行中：${network.resolvedServerUrl}`);
    } catch (error) {
      console.error("[LAN] startLocalServer failed:", error);
      const detail = error instanceof Error ? error.message : String(error);
      setLanServiceError(detail);
      setLocalServer({ running: false, port: 3100, message: "局域网同步服务未启动" });
      setLanStatus(`启动失败: ${detail}`);
    } finally {
      setLanServiceLoading(null);
    }
  }

  async function stopLocalServer() {
    setLanServiceLoading("stop");
    try {
      const status = await localLanServerService.stop();
      setLocalServer(status);
      setPairing(null);
      setLanHealth(null);
      setLanStatus(status.message);
    } catch (error) {
      setLanStatus(error instanceof Error ? error.message : "无法停止同步服务");
    } finally {
      setLanServiceLoading(null);
    }
  }

  async function generatePairing() {
    console.log("[LAN QR] generatePairing called, localNetwork:", localNetwork, "localServer:", localServer);
    if (!localNetwork) {
      await refreshLocalNetwork();
      return;
    }
    setLanServiceLoading("pair");
    try {
      if (!localServer?.running) await startLocalServer();
      const current = await localLanServerService.status();
      if (!current.running) throw new Error("同步服务未运行，无法生成配对码");
      console.log("[LAN QR] ip:", localNetwork.address);
      console.log("[LAN QR] port:", localNetwork.port);
      console.log("[LAN QR] url:", localNetwork.resolvedServerUrl);
      const pairingInfo = await lanSyncService.generatePairing(
        `http://127.0.0.1:${localNetwork.port}`,
        localNetwork.resolvedServerUrl,
      );
      console.log("[LAN QR] payload:", pairingInfo.qrPayload);
      setPairing(pairingInfo);
      setLanStatus("配对码已生成，请用 iPhone 扫描二维码");
    } catch (error) {
      console.error("[LAN QR] generatePairing failed:", error);
      const detail = error instanceof Error ? error.message : String(error);
      setLanStatus(`生成配对码失败: ${detail}`);
    } finally {
      setLanServiceLoading(null);
    }
  }

  async function waitForLocalHealth(config: LanSyncConfig): Promise<LanSyncHealth> {
    let lastError: unknown;
    for (let attempt = 0; attempt < 8; attempt += 1) {
      try {
        return await lanSyncService.checkHealth(config);
      } catch (error) {
        lastError = error;
        await new Promise((resolve) => window.setTimeout(resolve, 350));
      }
    }
    throw lastError instanceof Error ? lastError : new Error("服务接口不可用");
  }

  const body = useMemo(() => {
    if (activeTab === "通用") {
      return (
        <SettingsSection title="通用">
          <InfoGrid items={[
            ["应用名称", "序格"],
            ["英文名", "Seqra"],
            ["版本", "1.5.1"],
            ["当前平台", "Windows"],
            ["外观模式", themeOptions.find((item) => item.value === props.themeMode)?.label ?? "跟随系统"],
          ]} />
          <div className="settings-control-group" aria-label="外观模式">
            {themeOptions.map((item) => (
              <button
                key={item.value}
                className={props.themeMode === item.value ? "selected" : ""}
                onClick={() => props.onThemeModeChange(item.value)}
              >
                {item.label}
              </button>
            ))}
          </div>
        </SettingsSection>
      );
    }
    if (activeTab === "任务") {
      return (
        <SettingsSection title="任务">
          <InfoGrid items={[
            ["默认密度", "默认"],
            ["排序方式", "使用顶部工具栏"],
            ["任务偏好", "更多任务偏好将在后续版本同步"],
          ]} />
        </SettingsSection>
      );
    }
    if (activeTab === "数据") {
      return (
        <SettingsSection title="数据">
          <p className="settings-copy">JSON 导入/导出仅包含任务和模块，适合轻量迁移；不包含今日任务、任务画布、同步状态和画布图片素材。完整备份请使用 SQLite 备份。</p>
          <div className="settings-actions">
            <button className="primary" onClick={props.onExport}>导出 JSON</button>
            <button onClick={props.onImport}>导入 JSON</button>
          </div>
        </SettingsSection>
      );
    }
    if (activeTab === "备份") {
      return (
        <SettingsSection title="备份">
          <p className="settings-copy">SQLite 备份会保存完整本地数据库，包括任务、模块、今日任务、任务画布和同步状态。画布图片素材按当前本地路径引用保存，请确保图片素材目录未被删除。恢复前会自动创建一份保护备份。</p>
          <div className="settings-actions">
            <button className="primary" onClick={createBackup}>创建备份</button>
            <button onClick={refreshBackups}>{backupLoading ? "读取中..." : "查看备份列表"}</button>
          </div>
          <BackupList backups={backups} onRestore={setRestoreTarget} restoreDisabled={restoreLoading} />
        </SettingsSection>
      );
    }
    if (activeTab === "同步") {
      return (
        <SettingsSection title="同步">
          <InfoGrid items={[
            ["LAN 同步", "手机同步"],
            ["服务器连接", lanStatus],
            ["服务版本", lanHealth?.version ?? "未连接"],
            ["最后同步", formatSyncTime(props.syncOverview.lastSyncTime)],
            ["同步结果", props.syncOverview.lastSyncResult ?? "尚未进行"],
            ["本次处理", props.syncOverview.lastSyncTime ? `${props.syncOverview.lastSyncCount} 项` : "—"],
            ["待同步", `${props.syncOverview.pendingCount} 项`],
            ["失败 / 冲突", `${props.syncOverview.failedCount} / ${props.syncOverview.conflictCount}`],
          ]} />
          <section className="settings-lan-card" aria-label="本机网络">
            <div className="settings-lan-card-title"><Wifi size={15} /><strong>本机网络</strong></div>
            <strong>{localNetwork?.address ?? (lanServiceError ? "无法获取局域网地址" : "正在获取局域网地址…")}</strong>
            <small>{localNetwork ? `${localNetwork.interfaceType === "wifi" ? "Wi-Fi" : "以太网"} · ${localNetwork.resolvedServerUrl}` : (lanServiceError ?? "请确认 iPhone 与电脑位于同一局域网")}</small>
          </section>
          <section className="settings-lan-card" aria-label="服务器连接">
            <div className="settings-lan-card-title"><Server size={15} /><strong>服务器连接</strong><span className={`settings-lan-status-dot ${localServer?.running ? "running" : ""}`} /></div>
            <strong>{localServer?.running ? "局域网同步服务运行中" : "局域网同步服务未启动"}</strong>
            <small>端口：{localNetwork?.port ?? 3100}</small>
            <div className="settings-actions">
              <button className="primary" onClick={startLocalServer} disabled={lanServiceLoading !== null || localServer?.running}>{lanServiceLoading === "start" ? "启动中..." : "启动服务"}</button>
              <button onClick={stopLocalServer} disabled={lanServiceLoading !== null || !localServer?.running}>{lanServiceLoading === "stop" ? "停止中..." : "停止服务"}</button>
              <button onClick={refreshLocalNetwork} disabled={lanServiceLoading !== null}><RefreshCw size={14} />刷新服务</button>
            </div>
            <p className={`settings-lan-feedback${lanServiceError ? " error" : ""}`} role={lanServiceError ? "alert" : "status"} aria-live="polite">
              {lanServiceError ? `启动失败：${lanServiceError}` : lanStatus}
            </p>
          </section>
          <section className="settings-lan-card" aria-label="配对码">
            <div className="settings-lan-card-title"><strong>配对码</strong></div>
            {pairing ? <div className="settings-pairing"><QRCodeCanvas value={pairing.qrPayload} size={132} level="Q" includeMargin /><div><strong>{pairing.pairingCode}</strong><small>有效至 {formatSyncTime(pairing.expiresAt)}</small></div></div> : <small>生成配对码后，用 iPhone 扫描二维码即可自动连接。</small>}
            <div className="settings-actions"><button className="primary" onClick={generatePairing} disabled={lanServiceLoading !== null}>{lanServiceLoading === "pair" ? "生成中..." : "生成配对码"}</button></div>
          </section>
          <div className="settings-actions">
            <button className="primary" onClick={pushLanTasks} disabled={lanLoading !== null}>{lanLoading === "push" ? "同步中..." : "立即同步"}</button>
            <button onClick={pullLanTasks} disabled={lanLoading !== null}>{lanLoading === "pull" ? "拉取中..." : "拉取任务"}</button>
          </div>
          <details className="settings-lan-advanced"><summary>高级设置</summary><div className="settings-lan-form"><label><span>服务器地址</span><input value={lanConfig.host} onChange={(event) => setLanConfig({ ...lanConfig, host: event.target.value })} placeholder="例如 192.168.3.174" /></label><label><span>端口</span><input value={lanConfig.port} onChange={(event) => setLanConfig({ ...lanConfig, port: event.target.value })} placeholder="3100" /></label></div><div className="settings-actions"><button onClick={saveLanConfig}>保存地址</button><button onClick={testLanConnection} disabled={lanLoading !== null}>{lanLoading === "test" ? "测试中..." : "测试连接"}</button></div></details>
          <SyncConflictList conflicts={props.syncConflicts} loading={lanLoading === "resolve"} onResolve={resolveConflict} />
          <p className="settings-copy">当前为手动 LAN 同步基础版，不做后台自动同步，不启用账号或云端依赖。</p>
        </SettingsSection>
      );
    }
    return (
      <SettingsSection title="关于">
        <InfoGrid items={[
            ["Seqra", "序格"],
            ["Version", "1.5.1"],
            ["Platform", "Windows"],
            ["Build", "Tauri"],
            ["数据模式", "本地 SQLite"],
            ["产品说明", "本地优先，无账号、无云端依赖"],
        ]} />
      </SettingsSection>
    );
  }, [activeTab, backupLoading, backups, lanConfig, lanHealth, lanLoading, lanServiceLoading, lanStatus, localNetwork, localServer, pairing, props, restoreLoading]);

  return (
    <div className="dialog-backdrop settings-backdrop" role="presentation">
      <section className="settings-panel" role="dialog" aria-modal="true" aria-label="设置">
        <header className="settings-header">
          <button type="button" className="subpage-back" aria-label="返回排期" onClick={props.onClose}><ChevronLeft size={16} />返回</button>
          <div>
            <h2>设置</h2>
            <p>序格 Windows 客户端</p>
          </div>
        </header>
        <div className="settings-layout">
          <nav className="settings-tabs" aria-label="设置分类">
            {tabs.map(({ value, icon: Icon }) => (
              <button key={value} className={activeTab === value ? "selected" : ""} onClick={() => setActiveTab(value)}>
                <Icon size={14} />
                <span>{value}</span>
              </button>
            ))}
          </nav>
          <div className="settings-content">{body}</div>
        </div>
      </section>
      {restoreTarget ? (
        <div className="settings-confirm-backdrop" role="presentation">
          <section className="settings-confirm" role="alertdialog" aria-modal="true" aria-label="恢复备份确认">
            <h3>恢复备份</h3>
            <p>恢复备份会用所选备份替换当前数据。恢复前会自动创建一份保护备份。是否继续？</p>
            <strong>{restoreTarget.file_name}</strong>
            <footer>
              <button type="button" onClick={() => setRestoreTarget(null)} disabled={restoreLoading}>取消</button>
              <button type="button" className="primary danger" onClick={confirmRestore} disabled={restoreLoading}>
                {restoreLoading ? "恢复中..." : "确认恢复"}
              </button>
            </footer>
          </section>
        </div>
      ) : null}
    </div>
  );
}

function SettingsSection({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <section className="settings-section">
      <h3>{title}</h3>
      {children}
    </section>
  );
}

function InfoGrid({ items }: { items: [string, string][] }) {
  return (
    <dl className="settings-info-grid">
      {items.map(([label, value]) => (
        <div key={label}>
          <dt>{label}</dt>
          <dd>{value}</dd>
        </div>
      ))}
    </dl>
  );
}

function SyncConflictList({ conflicts, loading, onResolve }: {
  conflicts: TaskSyncConflict[];
  loading: boolean;
  onResolve: (conflict: TaskSyncConflict, choice: "local" | "server") => void;
}) {
  if (conflicts.length === 0) return null;
  return (
    <section className="settings-sync-conflicts" aria-label="同步冲突">
      <div>
        <strong>发现数据冲突</strong>
        <span>本地版本不会被自动覆盖。</span>
      </div>
      <ul>
        {conflicts.map((conflict) => (
          <li key={conflict.id}>
            <div className="settings-sync-conflict-title">
              <strong>{conflict.localTask.title || "未命名任务"}</strong>
              <small>本地 v{conflict.localTask.version ?? "-"} / 服务器 v{conflict.serverTask?.version ?? conflict.serverVersion ?? "-"}</small>
            </div>
            <div className="settings-sync-conflict-actions">
              <button type="button" onClick={() => onResolve(conflict, "local")} disabled={loading}>保留本地</button>
              <button type="button" onClick={() => onResolve(conflict, "server")} disabled={loading || !conflict.serverTask} title={conflict.serverTask ? "使用服务器版本" : "请先拉取服务器版本"}>使用服务器版本</button>
            </div>
          </li>
        ))}
      </ul>
    </section>
  );
}

function formatSyncTime(value: string | null): string {
  if (!value) return "尚未进行";
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return value;
  const datePart = `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}-${String(date.getDate()).padStart(2, "0")}`;
  const timePart = `${String(date.getHours()).padStart(2, "0")}:${String(date.getMinutes()).padStart(2, "0")}`;
  return `${datePart} ${timePart}`;
}

function BackupList({ backups, onRestore, restoreDisabled }: { backups: BackupInfo[] | null; onRestore: (backup: BackupInfo) => void; restoreDisabled: boolean }) {
  if (!backups) {
    return <p className="settings-empty">点击“查看备份列表”读取本机备份。</p>;
  }
  if (backups.length === 0) {
    return <p className="settings-empty">暂无备份文件。</p>;
  }
  return (
    <ul className="settings-backup-list">
      {backups.map((backup) => (
        <li key={backup.path}>
          <span>
            <strong>{backup.file_name}</strong>
            <small>{formatBackupDate(backup.created_at)}</small>
          </span>
          <div className="settings-backup-actions">
            <em>{formatFileSize(backup.file_size)}</em>
            <button type="button" onClick={() => onRestore(backup)} disabled={restoreDisabled}>恢复</button>
          </div>
        </li>
      ))}
    </ul>
  );
}

function formatFileSize(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1048576) return `${(bytes / 1024).toFixed(0)} KB`;
  return `${(bytes / 1048576).toFixed(1)} MB`;
}

function formatBackupDate(value: string): string {
  if (!value) return "创建时间未知";
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return value;
  return date.toLocaleString("zh-CN", { hour12: false });
}
