const { contextBridge, ipcRenderer } = require("electron");

contextBridge.exposeInMainWorld("plannerBridge", {
  writeWidgetData(payload) {
    return ipcRenderer.invoke("planner:write-widget-data", payload);
  },
  onOpenTask(callback) {
    ipcRenderer.on("planner:open-task", (_event, taskId) => callback(taskId));
  }
});
