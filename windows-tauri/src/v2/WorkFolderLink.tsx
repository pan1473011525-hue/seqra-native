import { useEffect, useState } from "react";
import type { CSSProperties } from "react";
import { Folder, Copy } from "lucide-react";
import { invoke } from "@tauri-apps/api/core";
import { open } from "@tauri-apps/plugin-dialog";
import { useApp } from "./store";

// Local-only folder association, never included in sync payloads.
export function WorkFolderLink(props: { taskId: string }) {
  const app = useApp();
  const [folder, setFolder] = useState<string | null>(null);
  useEffect(() => {
    let cancelled = false;
    invoke<string | null>("get_task_folder_link", { taskId: props.taskId })
      .then(path => { if (!cancelled) setFolder(path); })
      .catch(() => { if (!cancelled) setFolder(null); });
    return () => { cancelled = true; };
  }, [props.taskId]);

  const chooseFolder = async () => {
    try {
      const selected = await open({ directory: true, title: "选择任务工作文件夹" });
      if (!selected) return;
      await invoke("set_task_folder_link", { taskId: props.taskId, folderPath: selected });
      setFolder(selected);
      app.showToast("已关联工作文件夹");
    } catch (err) {
      app.showToast(`选择文件夹失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  };

  const removeLink = async () => {
    try {
      await invoke("remove_task_folder_link", { taskId: props.taskId });
      setFolder(null);
      app.showToast("已移除工作文件夹链接");
    } catch (err) {
      app.showToast(`移除链接失败: ${err instanceof Error ? err.message : String(err)}`, "error");
    }
  };

  const copyPath = async () => {
    if (!folder) return;
    try {
      await navigator.clipboard.writeText(folder);
      app.showToast("已复制文件夹路径");
    } catch {
      app.showToast("复制失败，请手动复制路径", "error");
    }
  };

  const btnStyle: CSSProperties = { fontSize: 11, padding: "4px 8px", borderRadius: 6, border: "1px solid var(--field-stroke)", background: "var(--field-background)", color: "var(--text-secondary)", cursor: "pointer", lineHeight: 1.5 };
  const btnStrong: CSSProperties = { ...btnStyle, color: "var(--accent)", borderColor: "color-mix(in srgb, var(--accent) 40%, transparent)", background: "var(--accent-soft)" };
  const btnDanger: CSSProperties = { ...btnStyle, color: "var(--danger)", borderColor: "color-mix(in srgb, var(--danger) 45%, transparent)" };

  return (
    <div className="v2-panel-card">
      <div className="v2-meta-row">
        <span className="v2-meta-icon"><Folder size={13} /></span>
        <span className="v2-meta-label">工作文件夹</span>
        <span style={{ marginLeft: "auto", fontSize: 10, color: "var(--text-tertiary)" }}>{folder ? "已关联" : "未关联"}</span>
      </div>
      {folder ? (
        <>
          <div style={{ fontSize: 10, color: "var(--text-secondary)", wordBreak: "break-all", lineHeight: 1.6 }} title={folder}>{folder}</div>
          <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
            <button type="button" style={btnStrong} onClick={() => void invoke("open_task_folder", { taskId: props.taskId }).catch(err => app.showToast(`打开失败: ${String(err)}`, "error"))}>打开文件夹</button>
            <button type="button" style={btnStyle} onClick={copyPath}><Copy size={11} style={{ verticalAlign: -1, marginRight: 3 }} />复制路径</button>
            <button type="button" style={btnStyle} onClick={chooseFolder}>重新链接</button>
            <button type="button" style={btnDanger} onClick={removeLink}>移除</button>
          </div>
        </>
      ) : (
        <button type="button" style={btnStrong} onClick={chooseFolder}>选择文件夹</button>
      )}
      <div style={{ fontSize: 10, color: "var(--text-tertiary)", lineHeight: 1.5 }}>工作文件夹只保存在本机，不会同步到其他设备；可在资源管理器中打开。</div>
    </div>
  );
}
