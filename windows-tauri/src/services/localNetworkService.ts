import type { LocalLanServerStatus, LocalNetworkInfo } from "../types";

const defaultPort = 3100;

export const localNetworkService = {
  async discover(port = defaultPort): Promise<LocalNetworkInfo> {
    if (typeof window === "undefined" || !("__TAURI_INTERNALS__" in window)) {
      throw new Error("无法获取局域网地址，请检查网络连接");
    }
    const { invoke } = await import("@tauri-apps/api/core");
    return invoke<LocalNetworkInfo>("discover_local_network", { port });
  },
};

export const localLanServerService = {
  async start(): Promise<LocalLanServerStatus> {
    return invokeLanCommand("start_lan_server");
  },
  async stop(): Promise<LocalLanServerStatus> {
    return invokeLanCommand("stop_lan_server");
  },
  async status(): Promise<LocalLanServerStatus> {
    return invokeLanCommand("lan_server_status");
  },
};

async function invokeLanCommand(command: string): Promise<LocalLanServerStatus> {
  if (typeof window === "undefined" || !("__TAURI_INTERNALS__" in window)) {
    throw new Error("局域网服务只能在 Windows Seqra 客户端中启动");
  }
  const { invoke } = await import("@tauri-apps/api/core");
  return invoke<LocalLanServerStatus>(command);
}
