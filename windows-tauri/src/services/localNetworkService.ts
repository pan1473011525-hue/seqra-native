import type { LocalNetworkInfo } from "../types";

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
