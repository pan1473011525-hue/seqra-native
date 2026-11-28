import { invoke } from "@tauri-apps/api/core";
import type { LanSyncConfig } from "../types";

export interface DeviceIdentity { deviceId: string; publicKeyRawBase64: string; publicKeyFormat: string; }
export interface SeqraSignature { timestamp: number; nonce: string; signature: string; }
let identityCache: Promise<DeviceIdentity> | null = null;
export function getDeviceIdentity(): Promise<DeviceIdentity> {
  identityCache ??= invoke<DeviceIdentity>("get_or_create_device_identity").catch(error => { identityCache = null; throw error; });
  return identityCache;
}
export function isLoopbackUrl(value: string): boolean {
  try { const url = new URL(value); return ["localhost", "127.0.0.1", "::1", "[::1]"].includes(url.hostname); }
  catch { return false; }
}
export function buildSyncOrigin(config: LanSyncConfig): string {
  const host = config.host.trim();
  if (!host) throw new Error("请先输入服务器地址");
  let url: URL;
  try { url = new URL(/^https?:\/\//i.test(host) ? host : `${isLoopbackUrl(`http://${host}`) ? "http" : "https"}://${host}`); }
  catch { throw new Error("服务器地址无效"); }
  if (!['http:', 'https:'].includes(url.protocol) || url.username || url.password || url.search || url.hash || (url.pathname !== '/' && url.pathname !== '')) throw new Error("请输入服务器地址，不要附带账号、路径或参数");
  const local = isLoopbackUrl(url.href) && url.protocol === 'http:';
  if (!url.port) {
    const port = config.port.trim() || (local ? '3100' : '3101');
    if (!/^\d+$/.test(port) || Number(port) < 1 || Number(port) > 65535) throw new Error("端口应为 1–65535");
    url.port = port;
  }
  if (url.protocol !== 'https:' && !(local && url.port === '3100')) throw new Error("远程同步必须使用 HTTPS（默认端口 3101）");
  return url.origin;
}
export function validCertificatePin(pin: string): boolean {
  try { return /^[A-Za-z0-9+/]{43}=$/.test(pin) && atob(pin).length === 32; } catch { return false; }
}
export async function signHeaders(method: string, path: string, body: string, deviceId: string): Promise<Record<string, string>> {
  const signature = await invoke<SeqraSignature>("sign_seqra_request", { method, path, body });
  return { "x-seqra-device-id": deviceId, "x-seqra-timestamp": String(signature.timestamp), "x-seqra-nonce": signature.nonce, "x-seqra-signature": signature.signature };
}

/** Native transport validates the certificate before transmitting and holds all
 * secrets/signing in Rust. Browser fetch cannot safely pin self-signed TLS. */
export async function seqraFetch(url: string, init?: RequestInit & { deviceId?: string; certificateSHA256?: string }): Promise<Response> {
  if (!("__TAURI_INTERNALS__" in window)) throw new Error("安全同步请在序格桌面客户端中使用");
  if (init?.signal?.aborted) throw new DOMException("Aborted", "AbortError");
  const result = await invoke<{ status: number; body: string }>("seqra_http_request", { request: {
    url, method: (init?.method ?? "GET").toUpperCase(), body: typeof init?.body === "string" ? init.body : "",
    deviceId: init?.deviceId ?? null, certificateSHA256: init?.certificateSHA256 ?? null,
  } });
  if (init?.signal?.aborted) throw new DOMException("Aborted", "AbortError");
  return new Response(result.body, { status: result.status, headers: { "Content-Type": "application/json" } });
}
