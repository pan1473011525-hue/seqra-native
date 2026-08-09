// Unified Seqra LAN request layer with device signing.
//
// The shared `server/` security layer requires every non-public request from a
// non-loopback client to carry a P-256 ECDSA-SHA256 signature (see
// server/src/security.js). The desktop is exempt when talking to its own
// embedded LAN server (127.0.0.1), but must sign requests to a *remote* Seqra
// server (e.g. the macOS host) after pairing.
//
// The private key lives in Rust (src-tauri/src/identity.rs) and never enters
// this layer — we only ask Rust to sign each request and attach the headers.

import { invoke } from "@tauri-apps/api/core";

export interface DeviceIdentity {
  deviceId: string;
  publicKeyRawBase64: string;
  publicKeyFormat: string;
}

export interface SeqraSignature {
  timestamp: number;
  nonce: string;
  signature: string;
}

let identityCache: DeviceIdentity | null = null;

/** Stable Windows-side device identity (key pair persisted by Rust). */
export async function getDeviceIdentity(): Promise<DeviceIdentity> {
  if (identityCache) return identityCache;
  identityCache = await invoke<DeviceIdentity>("get_or_create_device_identity");
  return identityCache;
}

/** True when the URL targets the machine's own LAN server (signature-exempt). */
export function isLoopbackUrl(url: string): boolean {
  try {
    const hostname = new URL(url).hostname;
    return hostname === "localhost" || hostname === "127.0.0.1" || hostname === "::1" || hostname === "0.0.0.0";
  } catch {
    return false;
  }
}

/**
 * Signs one request per server/src/security.js canonicalRequest:
 * `METHOD\npath\ntimestamp\nnonce\nsha256Base64(body)`.
 *
 * @param deviceId the id the target server assigned during pairing — it must
 *   match the public key this desktop registered, otherwise the server
 *   responds 401 SEQRA_DEVICE_UNAUTHORIZED.
 */
export async function signHeaders(method: string, path: string, body: string, deviceId: string): Promise<Record<string, string>> {
  const signature = await invoke<SeqraSignature>("sign_seqra_request", { method, path, body });
  return {
    "x-seqra-device-id": deviceId,
    "x-seqra-timestamp": String(signature.timestamp),
    "x-seqra-nonce": signature.nonce,
    "x-seqra-signature": signature.signature,
  };
}

/**
 * fetch() wrapper that attaches Seqra signature headers when the target is a
 * remote (non-loopback) server and a paired deviceId is provided. Body must be
 * passed as the exact string sent over the wire so the signature matches.
 */
export async function seqraFetch(url: string, init?: RequestInit & { deviceId?: string }): Promise<Response> {
  const { deviceId, ...rest } = init ?? {};
  const method = (rest.method ?? "GET").toUpperCase();
  const body = typeof rest.body === "string" ? rest.body : "";

  if (deviceId && !isLoopbackUrl(url)) {
    const { pathname, search } = new URL(url);
    const path = `${pathname}${search}`;
    const headers = await signHeaders(method, path, body, deviceId);
    rest.headers = { ...((rest.headers as Record<string, string>) ?? {}), ...headers };
  }

  return fetch(url, rest);
}
