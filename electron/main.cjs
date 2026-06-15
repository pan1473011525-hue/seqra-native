const { app, BrowserWindow, ipcMain } = require("electron");
const fs = require("node:fs");
const path = require("node:path");

let mainWindow;
let pendingTaskId = null;

function createWindow() {
  const win = new BrowserWindow({
    width: 1360,
    height: 900,
    minWidth: 1120,
    minHeight: 720,
    title: "小马排期",
    backgroundColor: "#f6f7f8",
    titleBarStyle: process.platform === "darwin" ? "hiddenInset" : "default",
    webPreferences: {
      contextIsolation: true,
      nodeIntegration: false,
      preload: path.join(__dirname, "preload.cjs")
    }
  });

  mainWindow = win;
  win.loadFile(path.join(__dirname, "../src/index.html"));

  win.webContents.on("did-finish-load", () => {
    if (pendingTaskId) {
      win.webContents.send("planner:open-task", pendingTaskId);
      pendingTaskId = null;
    }
  });
}

function handleDeepLink(url) {
  try {
    const parsed = new URL(url);
    const taskId = parsed.hostname === "task" ? parsed.pathname.replace("/", "") : "";
    if (!taskId) return;
    pendingTaskId = taskId;
    if (mainWindow) {
      mainWindow.show();
      if (!mainWindow.webContents.isLoading()) {
        mainWindow.webContents.send("planner:open-task", taskId);
        pendingTaskId = null;
      }
    }
  } catch {
    // Ignore malformed URLs from the OS.
  }
}

app.whenReady().then(() => {
  app.setName("小马排期");
  app.setAsDefaultProtocolClient("workplanner");
  createWindow();

  app.on("activate", () => {
    if (BrowserWindow.getAllWindows().length === 0) {
      createWindow();
    }
  });
});

app.on("open-url", (event, url) => {
  event.preventDefault();
  handleDeepLink(url);
});

app.on("window-all-closed", () => {
  if (process.platform !== "darwin") {
    app.quit();
  }
});

ipcMain.handle("planner:write-widget-data", async (_event, payload) => {
  const widgetDir = path.join(app.getPath("userData"), "widget");
  const widgetFile = path.join(widgetDir, "week-notes.json");
  fs.mkdirSync(widgetDir, { recursive: true });
  fs.writeFileSync(widgetFile, JSON.stringify(payload, null, 2));
  return widgetFile;
});
