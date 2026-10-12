#!/usr/bin/env node
const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");

const manifestName = "SHA256SUMS.txt";

function checkedFile(root, relativeName) {
  assert.ok(relativeName && !/[\\\r\n]/.test(relativeName) && !path.posix.isAbsolute(relativeName), "Manifest paths must be relative filenames");
  const parts = relativeName.split("/");
  assert.ok(parts.every(part => part && part !== "." && part !== ".."), `Manifest path escapes or is not canonical: ${relativeName}`);
  let location = fs.realpathSync(root);
  for (const part of parts) {
    location = path.join(location, part);
    assert.ok(!fs.lstatSync(location).isSymbolicLink(), `Manifest paths cannot traverse symlinks: ${relativeName}`);
  }
  assert.ok(fs.statSync(location).isFile(), `Manifest entry is not a regular file: ${relativeName}`);
  return location;
}

async function checksum(filename) {
  const hash = crypto.createHash("sha256");
  for await (const data of fs.createReadStream(filename)) hash.update(data);
  return hash.digest("hex");
}

async function createManifest(root, filenames) {
  assert.ok(filenames.length > 0, "Provide at least one delivery file relative to the delivery root");
  assert.equal(new Set(filenames).size, filenames.length, "Duplicate manifest filenames");
  assert.ok(!filenames.includes(manifestName), "A manifest cannot include itself");
  const lines = [];
  for (const filename of [...filenames].sort()) {
    lines.push(`${await checksum(checkedFile(root, filename))}  ${filename}`);
  }
  // Never overwrite an existing delivered checksum file.
  fs.writeFileSync(path.join(root, manifestName), lines.join("\n") + "\n", { flag: "wx" });
  return filenames.length;
}

async function verifyManifest(root) {
  const contents = fs.readFileSync(checkedFile(root, manifestName), "utf8");
  const lines = contents.split("\n");
  if (lines.at(-1) === "") lines.pop();
  assert.ok(lines.length > 0, "Empty manifest");
  const seen = new Set();
  for (const line of lines) {
    const match = /^([a-f0-9]{64})  (.+)$/.exec(line);
    assert.ok(match, "Malformed SHA256SUMS line");
    const [, expected, filename] = match;
    assert.ok(filename !== manifestName && !seen.has(filename), "Duplicate or self-referencing manifest entry");
    seen.add(filename);
    const actual = await checksum(checkedFile(root, filename));
    assert.equal(actual, expected, `Checksum mismatch: ${filename}`);
  }
  return seen.size;
}

if (require.main === module) {
  (async () => {
    const [action, root, ...files] = process.argv.slice(2);
    assert.ok(root && ["create", "verify"].includes(action), "Usage: package-manifest.cjs create <delivery-root> <relative-file...> | verify <delivery-root>");
    assert.ok(action !== "verify" || files.length === 0, "verify accepts only the delivery root");
    const count = action === "create" ? await createManifest(root, files) : await verifyManifest(root);
    console.log(`SEQRA_MANIFEST_${action === "create" ? "CREATED" : "VERIFIED"} files=${count}`);
  })().catch(error => {
    console.error(`MANIFEST_CHECK_FAILED: ${error.message}`);
    process.exitCode = 1;
  });
}
module.exports = { createManifest, verifyManifest };
