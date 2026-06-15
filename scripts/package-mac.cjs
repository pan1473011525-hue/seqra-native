const { mkdirSync, readdirSync, copyFileSync, rmSync, existsSync } = require("node:fs");
const { join } = require("node:path");
const { spawnSync } = require("node:child_process");

const root = join(__dirname, "..");
const builder = "/Users/monarch/Documents/小马可表情包项目/node_modules/.bin/electron-builder";
const releaseDir = join(root, "release");
const installerDir = join(root, "安装包");
const productName = "小马排期";
const packageJson = require(join(root, "package.json"));
const productDmgPrefix = `${productName}-${packageJson.version}`;
const intermediateApps = [
  join(releaseDir, "mac-arm64", "工作快速排期.app"),
  join(releaseDir, "mac-arm64", "小马排期.app")
];
const widgetBuilder = join(root, "scripts", "build-widget.sh");

const widgetResult = spawnSync(widgetBuilder, {
  cwd: root,
  stdio: "inherit"
});

if (widgetResult.status !== 0) {
  process.exit(widgetResult.status || 1);
}

const result = spawnSync(builder, ["--mac"], {
  cwd: root,
  stdio: "inherit"
});

if (result.status !== 0) {
  process.exit(result.status || 1);
}

mkdirSync(installerDir, { recursive: true });

const dmgFiles = readdirSync(releaseDir).filter((file) => file.endsWith(".dmg") && file.startsWith(productDmgPrefix));
for (const file of dmgFiles) {
  copyFileSync(join(releaseDir, file), join(installerDir, file));
}

let removedApps = 0;
for (const intermediateApp of intermediateApps) {
  if (existsSync(intermediateApp)) {
    rmSync(intermediateApp, { recursive: true, force: true });
    removedApps += 1;
  }
}

console.log(`Copied ${dmgFiles.length} DMG file(s) to 安装包 and removed ${removedApps} intermediate mac app(s).`);
