import { useEffect, useRef, useState } from "react";
import { invoke } from "@tauri-apps/api/core";
import { useApp } from "./store";

export interface DesktopPreferences {
  launchAtLogin: boolean;
  closeAction: "hide" | "quit";
  restoreWindowState: boolean;
}

export function DesktopSettings() {
  const app = useApp();
  const [preferences, setPreferences] = useState<DesktopPreferences | null>(null);
  const [error, setError] = useState("");
  const [saving, setSaving] = useState(false);
  const saveLock = useRef(false);
  const [reduceMotion, setReduceMotion] = useState(() => window.localStorage.getItem("seqra.v2.reduceMotion") === "true");
  const load = () => {
    setError("");
    invoke<DesktopPreferences>("load_desktop_preferences")
      .then(value => {
        if (!value || !["hide", "quit"].includes(value.closeAction)) throw new Error("窗口设置未能读取");
        setPreferences(value);
      })
      .catch(reason => setError(String(reason)));
  };
  useEffect(load, []);
  const update = async (patch: Partial<DesktopPreferences>) => {
    if (!preferences || saveLock.current) return;
    saveLock.current = true;
    setSaving(true);
    try {
      const saved = await invoke<DesktopPreferences>("save_desktop_preferences", { preferences: { ...preferences, ...patch } });
      setPreferences(saved);
      setError("");
    } catch (reason) {
      app.showToast(`设置未保存：${String(reason)}`, "error");
    } finally { saveLock.current = false; setSaving(false); }
  };
  const toggleMotion = (enabled: boolean) => {
    window.localStorage.setItem("seqra.v2.reduceMotion", String(enabled));
    document.documentElement.dataset.reduceMotion = enabled ? "true" : "false";
    setReduceMotion(enabled);
  };
  return <>
    <section className="v2-panel-card v2-settings-section v2-desktop-settings" aria-busy={saving}>
      <h3 className="v2-context-heading">通用</h3>
      {error ? <div role="alert" className="v2-settings-native-error">无法读取窗口设置：{error}<button type="button" onClick={load}>重试</button></div> : null}
      {!preferences && !error ? <p className="v2-settings-detail" role="status">正在读取窗口设置…</p> : null}
      <div className="v2-settings-row">
        <div className="v2-settings-copy"><span className="v2-settings-label">开机自启动</span><span className="v2-settings-detail">登录 Windows 后自动运行序格</span></div>
        <label className="v2-toggle"><input aria-label="开机自启动" type="checkbox" checked={preferences?.launchAtLogin ?? false} disabled={!preferences || saving} onChange={event => void update({ launchAtLogin: event.target.checked })} /><span className="v2-toggle-track" /></label>
      </div>
      <div className="v2-settings-row">
        <div className="v2-settings-copy"><span className="v2-settings-label">恢复窗口位置</span><span className="v2-settings-detail">启动时恢复上次使用的位置与大小</span></div>
        <label className="v2-toggle"><input aria-label="恢复窗口位置" type="checkbox" checked={preferences?.restoreWindowState ?? false} disabled={!preferences || saving} onChange={event => void update({ restoreWindowState: event.target.checked })} /><span className="v2-toggle-track" /></label>
      </div>
      <div className="v2-settings-row">
        <div className="v2-settings-copy"><span className="v2-settings-label">减弱动效</span><span className="v2-settings-detail">减少翻转与位移动画，保留柔和淡入淡出</span></div>
        <label className="v2-toggle"><input aria-label="减弱动效" type="checkbox" checked={reduceMotion} onChange={event => toggleMotion(event.target.checked)} /><span className="v2-toggle-track" /></label>
      </div>
    </section>
    <section className="v2-panel-card v2-settings-section v2-desktop-settings">
      <h3 className="v2-context-heading">窗口</h3>
      <div className="v2-settings-row">
        <div className="v2-settings-copy"><span className="v2-settings-label">点击窗口关闭按钮</span><span className="v2-settings-detail">{preferences?.closeAction === "quit" ? "关闭主窗口后退出序格" : "隐藏主窗口，可从通知区域图标或再次打开应用唤起"}</span></div>
        <div className="v2-settings-segmented" role="group" aria-label="点击窗口关闭按钮">
          <button type="button" aria-pressed={preferences?.closeAction === "hide"} disabled={!preferences || saving} onClick={() => void update({ closeAction: "hide" })}>隐藏窗口</button>
          <button type="button" aria-pressed={preferences?.closeAction === "quit"} disabled={!preferences || saving} onClick={() => void update({ closeAction: "quit" })}>退出应用</button>
        </div>
      </div>
    </section>
  </>;
}
