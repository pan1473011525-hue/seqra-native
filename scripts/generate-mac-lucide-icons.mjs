#!/usr/bin/env node

/**
 * Freezes the exact Lucide icon revision already used by the Windows client
 * into small, template-ready SVG resources for the native macOS app.
 *
 * Run after `npm ci` in `windows-tauri/`; the generated SVGs are committed so
 * native-mac builds never require Node or an icon package at build time.
 */
import { cpSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = dirname(dirname(fileURLToPath(import.meta.url)));
const sourceDirectory = join(root, "windows-tauri", "node_modules", "lucide-react", "dist", "esm", "icons");
const license = join(root, "windows-tauri", "node_modules", "lucide-react", "LICENSE");
const destination = join(root, "native-mac", "Seqra", "LucideIcons");

const icons = [
  "archive", "arrow-down", "arrow-up", "book-open", "braces", "briefcase", "building-2", "code", "compass",
  "calendar", "calendar-days", "calendar-plus", "camera", "chart-bar", "check", "chevron-down",
  "chevron-left", "chevron-right", "chevron-up", "chevrons-up-down", "circle", "circle-alert", "circle-check",
  "circle-ellipsis", "circle-play", "circle-x", "clock", "copy", "database", "file-text", "flag", "flame",
  "folder", "folder-plus", "git-branch", "hammer", "heart", "house", "image", "inbox",
  "layout-grid", "lightbulb", "link-2-off", "list-checks", "map", "megaphone", "monitor", "more-horizontal", "palette",
  "pen-tool", "pencil-line", "person-standing", "play", "plus", "qr-code", "refresh-cw", "rocket", "scan-search", "search",
  "settings", "shield-check", "smartphone", "sparkles", "square", "square-plus", "star", "sun",
  "target", "trash-2", "user", "users", "video", "wifi", "wifi-off", "wrench", "x", "zap"
];

const escapeXML = (value) => String(value)
  .replaceAll("&", "&amp;")
  .replaceAll('"', "&quot;")
  .replaceAll("<", "&lt;")
  .replaceAll(">", "&gt;");

function loadNodes(icon) {
  let source = readFileSync(join(sourceDirectory, `${icon}.js`), "utf8");
  const alias = source.match(/export \{ default \} from '\.\/(.+)';/);
  if (alias) source = readFileSync(join(sourceDirectory, alias[1]), "utf8");
  const component = source.match(/const\s+(\w+)\s+=\s+createLucideIcon/);
  if (!component) throw new Error(`Unable to read Lucide definition: ${icon}`);

  const executable = source
    .replace(/^import .*;\n/m, "")
    .replace(/^export \{.*$/m, "")
    .replace(/\/\/# sourceMappingURL=.*$/m, "");

  return Function("createLucideIcon", `${executable}\nreturn ${component[1]};`)(
    (_name, nodes) => nodes
  );
}

function makeSVG(icon) {
  const content = loadNodes(icon).map(([element, attributes]) => {
    const attrs = Object.entries(attributes)
      .filter(([key]) => key !== "key")
      .map(([key, value]) => `${key}="${escapeXML(value)}"`)
      .join(" ");
    return `  <${element} ${attrs} />`;
  }).join("\n");

  return `<!-- Generated from lucide-react v0.468.0. See LICENSE. -->\n<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#000000" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">\n${content}\n</svg>\n`;
}

rmSync(destination, { recursive: true, force: true });
mkdirSync(destination, { recursive: true });
for (const icon of icons) {
  writeFileSync(join(destination, `${icon}.svg`), makeSVG(icon));
}
cpSync(license, join(destination, "LICENSE"));
console.log(`Generated ${icons.length} Lucide icons in ${destination}`);
