import { useEffect, useRef, useState } from "react";
import { defaultSummaryConfiguration, summaryError, workSummaryService, type SummaryConfiguration } from "../services/workSummary";
import { PrimaryButton, SecondaryButton, ConfirmDialog, Segmented } from "./ui";
import "./summary.css";

export function SummarySettings() {
  const [configuration, setConfiguration] = useState<SummaryConfiguration>(defaultSummaryConfiguration);
  const [key, setKey] = useState(""); const [hasKey, setHasKey] = useState(false);
  const [message, setMessage] = useState(""); const [error, setError] = useState(false);
  const [loading, setLoading] = useState(true); const [busy, setBusy] = useState(false); const [deleteKey, setDeleteKey] = useState(false);
  const controller = useRef<AbortController | null>(null); const mounted = useRef(true);
  useEffect(() => {
    mounted.current = true;
    void workSummaryService.settings().then(value => { if (mounted.current) { setConfiguration(value.configuration); setHasKey(value.hasKey); } }).catch(value => { if (mounted.current) { setMessage(summaryError(value)); setError(true); } }).finally(() => { if (mounted.current) setLoading(false); });
    return () => { mounted.current = false; controller.current?.abort(); };
  }, []);
  const change = (value: SummaryConfiguration) => { setConfiguration(value); setKey(""); setHasKey(false); setMessage(""); };
  const perform = async (test: boolean) => {
    if (busy || controller.current) return; setBusy(true); setMessage(""); setError(false);
    const operation = new AbortController(); controller.current = operation;
    try {
      const saved = await workSummaryService.saveSettings(configuration, key);
      if (!mounted.current) return;
      setConfiguration(saved.configuration); setKey(""); setHasKey(saved.hasKey);
      if (test) { await workSummaryService.completion([{ role: "user", content: "仅回复 OK" }], operation.signal); }
      if (mounted.current) setMessage(test ? "连接成功，模型已返回内容。" : "设置已保存，密钥已存入 Windows 凭据管理器。");
    } catch (value) { if (mounted.current) { setMessage(operation.signal.aborted ? "测试已取消。" : summaryError(value)); setError(!operation.signal.aborted); } }
    finally { if (mounted.current) setBusy(false); controller.current = null; }
  };
  return <section className="v2-panel-card v2-settings-section v2-summary-settings">
    <h3 className="v2-context-heading">模型服务</h3>
    <fieldset disabled={busy || loading}>
      <div className="v2-summary-provider" role="group" aria-label="接口模板"><Segmented value={configuration.endpoint === defaultSummaryConfiguration.endpoint ? "deepseek" : configuration.endpoint === "https://api.openai.com/v1" ? "openai" : "custom"} onChange={value => change(value === "deepseek" ? defaultSummaryConfiguration : { endpoint: value === "openai" ? "https://api.openai.com/v1" : "", model: "" })} options={[{value:"deepseek",label:"DeepSeek"},{value:"openai",label:"OpenAI"},{value:"custom",label:"自定义"}]} /></div>
      <label className="v2-summary-field">API 基础地址<input className="v2-input" autoComplete="off" spellCheck={false} value={configuration.endpoint} onChange={event => change({ ...configuration, endpoint: event.target.value })} placeholder="https://api.deepseek.com" /></label>
      <div className="v2-summary-credentials"><label className="v2-summary-field">模型名称<input className="v2-input" autoComplete="off" value={configuration.model} onChange={event => { setConfiguration({ ...configuration, model: event.target.value }); setMessage(""); }} placeholder="以服务商控制台为准" /></label>
      <label className="v2-summary-field">API 密钥<input className="v2-input" type="password" autoComplete="new-password" value={key} onChange={event => setKey(event.target.value)} placeholder={hasKey ? "已保存，留空保留此地址的密钥" : "留空保留此地址已保存的密钥"} /></label>
      </div>
      <p className="v2-summary-hint">密钥存于本机 Windows 凭据管理器，不进入同步或备份。仅点击生成时发送所选周期的任务标题、相关备注、子任务和变化记录。生成与测试连接可能产生服务商对应的 API 费用。</p>
      <div className="v2-summary-actions v2-summary-settings-actions"><SecondaryButton danger onClick={() => setDeleteKey(true)}>删除此接口密钥</SecondaryButton><span /><SecondaryButton onClick={() => void perform(true)}>测试连接</SecondaryButton><PrimaryButton onClick={() => void perform(false)}>保存设置</PrimaryButton></div>
    </fieldset>
    {busy ? <div className="v2-summary-actions"><span role="status">正在处理…</span><SecondaryButton onClick={() => controller.current?.abort()}>取消</SecondaryButton></div> : null}
    {message ? <p className={error ? "v2-summary-error" : "v2-summary-hint"} role={error ? "alert" : "status"}>{message}</p> : null}
    {deleteKey ? <ConfirmDialog title="删除接口密钥" message="删除后需要重新填写密钥才能生成智能总结。已保存的总结会保留。" confirmLabel="删除密钥" danger onCancel={() => setDeleteKey(false)} onConfirm={() => { setDeleteKey(false); void workSummaryService.deleteKey(configuration).then(() => { setKey(""); setHasKey(false); setError(false); setMessage("密钥已删除。"); }).catch(value => { setMessage(summaryError(value)); setError(true); }); }} /> : null}
  </section>;
}
