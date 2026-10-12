#!/usr/bin/env node
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const versionFiles = ["package.json", "package-lock.json", "server/package.json", "server/package-lock.json"];
const read = (root, file) => fs.readFileSync(path.join(root, file), "utf8");

function authority(root) {
  const value = JSON.parse(read(root, "native-mac/version.json"));
  assert.match(value.version, /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/, "version must be an Apple-compatible numeric version");
  assert.ok(Number.isSafeInteger(value.build) && value.build > 0, "build must be a positive integer");
  return value;
}

function verifyVersions(root) {
  const expected = authority(root);
  for (const file of versionFiles) {
    const value = JSON.parse(read(root, file));
    assert.equal(value.version, expected.version, `${file}: version differs from native-mac/version.json`);
    if (file.endsWith("package-lock.json")) {
      assert.equal(value.packages[""].version, expected.version, `${file}: root package version differs`);
    }
  }
  const swift = read(root, "native-mac/Seqra/AppBrand.swift");
  assert.equal(swift.match(/static let version = "([^"]+)"/)?.[1], expected.version, "AppBrand.version differs");
  const project = read(root, "native-mac/Seqra.xcodeproj/project.pbxproj");
  for (const [key, value] of [["MARKETING_VERSION", expected.version], ["CURRENT_PROJECT_VERSION", String(expected.build)]]) {
    const matches = [...project.matchAll(new RegExp(`\\b${key} = ([^;]+);`, "g"))];
    assert.ok(matches.length >= 2, `missing Debug/Release ${key}`);
    for (const match of matches) assert.equal(match[1], value, `${key} differs in an Xcode configuration`);
  }
  assert.match(read(root, "server/src/config.js"), /const VERSION = require\("\.\.\/package\.json"\)\.version;/,
    "server display version must come from its packaged package.json");
  const readme = read(root, "README.md").match(/当前 macOS 版本：`([^`]+)`/);
  assert.equal(readme?.[1], `${expected.version} (${expected.build})`, "README current macOS version differs");
  const changelog = read(root, "CHANGELOG.md").match(/^## Seqra macOS ([\d.]+) \((\d+)\)/m);
  assert.equal(changelog?.[1], expected.version, "Add a new current macOS CHANGELOG heading; do not rewrite release history");
  assert.equal(changelog?.[2], String(expected.build), "Current macOS CHANGELOG build differs");
  return expected;
}

function syncVersions(root) {
  const { version, build } = authority(root);
  function replace(file, pattern, replacement) {
    const original = read(root, file);
    assert.ok(pattern.test(original), `${file}: expected version field is missing`);
    pattern.lastIndex = 0;
    const updated = original.replace(pattern, replacement);
    if (updated !== original) fs.writeFileSync(path.join(root, file), updated);
  }
  for (const file of versionFiles) {
    replace(file, /^(  "version": ")[^"]+("[,]?)$/m, (_match, prefix, suffix) => prefix + version + suffix);
    if (file.endsWith("package-lock.json")) {
      replace(file, /("":\s*\{\s*"name":\s*"[^"]+",\s*"version":\s*")[^"]+(")/, (_match, prefix, suffix) => prefix + version + suffix);
    }
  }
  replace("native-mac/Seqra/AppBrand.swift", /(static let version = ")[^"]+(")/, (_match, prefix, suffix) => prefix + version + suffix);
  replace("native-mac/Seqra.xcodeproj/project.pbxproj", /\bMARKETING_VERSION = [^;]+;/g, `MARKETING_VERSION = ${version};`);
  replace("native-mac/Seqra.xcodeproj/project.pbxproj", /\bCURRENT_PROJECT_VERSION = [^;]+;/g, `CURRENT_PROJECT_VERSION = ${build};`);
  replace("README.md", /当前 macOS 版本：`[^`]+`/, `当前 macOS 版本：\`${version} (${build})\``);
  // Release history and delivered artifact names are maintained deliberately,
  // never rewritten by a source metadata synchronization command.
}

if (require.main === module) {
  try {
    assert.ok(process.argv.slice(2).every(arg => arg === "--write"), "Usage: verify-version.cjs [--write]");
    const root = path.resolve(__dirname, "..");
    if (process.argv.includes("--write")) syncVersions(root);
    const value = verifyVersions(root);
    console.log(`SEQRA_VERSION_VERIFIED version=${value.version} build=${value.build}`);
  } catch (error) {
    console.error(`VERSION_CHECK_FAILED: ${error.message}`);
    process.exitCode = 1;
  }
}
module.exports = { authority, verifyVersions, syncVersions, versionFiles };
