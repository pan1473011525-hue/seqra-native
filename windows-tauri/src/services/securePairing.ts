import type { LanPairingInfo, LanSyncConfig } from '../types';
import { buildSyncOrigin, seqraFetch, validCertificatePin } from './seqraRequest';

export interface PairedDevice { id: string; deviceName: string; platform: string; lastSeenAt: string | null; createdAt: string; }
export interface PairingPayload { config: LanSyncConfig; pairingCode: string; expiresAt: string; }

export function parsePairingPayload(input: string): PairingPayload {
  let payload: any;
  try { payload = JSON.parse(input.trim()); } catch { throw new Error('配对信息不是完整的 JSON，请在电脑端复制完整配对信息'); }
  if (payload.app !== 'Seqra' || payload.type !== 'seqra-pairing' || payload.version !== 3 || payload.security?.transport !== 'tls-certificate-pinning') throw new Error('配对信息版本不兼容，请在另一台电脑重新生成');
  const fingerprint = payload.security?.certificateSHA256;
  if (typeof fingerprint !== 'string' || !validCertificatePin(fingerprint)) throw new Error('配对信息缺少有效证书指纹');
  if (typeof payload.pairingCode !== 'string' || !/^\d{6}$/.test(payload.pairingCode)) throw new Error('配对码无效');
  const expiry = Date.parse(payload.expiresAt);
  if (!Number.isFinite(expiry) || expiry <= Date.now()) throw new Error('配对信息已过期，请重新生成');
  const origin = buildSyncOrigin({ host: String(payload.server ?? ''), port: '3101' });
  if (!origin.startsWith('https://')) throw new Error('远程配对必须使用 HTTPS');
  const url = new URL(origin);
  return { config: { host: `${url.protocol}//${url.hostname}`, port: url.port, certificateSHA256: fingerprint }, pairingCode: payload.pairingCode, expiresAt: payload.expiresAt };
}
async function json(config: LanSyncConfig, path: string, method = 'GET', body?: unknown): Promise<any> {
  const response = await seqraFetch(`${buildSyncOrigin(config)}${path}`, { ...config, method, body: body === undefined ? undefined : JSON.stringify(body) });
  const value = await response.json();
  if (!response.ok || !value.ok) throw new Error(value.error?.message ?? `服务器请求失败 (${response.status})`);
  return value.data;
}
export const securePairing = {
  async listDevices(config: LanSyncConfig): Promise<PairedDevice[]> {
    const rows = await json(config, '/api/v1/devices');
    if (!Array.isArray(rows)) throw new Error('设备列表响应无效');
    return rows.map(row => ({ id: row.id, deviceName: row.device_name, platform: row.platform, lastSeenAt: row.last_seen_at, createdAt: row.created_at }));
  },
  async removeDevice(config: LanSyncConfig, id: string): Promise<void> { await json(config, `/api/v1/devices/${encodeURIComponent(id)}`, 'DELETE'); },
  async generateLocal(serverUrl: string): Promise<LanPairingInfo> {
    const data = await json({ host: 'http://127.0.0.1', port: '3100' }, '/api/v1/pairing/generate', 'POST', { serverURL: serverUrl });
    return { pairingCode: data.pairingCode, qrPayload: data.qrPayload, serverUrl: data.serverURL, expiresAt: data.expiresAt };
  },
};
