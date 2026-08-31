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

console.log("Seqra iOS sync and recovery contract verification passed.");
