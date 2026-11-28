import { useEffect, useRef, useState } from "react";
import { buildLocalSummary, buildSummaryFacts, generateSummary, summaryError, summaryPlainText, workSummaryService, type SummaryHistoryEntry } from "../services/workSummary";
import { useApp } from "./store";
import { ConfirmDialog, PrimaryButton, SecondaryButton, Segmented, Sheet } from "./ui";
import { SummarySettings } from "./SummarySettings";
import "./summary.css";

interface Props { start: string; end: string; period: string; requestedID?: string; onOpenHistory: (entry: SummaryHistoryEntry) => void; }
export function WorkSummaryPanel({ start, end, period, requestedID, onOpenHistory }: Props) {
  const app = useApp();
  const [entries, setEntries] = useState<SummaryHistoryEntry[]>([]); const [selected, setSelected] = useState<SummaryHistoryEntry | null>(null);
  const [text, setText] = useState(""); const [concise, setConcise] = useState(false);
  const [loadingHistory, setLoadingHistory] = useState(true); const [busy, setBusy] = useState(false); const [error, setError] = useState("");
  const [saveState, setSaveState] = useState("已保存"); const [showHistory, setShowHistory] = useState(false); const [showSettings, setShowSettings] = useState(false);
  const [pendingDelete, setPendingDelete] = useState<SummaryHistoryEntry | null>(null);
  const controller = useRef<AbortController | null>(null); const mounted = useRef(true); const operationId = useRef(0); const savingRevision = useRef(0);
  const load = (entry: SummaryHistoryEntry | null) => { setSelected(entry); setText(entry?.saved.text ?? ""); setSaveState("已保存"); savingRevision.current++; };
  useEffect(() => {
    mounted.current = true; setLoadingHistory(true);
    void workSummaryService.history().then(history => {
      if (!mounted.current) return;
      setEntries(history);
      load(history.find(entry => entry.id === requestedID) ?? history.find(entry => entry.start === start && entry.end === end) ?? null);
    }).catch(value => { if (mounted.current) setError(summaryError(value)); }).finally(() => { if (mounted.current) setLoadingHistory(false); });
    return () => { mounted.current = false; controller.current?.abort(); operationId.current++; };
  }, [start, end, requestedID]);
  const saveEdit = async (entry: SummaryHistoryEntry, value: string) => {
    const revision = ++savingRevision.current; setSaveState("保存中…");
    try {
      await workSummaryService.edit(entry.id, value);
      if (!mounted.current) return;
      setEntries(history => history.map(item => item.id === entry.id ? { ...item, saved: { ...item.saved, text: value }, updatedAt: new Date().toISOString() } : item));
      if (revision === savingRevision.current) setSaveState("已保存");
    } catch (failure) { if (mounted.current && revision === savingRevision.current) { setSaveState("保存失败"); setError(`正文保存失败：${summaryError(failure)}。可重试保存，当前文字仍保留。`); } }
  };
  const append = async (entry: SummaryHistoryEntry, token: number) => {
    // Persist the version before displaying success. Failure retains the previous
    // version and never silently replaces it with an unsaved model response.
    await workSummaryService.add(entry);
    if (!mounted.current || token !== operationId.current) return;
    setEntries(history => [entry, ...history]); load(entry); setError("");
  };
  const generate = async (intelligent: boolean) => {
    if (busy || loadingHistory || controller.current) return;
    setBusy(true); setError("");
    const abort = new AbortController(); controller.current = abort; const token = ++operationId.current;
    try {
      if (intelligent) {
        const settings = await workSummaryService.settings(); abort.signal.throwIfAborted();
        if (!settings.hasKey) { if (mounted.current) setShowSettings(true); return; }
      }
      const data = structuredClone(app.data); const activities = await workSummaryService.activities(); abort.signal.throwIfAborted();
      const facts = buildSummaryFacts(data, activities, start, end);
      const summary = intelligent ? await generateSummary(facts, period, concise, messages => workSummaryService.completion(messages, abort.signal), abort.signal) : null;
      abort.signal.throwIfAborted();
      const now = new Date().toISOString();
      await append({ id: crypto.randomUUID(), period, start, end, createdAt: now, updatedAt: now, source: intelligent ? "智能" : "本地", concise,
        saved: { text: summary ? summaryPlainText(summary) : buildLocalSummary(data, activities, start, end), facts, summary } }, token);
    } catch (value) {
      if (mounted.current && token === operationId.current) setError(abort.signal.aborted ? "生成已取消，原有总结已保留。" : summaryError(value));
    } finally { if (mounted.current && token === operationId.current) setBusy(false); if (controller.current === abort) controller.current = null; }
  };
  const copy = async () => { try { await navigator.clipboard.writeText(`${selected?.period ?? period}\n\n${text}`); app.showToast("已复制总结"); } catch { setError("复制失败，请选中正文后按 Ctrl+C。"); } };
  const remove = async (entry: SummaryHistoryEntry) => {
    setPendingDelete(null);
    try {
      await workSummaryService.remove(entry.id);
      const next = entries.filter(item => item.id !== entry.id); setEntries(next);
      if (selected?.id === entry.id) load(next.find(item => item.start === start && item.end === end) ?? null);
    } catch (value) { setError(`删除失败：${summaryError(value)}`); }
  };
  return <div className="v2-summary-panel">
    <div className="v2-summary-toolbar"><Segmented options={[{ value: "concise", label: "精简" }, { value: "standard", label: "标准" }]} value={concise ? "concise" : "standard"} onChange={value => setConcise(value === "concise")} />
      <div className="v2-summary-actions"><SecondaryButton onClick={() => setShowHistory(true)} disabled={busy || loadingHistory || saveState === "保存中…"}>历史总结</SecondaryButton><SecondaryButton onClick={() => void copy()} disabled={!text}>复制</SecondaryButton><SecondaryButton onClick={() => setShowSettings(true)} disabled={busy}>模型设置</SecondaryButton></div>
    </div>
    {busy ? <p className="v2-summary-hint" role="status">正在整理本周期的任务、子任务与变化记录…</p> : null}
    {error ? <div className="v2-summary-error" role="alert">{error}{saveState === "保存失败" && selected ? <SecondaryButton onClick={() => void saveEdit(selected, text)}>重试保存</SecondaryButton> : null}</div> : null}
    <div className="v2-panel-card v2-summary-paper">
      <div className="v2-summary-paper-heading"><h3>{selected?.period ?? period}</h3>{selected ? <span className="v2-summary-save-state" role="status">{saveState}</span> : null}</div>
      {selected ? <textarea className="v2-summary-editor" aria-label="工作总结正文" value={text} readOnly={busy} onChange={event => { const value = event.target.value; setText(value); void saveEdit(selected, value); }} style={{ height: "auto" }} ref={element => { if (element) { element.style.height = "auto"; element.style.height = `${Math.max(260, element.scrollHeight)}px`; } }} />
        : <p className="v2-summary-placeholder">{loadingHistory ? "正在读取历史总结…" : busy ? "正在整理工作总结…" : "还没有这段时间的总结。生成本地摘要，或使用已配置的模型整理工作总结。"}</p>}
    </div>
    {selected ? <p className="v2-summary-hint">{new Date(selected.createdAt).toLocaleString("zh-CN")} · {selected.concise ? "精简版" : "标准版"} · {selected.source} · 点击正文编辑</p> : null}
    <div className="v2-summary-actions v2-summary-generation"><SecondaryButton onClick={() => void generate(false)} disabled={busy || loadingHistory}>生成本地摘要</SecondaryButton>{busy ? <SecondaryButton onClick={() => controller.current?.abort()}>取消生成</SecondaryButton> : <PrimaryButton onClick={() => void generate(true)} disabled={loadingHistory}>{selected ? "重新生成智能总结" : "生成智能总结"}</PrimaryButton>}</div>
    {showSettings ? <Sheet title="工作总结模型" onClose={() => setShowSettings(false)} width={600}><SummarySettings /></Sheet> : null}
    {showHistory ? <SummaryHistorySheet entries={entries} onClose={() => setShowHistory(false)} onOpen={entry => {
      setShowHistory(false);
      if (entry.start === start && entry.end === end) load(entry); else onOpenHistory(entry);
    }} onDelete={setPendingDelete} /> : null}
    {pendingDelete ? <ConfirmDialog title="删除历史总结" message={`删除“${pendingDelete.period}”的这一版本？此操作不能撤销，任务数据会保留。`} confirmLabel="删除这一版本" danger onCancel={() => setPendingDelete(null)} onConfirm={() => void remove(pendingDelete)} /> : null}
  </div>;
}
function SummaryHistorySheet({ entries, onClose, onOpen, onDelete }: { entries: SummaryHistoryEntry[]; onClose: () => void; onOpen: (entry: SummaryHistoryEntry) => void; onDelete: (entry: SummaryHistoryEntry) => void }) {
  const [query, setQuery] = useState(""); const [kind, setKind] = useState("全部"); const [selectedID, setSelectedID] = useState(entries[0]?.id);
  const entryKind = (entry: SummaryHistoryEntry) => { const days = (new Date(entry.end).getTime() - new Date(entry.start).getTime()) / 86400000; return days < 9 ? "周" : days < 35 ? "月" : "季度"; };
  const filtered = entries.filter(entry => (kind === "全部" || entryKind(entry) === kind) && `${entry.period} ${entry.start} ${entry.saved.text}`.toLocaleLowerCase().includes(query.toLocaleLowerCase()));
  const selected = filtered.find(entry => entry.id === selectedID) ?? filtered[0];
  return <Sheet title="历史总结" onClose={onClose} width={920}>
    <div className="v2-summary-history-controls"><Segmented options={["全部", "周", "月", "季度"].map(value => ({ value, label: value }))} value={kind} onChange={setKind} /><input className="v2-input" aria-label="搜索历史总结" placeholder="输入日期或总结内容" value={query} onChange={event => setQuery(event.target.value)} /></div>
    {!filtered.length ? <div className="v2-panel-empty">暂无历史总结</div> : <div className="v2-summary-history-grid">
      <div className="v2-summary-history-list" role="list" aria-label="总结版本">{filtered.map(entry => <button key={entry.id} type="button" className={`v2-summary-history-item${selected?.id === entry.id ? " selected" : ""}`} onClick={() => setSelectedID(entry.id)}><strong>{entry.period}</strong><span>{new Date(entry.createdAt).toLocaleString("zh-CN")} · {entry.concise ? "精简版" : "标准版"} · {entry.source}</span></button>)}</div>
      {selected ? <div className="v2-summary-history-preview"><h3>{selected.period}</h3><p className="v2-summary-hint">{selected.start} — {selected.end}</p><pre>{selected.saved.text}</pre><div className="v2-summary-actions"><SecondaryButton danger onClick={() => onDelete(selected)}>删除版本</SecondaryButton><PrimaryButton onClick={() => onOpen(selected)}>打开编辑</PrimaryButton></div></div> : null}
    </div>}
  </Sheet>;
}
