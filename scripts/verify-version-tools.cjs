#!/usr/bin/env node
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { verifyVersions, syncVersions, versionFiles } = require("./verify-version.cjs");
const { createManifest, verifyManifest } = require("./package-manifest.cjs");

async function run() {
  const source = path.resolve(__dirname, "..");
  const temporary = fs.mkdtempSync(path.join(os.tmpdir(), "seqra-version-tools-"));
  try {
    const fixture = path.join(temporary, "repo");
    for (const file of [...versionFiles, "native-mac/version.json", "native-mac/Seqra/AppBrand.swift",
      "native-mac/Seqra.xcodeproj/project.pbxproj", "server/src/config.js", "README.md", "CHANGELOG.md"]) {
      const destination = path.join(fixture, file);
      fs.mkdirSync(path.dirname(destination), { recursive: true });
      fs.copyFileSync(path.join(source, file), destination);
    }
    const packageScript = fs.readFileSync(path.join(source, "scripts/package-native-mac.sh"), "utf8");
    const preflight = packageScript.indexOf('"$NODE_SOURCE" "$ROOT/scripts/verify-version.cjs"');
    const firstCleanup = packageScript.indexOf('rm -rf "$PACKAGE_WORK" "$DMG_PATH"');
    assert.ok(preflight >= 0 && firstCleanup > preflight, "Version preflight must run before any packaging cleanup");
    console.log("PASS packaging preflight precedes all artifact cleanup");
    const { version, build } = verifyVersions(fixture);
    const mutations = [
      ["package.json", value => value.replace(`"version": "${version}"`, '"version": "0.0.1"')],
      ["server/package-lock.json", value => value.replace(`      "version": "${version}"`, '      "version": "0.0.1"')],
      ["native-mac/Seqra/AppBrand.swift", value => value.replace(`static let version = "${version}"`, 'static let version = "0.0.1"')],
      ["native-mac/Seqra.xcodeproj/project.pbxproj", value => value.replace(`CURRENT_PROJECT_VERSION = ${build};`, "CURRENT_PROJECT_VERSION = 1;")],
      ["server/src/config.js", value => value.replace('require("../package.json").version', '"0.0.1"')],
      ["README.md", value => value.replace(`当前 macOS 版本：\`${version} (${build})\``, "当前 macOS 版本：`0.0.1 (1)`")],
      ["CHANGELOG.md", value => value.replace(`## Seqra macOS ${version} (${build})`, "## Seqra macOS 0.0.1 (1)")],
    ];
    for (const [file, mutate] of mutations) {
      const location = path.join(fixture, file), original = fs.readFileSync(location, "utf8");
      const changed = mutate(original);
      assert.notEqual(changed, original, `${file}: mutation must actually change the fixture`);
      fs.writeFileSync(location, changed);
      assert.throws(() => verifyVersions(fixture), undefined, `${file}: drift must fail verification`);
      fs.writeFileSync(location, original);
    }
    console.log(`PASS version drift rejected in ${mutations.length} independent mirrors`);
    const oldHistory = fs.readFileSync(path.join(fixture, "CHANGELOG.md"), "utf8");
    const oldDependencies = JSON.parse(fs.readFileSync(path.join(fixture, "server/package-lock.json"))).packages;
    fs.writeFileSync(path.join(fixture, "native-mac/version.json"), JSON.stringify({ version: "9.8.7", build: 987 }));
    syncVersions(fixture);
    assert.throws(() => verifyVersions(fixture), /CHANGELOG/, "A new release requires a deliberate history entry");
    assert.equal(fs.readFileSync(path.join(fixture, "CHANGELOG.md"), "utf8"), oldHistory);
    fs.writeFileSync(path.join(fixture, "CHANGELOG.md"), "## Seqra macOS 9.8.7 (987) — fixture only\n\n" + oldHistory);
    assert.deepEqual(verifyVersions(fixture), { version: "9.8.7", build: 987 });
    const newDependencies = JSON.parse(fs.readFileSync(path.join(fixture, "server/package-lock.json"))).packages;
    delete oldDependencies[""]; delete newDependencies[""];
    assert.deepEqual(newDependencies, oldDependencies, "Sync must not edit dependency versions");
    console.log("PASS authority synchronization preserves release history and dependency lock entries");

    const delivery = path.join(temporary, "delivery");
    fs.mkdirSync(delivery);
    fs.writeFileSync(path.join(delivery, "序格 fixture.dmg"), "isolated delivery fixture");
    assert.equal(await createManifest(delivery, ["序格 fixture.dmg"]), 1);
    assert.equal(await verifyManifest(delivery), 1);
    await assert.rejects(() => createManifest(delivery, ["序格 fixture.dmg"]), /EEXIST/);
    const manifest = path.join(delivery, "SHA256SUMS.txt"), originalManifest = fs.readFileSync(manifest, "utf8");
    fs.writeFileSync(path.join(delivery, "序格 fixture.dmg"), "tampered");
    await assert.rejects(() => verifyManifest(delivery), /Checksum mismatch/);
    fs.writeFileSync(manifest, originalManifest.replace("序格 fixture.dmg", "../outside.dmg"));
    await assert.rejects(() => verifyManifest(delivery), /escapes/);
    fs.writeFileSync(manifest, originalManifest.replace("序格 fixture.dmg", "/outside.dmg"));
    await assert.rejects(() => verifyManifest(delivery), /relative/);
    fs.writeFileSync(manifest, originalManifest + originalManifest);
    fs.writeFileSync(path.join(delivery, "序格 fixture.dmg"), "isolated delivery fixture");
    await assert.rejects(() => verifyManifest(delivery), /Duplicate/);
    fs.symlinkSync(path.join(delivery, "序格 fixture.dmg"), path.join(delivery, "linked.dmg"));
    fs.writeFileSync(manifest, originalManifest.replace("序格 fixture.dmg", "linked.dmg"));
    await assert.rejects(() => verifyManifest(delivery), /symlinks/);
    console.log("PASS manifests verify local files and reject tampering, overwrite, parent/absolute paths, duplicate entries and symlinks");
    console.log("SEQRA_VERSION_TOOLS_PASSED");
  } finally { fs.rmSync(temporary, { recursive: true, force: true }); }
}
run().catch(error => { console.error(error); process.exitCode = 1; });
