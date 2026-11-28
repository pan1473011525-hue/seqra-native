import { useEffect, useRef, useState } from 'react';
import { QRCodeSVG } from 'qrcode.react';
import { useApp } from './store';
import { ConfirmDialog, PrimaryButton, SecondaryButton, Sheet } from './ui';
import { getDeviceIdentity, buildSyncOrigin, validCertificatePin } from '../services/seqraRequest';
import { lanSyncService } from '../services/lanSyncService';
import { localLanServerService, localNetworkService } from '../services/localNetworkService';
import { parsePairingPayload, securePairing, type PairedDevice } from '../services/securePairing';
import type { LanPairingInfo, LanSyncConfig, LocalLanServerStatus } from '../types';

const localConfig = { host: 'http://127.0.0.1', port: '3100' };
export function SecureSyncSection() {
  const app = useApp();
  const [host, setHost] = useState(() => { try { const u = new URL(buildSyncOrigin(app.lanConfig)); return `${u.protocol}//${u.hostname}`; } catch { return app.lanConfig.host; } });
  const [port, setPort] = useState(app.lanConfig.port || '3101');
  const [pin, setPin] = useState(app.lanConfig.certificateSHA256 ?? '');
  const [code, setCode] = useState('');
  const [payload, setPayload] = useState('');
  const [status, setStatus] = useState<LocalLanServerStatus | null>(null);
  const [pairingOpen, setPairingOpen] = useState(false);
  const [pairing, setPairing] = useState<LanPairingInfo | null>(null);
  const [devices, setDevices] = useState<PairedDevice[]>([]);
  const [busy, setBusy] = useState<string | null>(null);
  const [error, setError] = useState('');
  const [remove, setRemove] = useState<PairedDevice | null>(null);
  const [now, setNow] = useState(Date.now());
  const working = useRef(false);
  const activeConfig = status?.running ? localConfig : app.lanConfig;
  useEffect(() => {
    let active = true;
    const refresh = () => localLanServerService.status().then(value => { if (active) setStatus(value); }).catch(e => { if (active) setError(String(e)); });
    void refresh(); const timer = window.setInterval(() => void refresh(), 5000);
    return () => { active = false; clearInterval(timer); };
  }, []);
  useEffect(() => { const id = window.setInterval(() => setNow(Date.now()), 1000); return () => clearInterval(id); }, []);
  useEffect(() => {
    if (!status?.running && !app.lanConfig.deviceId) { setDevices([]); return; }
    let active = true;
    const refresh = () => securePairing.listDevices(activeConfig).then(value => { if (active) setDevices(value); }).catch(e => { if (active) setError(String(e)); });
    void refresh(); const timer = window.setInterval(() => void refresh(), 5000);
    return () => { active = false; clearInterval(timer); };
  }, [status?.running, app.lanConfig.deviceId, app.lanConfig.host]);
  const run = async (name: string, work: () => Promise<void>) => {
    if (working.current) return;
    working.current = true; setBusy(name); setError('');
    try { await work(); } catch (e) { const message = e instanceof Error ? e.message : String(e); setError(message); app.showToast(message, 'error'); }
    finally { working.current = false; setBusy(null); }
  };
  const changeHost = (value: string) => {
    try {
      const url = new URL(/^https?:\/\//i.test(value) ? value : `https://${value}`);
      if (url.port && !url.username && !url.password && !url.search && !url.hash && url.pathname === '/') {
        setPort(url.port); setHost(`${url.protocol}//${url.hostname}`); return;
      }
    } catch { /* Keep partially typed addresses editable. */ }
    setHost(value);
  };
  const config = (): LanSyncConfig => {
    const next = { host, port, certificateSHA256: pin.trim() || undefined };
    const origin = buildSyncOrigin(next);
    let same = false;
    try { same = origin === buildSyncOrigin(app.lanConfig) && next.certificateSHA256 === app.lanConfig.certificateSHA256; } catch {}
    return { ...next, deviceId: same ? app.lanConfig.deviceId : undefined };
  };
  const save = () => run('save', async () => { const next = config(); app.saveLanConfig(next); app.showToast('已保存同步地址'); });
  const test = () => run('test', async () => { const next = config(); await lanSyncService.checkHealth(next); app.saveLanConfig(next); app.showToast('连接成功，同步协议兼容'); });
  const pair = () => run('pair', async () => {
    if (status?.running) throw new Error('请先停止本机同步服务，再连接另一台电脑');
    const parsed = payload.trim() ? parsePairingPayload(payload) : { config: config(), pairingCode: code.trim() };
    if (!/^\d{6}$/.test(parsed.pairingCode)) throw new Error('请输入 6 位配对码');
    if (!validCertificatePin(parsed.config.certificateSHA256 ?? '')) throw new Error('请从另一台电脑复制配对信息，或核对并填写完整证书指纹');
    const identity = await getDeviceIdentity();
    const result = await lanSyncService.pairWithCode(parsed.config, parsed.pairingCode, identity.publicKeyRawBase64);
    const saved = { ...parsed.config, deviceId: result.deviceId };
    app.saveLanConfig(saved); setHost(saved.host); setPort(saved.port); setPin(saved.certificateSHA256 ?? ''); setCode(''); setPayload('');
    app.showToast('配对成功，已绑定服务器证书与设备身份');
  });
  const refreshPairing = async () => {
    setPairing(null);
    // Every QR refresh requires a successful workspace bridge, including when
    // the service was already running before this settings screen opened.
    await app.syncLocalServer();
    const info = await localNetworkService.discover(3101);
    setPairing(await securePairing.generateLocal(info.resolvedServerUrl)); setNow(Date.now()); setPairingOpen(true);
  };
  const toggle = () => run('server', async () => {
    if (status?.running) { setStatus(await localLanServerService.stop()); setPairing(null); setDevices([]); }
    else {
      if (app.lanConfig.deviceId) throw new Error('请先断开另一台电脑的连接，再启动本机同步服务');
      const next = await localLanServerService.start(); setStatus(next);
      window.dispatchEvent(new Event('seqra:local-server-started'));
      await refreshPairing();
      setDevices(await securePairing.listDevices(localConfig));
    }
  });
  const remaining = pairing ? Math.max(0, Math.ceil((Date.parse(pairing.expiresAt) - now) / 1000)) : 0;
  return <>
    <section className="v2-panel-card v2-settings-section v2-sync-server">
      <span className="v2-sync-state" role="status">{status?.running ? '服务运行中' : '服务未启动'}</span>
      <h3 className="v2-context-heading">本机网络</h3>
      <div className="v2-settings-row"><span className="v2-settings-detail">{status?.running ? '运行中 · HTTPS 3101' : '手机与电脑连接同一局域网后启用同步'}</span><SecondaryButton disabled={!!busy} onClick={() => void run('status', async () => setStatus(await localLanServerService.status()))}>刷新服务</SecondaryButton><SecondaryButton onClick={() => void toggle()} disabled={!!busy}>{busy === 'server' ? '处理中…' : status?.running ? '停止服务' : '启动服务'}</SecondaryButton></div>
    </section>
    <section className="v2-settings-section v2-sync-connect">
      <h3 className="v2-context-heading">连接手机</h3>
      <div className="v2-settings-row"><span className="v2-settings-detail">让手机与 Windows 处于同一局域网，然后扫描配对码。</span><PrimaryButton disabled={!!busy} onClick={() => void (status?.running ? run('refresh', refreshPairing) : toggle())}>{pairing ? '刷新配对码' : '生成配对码'}</PrimaryButton></div>
    </section>
    {pairingOpen && pairing ? <Sheet title="连接手机" width={480} onClose={() => setPairingOpen(false)} footer={<SecondaryButton onClick={() => setPairingOpen(false)}>完成</SecondaryButton>}>
      <div className="v2-sync-qr">
        {remaining > 0 ? <QRCodeSVG value={pairing.qrPayload} size={220} title="手机扫描安全配对二维码" /> : <div role="status">配对码已过期</div>}
        <p className="v2-settings-detail">{remaining > 0 ? `配对码 ${pairing.pairingCode} · ${remaining} 秒后过期` : '请刷新配对码后重新扫码'}</p>
        <p className="v2-settings-detail" style={{overflowWrap:'anywhere'}}>{pairing.serverUrl}</p>
        <div className="v2-settings-actions"><SecondaryButton disabled={!!busy} onClick={() => void run('refresh',refreshPairing)}>刷新配对码</SecondaryButton><SecondaryButton disabled={remaining === 0} onClick={() => void run('copy', async () => { await navigator.clipboard.writeText(pairing.qrPayload); app.showToast('已复制完整配对信息'); })}>复制配对信息</SecondaryButton></div>
      </div>
    </Sheet> : null}
    <section className="v2-settings-section v2-sync-devices"><h3 className="v2-context-heading">已配对设备</h3><div className="v2-settings-row"><span className="v2-settings-detail">{status?.running ? '本机服务的可信设备' : '当前服务器的可信设备'}</span><SecondaryButton disabled={!!busy || (!status?.running && !app.lanConfig.deviceId)} onClick={() => void run('devices', async () => setDevices(await securePairing.listDevices(activeConfig)))}>刷新设备</SecondaryButton></div>
      {devices.length ? devices.map(device => <div className="v2-settings-row" key={device.id}><span className="v2-settings-label">{device.deviceName || device.platform}</span><span className="v2-settings-detail">{device.platform} · {device.lastSeenAt ? new Date(device.lastSeenAt).toLocaleString('zh-CN') : '尚未同步'}</span><SecondaryButton disabled={!!busy} onClick={() => setRemove(device)}>移除</SecondaryButton></div>) : <p className="v2-settings-detail">暂无已配对设备</p>}
    </section>
    <div className="v2-sync-footer"><span className="v2-settings-detail">配对后使用受保护的连接同步；可随时移除已配对设备。</span><PrimaryButton disabled={!!busy || app.syncing || (!status?.running && !app.lanConfig.deviceId)} onClick={() => void run('sync', () => status?.running ? app.syncLocalServer() : app.syncPush())}>{app.syncing ? '同步中…' : '立即同步'}</PrimaryButton></div>
    <details className="v2-sync-advanced">
      <summary>连接其他电脑</summary><div className="v2-sync-advanced-body">
      <div className="v2-settings-row"><label className="v2-settings-label" htmlFor="sync-host">服务器地址</label><input id="sync-host" className="v2-input v2-settings-input" placeholder="https://192.168.1.10" value={host} onChange={e => changeHost(e.target.value)} /><input aria-label="服务器端口" className="v2-input v2-settings-port" value={port} onChange={e => setPort(e.target.value)} /></div>
      <div className="v2-settings-row"><label className="v2-settings-label" htmlFor="sync-pin">证书指纹</label><input id="sync-pin" className="v2-input" style={{flex:1,minWidth:0,fontFamily:'monospace'}} placeholder="来自另一台电脑的 SHA-256 指纹" value={pin} onChange={e => setPin(e.target.value)} /></div>
      <div className="v2-settings-row"><label className="v2-settings-label" htmlFor="sync-payload">完整配对信息</label><textarea id="sync-payload" className="v2-input" rows={3} style={{flex:1,minWidth:0,resize:'vertical'}} placeholder="粘贴另一台电脑复制的完整配对信息（含地址、证书指纹和配对码）" value={payload} onChange={e => setPayload(e.target.value)} /></div>
      <div className="v2-settings-row"><label className="v2-settings-label" htmlFor="sync-code">配对码</label><input id="sync-code" className="v2-input v2-settings-port" inputMode="numeric" maxLength={6} placeholder="6 位数字" value={code} onChange={e => setCode(e.target.value.replace(/\D/g,''))} /><SecondaryButton disabled={!!busy} onClick={() => void pair()}>{busy === 'pair' ? '配对中…' : '安全配对'}</SecondaryButton></div>
      <div className="v2-settings-row v2-settings-actions"><SecondaryButton disabled={!!busy} onClick={() => void save()}>保存地址</SecondaryButton><SecondaryButton disabled={!!busy} onClick={() => void test()}>{busy === 'test' ? '测试中…' : '测试连接'}</SecondaryButton><PrimaryButton disabled={app.syncing || !!busy} onClick={() => void app.syncPull()}>拉取</PrimaryButton><PrimaryButton disabled={app.syncing || !!busy} onClick={() => void app.syncPush()}>推送</PrimaryButton></div>
      {app.lanConfig.deviceId ? <div className="v2-settings-row"><span className="v2-settings-detail">已配对 · 请求签名与服务器证书校验已启用</span><SecondaryButton disabled={!!busy} onClick={() => { app.saveLanConfig({...app.lanConfig, deviceId:undefined, certificateSHA256:undefined}); setPin(''); app.showToast('已断开本机配对，请在服务器设备列表中移除本机以撤销授权'); }}>断开连接</SecondaryButton></div> : null}
      {app.lastSyncAt ? <div className="v2-settings-row"><span className="v2-settings-label">上次同步</span><span className="v2-settings-detail">{new Date(app.lastSyncAt).toLocaleString('zh-CN')}</span></div> : null}
      {app.syncConflicts.map((conflict,index) => <div key={`${conflict.entity}:${conflict.id}:${index}`} className="v2-settings-row"><span className="v2-settings-detail">{conflict.reason} · {conflict.id}</span>{conflict.remote ? <><SecondaryButton disabled={app.syncing} onClick={() => void app.acceptRemoteConflict(conflict)}>采用服务端版本</SecondaryButton><SecondaryButton disabled={app.syncing} onClick={() => void app.keepLocalConflict(conflict)}>保留本机版本</SecondaryButton></> : null}</div>)}
    </div></details>
    {error ? <p role="alert" className="v2-settings-detail" style={{color:'var(--v2-danger,#AE4937)'}}>{error}</p> : null}
    {remove ? <ConfirmDialog title="移除设备" message={`移除「${remove.deviceName}」后，该设备将无法再同步。重新使用时需要配对。`} confirmLabel="移除设备" onCancel={() => setRemove(null)} onConfirm={() => { const target=remove;setRemove(null);void run('remove', async () => { await securePairing.removeDevice(activeConfig,target.id);setDevices(await securePairing.listDevices(activeConfig));app.showToast('已撤销设备授权'); }); }} /> : null}
  </>;
}
