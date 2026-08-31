#!/usr/bin/env node

const assert = require("node:assert/strict");

const themes = [
  { name: "矿蓝米纸", surface: "#F8F7F2", dark: false },
  { name: "夜青", surface: "#20282A", dark: true },
  { name: "米纸", surface: "#FAF6ED", dark: false },
  { name: "松烟", surface: "#222B28", dark: true },
  { name: "熟紫", surface: "#F8F5F6", dark: false },
  { name: "深赭", surface: "#F6F3EC", dark: false },
];

const semantic = {
  light: ["#176B4B", "#855300", "#A82E28", "#245DB5"],
  dark: ["#58D3A2", "#F6C66D", "#FF8A84", "#83AEFF"],
};

function rgb(hex) {
  return [1, 3, 5].map((offset) => parseInt(hex.slice(offset, offset + 2), 16) / 255);
}

function hex(values) {
  return `#${values.map((value) => Math.round(value * 255).toString(16).padStart(2, "0")).join("")}`;
}

function blend(from, toward, fraction) {
  const start = rgb(from);
  const end = rgb(toward);
  return hex(start.map((value, index) => value + (end[index] - value) * fraction));
}

function luminance(value) {
  return rgb(value)
    .map((component) => component <= 0.03928
      ? component / 12.92
      : ((component + 0.055) / 1.055) ** 2.4)
    .reduce((sum, component, index) => sum + component * [0.2126, 0.7152, 0.0722][index], 0);
}

function contrast(a, b) {
  const first = luminance(a);
  const second = luminance(b);
  return (Math.max(first, second) + 0.05) / (Math.min(first, second) + 0.05);
}

for (const theme of themes) {
  const ink = theme.dark ? "#F2F3F7" : "#20242F";
  const secondary = blend(theme.surface, ink, 0.72);
  const tertiary = blend(theme.surface, ink, 0.66);
  assert(contrast(theme.surface, secondary) >= 4.5, `${theme.name} secondary contrast failed`);
  assert(contrast(theme.surface, tertiary) >= 4.5, `${theme.name} tertiary contrast failed`);
  for (const color of theme.dark ? semantic.dark : semantic.light) {
    assert(contrast(theme.surface, color) >= 4.5, `${theme.name} semantic ${color} contrast failed`);
  }
}

console.log("Seqra theme contrast verification passed for 6 themes.");
