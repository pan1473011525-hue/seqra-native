import { useEffect, useState } from "react";
import { QRCodeSVG } from "qrcode.react";
import { useApp } from "./store";
import { themePresets, type ThemeSetting } from "./theme";
import { lanSyncService } from "../services/lanSyncService";
import { localLanServerService, localNetworkService } from "../services/localNetworkService";
import type { LocalLanServerStatus } from "../types";
import { PrimaryButton, SecondaryButton } from "./ui";

export function SettingsPage() {
  const app = useApp();
  return (
    <div className="v2-page"><div className="v2-page-inner v2-settings">
      <AppearanceSection />
      <TaskSection />
      <SyncSection />
      <section className="v2-panel-card v2-settings-section">
        <h3 className="v2-context-heading">关于</h3>
        <div className="v2-settings-row"><span className="v2-settings-label">序格 Seqra</span><span className="v2-settings-detail">Windows 2.0 · 与 macOS 2.0 同一产品标准</span></div>
      </section>
    </div></div>
  );
}

function AppearanceSection() {
  const app = useApp();
  const [draft, setDraft] = useState<ThemeSetting>(app.theme);
  useEffect(() => setDraft(app.theme), [app.theme]);

  const update = (patch: Partial<ThemeSetting>) => {
    const next = { ...draft, ...patch, presetId: patch.presetId ?? "custom" };
    setDraft(next);
    app.setTheme(next);
  };
  const hexField = (key: "accent" | "background" | "foreground", label: string) => (
    <div className="v2-color-slot">
      <span className="v2-color-dot" style={{ background: draft[key] }} />
      <span className="v2-color-name">{label}</span>
      <input className="v2-input v2-hex-input" value={draft[key]}
        onChange={event => {
          const value = event.target.value;
          setDraft(current => ({ ...current, [key]: value }));
          if (/^#[0-9a-fA-F]{6}$/.test(value)) app.setTheme({ ...draft, [key]: value, presetId: "custom" });
        }} />
      <input type="color" className="v2-color-picker" value={draft[key]} onChange={event => update({ [key]: event.target.value })} />
    </div>
  );

  return (
    <section className="v2-panel-card v2-settings-section">
      <h3 className="v2-context-heading">外观</h3>
      <div className="v2-preset-grid">
        {themePresets.map(preset => (
          <button key={preset.id} type="button"
            className={`v2-preset-card${draft.presetId === preset.id ? " selected" : ""}`}
            onClick={() => update({ accent: preset.accent, background: preset.background, foreground: preset.foreground, presetId: preset.id })}>
            <span className="v2-preset-swatches">
              <span style={{ background: preset.accent }} /><span style={{ background: preset.background }} /><span style={{ background: preset.foreground }} />
            </span>
            <span className="v2-preset-name">{preset.name}</span>
          </button>
        ))}
      </div>
      {hexField("accent", "主题色")}
      {hexField("background", "背景色")}
      {hexField("foreground", "前景色")}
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

function SyncSection() {
  const app = useApp();
  const [host, setHost] = useState(app.lanConfig.host);
  const [port, setPort] = useState(app.lanConfig.port);
  const [serverStatus, setServerStatus] = useState<LocalLanServerStatus | null>(null);
  const [networkUrl, setNetworkUrl] = useState<string | null>(null);
  const [testing, setTesting] = useState(false);

  useEffect(() => { localLanServerService.status().then(setServerStatus).catch(() => undefined); }, []);

  const save = () => { app.saveLanConfig({ host, port }); app.showToast("已保存 LAN 服务器地址"); };
  const test = async () => {
    setTesting(true);
    try {
      const config = app.lanConfig;
      await lanSyncService.checkHealth({ host, port });
      app.saveLanConfig({ host, port });
      app.showToast("LAN 服务器连接成功");
      void config;
    } catch (err) {
      app.showToast(`连接失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    } finally { setTesting(false); }
  };
  const toggleServer = async () => {
    try {
      if (serverStatus?.running) {
        setServerStatus(await localLanServerService.stop());
        setNetworkUrl(null);
      } else {
        const status = await localLanServerService.start();
        setServerStatus(status);
        const info = await localNetworkService.discover(3100);
        setNetworkUrl(info.resolvedServerUrl);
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
        <span className="v2-settings-label">本机 LAN 服务</span>
        <span className="v2-settings-detail">{serverStatus?.running ? `运行中 · 端口 ${serverStatus.port}` : "未运行"}</span>
        <SecondaryButton onClick={() => void toggleServer()}>{serverStatus?.running ? "停止服务" : "启动服务"}</SecondaryButton>
      </div>
      {serverStatus?.running && networkUrl ? (
        <div className="v2-settings-row v2-qr-row">
          <QRCodeSVG value={networkUrl} size={96} />
          <span className="v2-settings-detail">手机端 Seqra 扫码或输入地址连接：{networkUrl}</span>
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
