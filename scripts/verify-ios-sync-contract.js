#!/usr/bin/env node

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "..");
const content = fs.readFileSync(path.join(root, "seqra-ios/Seqra-iOS/ContentView.swift"), "utf8");
const startup = fs.readFileSync(path.join(root, "seqra-ios/Seqra-iOS/SeqraApp.swift"), "utf8");
const secureSession = fs.readFileSync(
  path.join(root, "seqra-ios/Seqra-iOS/Network/SeqraSecureSession.swift"),
  "utf8"
);

function section(source, start, end) {
  const startIndex = source.indexOf(start);
  const endIndex = source.indexOf(end, startIndex + start.length);
  assert(startIndex >= 0 && endIndex > startIndex, `missing source section: ${start}`);
  return source.slice(startIndex, endIndex);
}

const ordinaryPull = section(
  content,
  "private func pullFromDesktopAsync() async",
  "private func overwriteFromDesktop()"
);
assert.match(ordinaryPull, /applyDesktopConflictPreflight/);
assert.match(ordinaryPull, /WorkspaceMergeService\.merge/);
assert.match(ordinaryPull, /mergeRemoteTasks/);
assert.doesNotMatch(ordinaryPull, /replaceLocalTasksFromDesktop/);
assert.doesNotMatch(ordinaryPull, /Pending(?:Update|Delete|Conflict)Queue\.clear/);
assert.doesNotMatch(ordinaryPull, /modelContext\.delete/);

const destructiveOverwrite = section(
  content,
  "private func overwriteFromDesktopAsync() async",
  "private func writeSyncQueueSnapshot"
);
assert.match(destructiveOverwrite, /createRecoverySnapshot/);
assert.match(destructiveOverwrite, /writeSyncQueueSnapshot/);
assert.match(destructiveOverwrite, /replaceLocalTasksFromDesktop/);
assert.match(destructiveOverwrite, /PendingUpdateQueue\.clear/);

assert.doesNotMatch(startup, /fatalError\s*\(/);
assert.doesNotMatch(startup, /try!\s+ModelContainer/);
assert.match(secureSession, /SHA256\.hash\(data: certificateData\)/);
assert.match(secureSession, /cancelAuthenticationChallenge/);

// v5 remains compatible: native Mac emits the same canonical relation keys
// as iOS; the server still accepts legacy aliases and missing workspace versions.
const iosSync = fs.readFileSync(path.join(root, "seqra-ios/Seqra-iOS/Network/SyncService.swift"), "utf8");
assert.match(iosSync, /"project_id": task\.spaceID/);
assert.match(iosSync, /"space_module_id": task\.spaceModuleID/);
const macSync = fs.readFileSync(path.join(root, "native-mac/Seqra/Data/ServerConnectionService.swift"), "utf8");
assert.match(macSync, /syncProtocolVersion = 5/);
const server = fs.readFileSync(path.join(root, "server/src/index.js"), "utf8");
assert.match(server, /limit: "1mb"/);
// C8 keeps the iOS wire contract: JSON object mutations and bodyless DELETE,
// protocol v5, and the existing signed request/certificate-pinning code paths.
const placementDelete = section(iosSync, "func deleteDailyTaskPlacement(id: String)", "func flushPendingDailyMutations()");
assert.match(placementDelete, /request.httpMethod = "DELETE"/);
assert.doesNotMatch(placementDelete, /request.httpBody =/);
const requireJSONBody = require(path.join(root, "server/src/middleware/requireJSONBody"));
let bodyError;
requireJSONBody({ method: "DELETE" }, {}, error => { bodyError = error; });
assert.equal(bodyError, undefined);
requireJSONBody({ method: "POST", body: { date: "2026-10-12", task_id: "ios-task" } }, {}, error => { bodyError = error; });
assert.equal(bodyError, undefined);
requireJSONBody({ method: "POST" }, {}, error => { bodyError = error; });
assert.equal(bodyError.status, 400);
const syncConfig = require(path.join(root, "server/src/config"));
assert.equal(syncConfig.MIN_SYNC_PROTOCOL_VERSION, 5);
assert.equal(syncConfig.MAX_SYNC_PROTOCOL_VERSION, 5);
assert.equal(syncConfig.VERSION, require(path.join(root, "native-mac/version.json")).version);
assert.equal(syncConfig.SYNC_GUARD_VERSION, "seqra-2.4-secure-sync-2026-08-31");
console.log("PASS server product version follows macOS metadata; iOS protocol and sync guard unchanged");
console.log("PASS iOS object bodies and empty DELETE remain valid; sync protocol remains v5");
console.log("Seqra iOS sync and recovery contract verification passed.");
