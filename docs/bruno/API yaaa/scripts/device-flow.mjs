#!/usr/bin/env node
/**
 * Helper for the yaaa Ed25519 device flow in Bruno.
 *
 * Usage:
 *   node scripts/device-flow.mjs init [device-id]
 *   node scripts/device-flow.mjs show
 *   node scripts/device-flow.mjs sign <nonce> [device-id] [unix-timestamp]
 *
 * The key file is written to the collection root as .device-key.json and is
 * ignored by git. Keep it private; it is the demo device's private key.
 */

import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const collectionRoot = path.resolve(__dirname, "..");
const keyFile = path.join(collectionRoot, ".device-key.json");
const defaultDeviceId = "manual-device-001";

function init(deviceId = defaultDeviceId, force = false) {
  if (fs.existsSync(keyFile) && !force) {
    console.error(`Refusing to overwrite ${keyFile}. Use --force to rotate the key.`);
    process.exit(1);
  }

  const { publicKey, privateKey } = crypto.generateKeyPairSync("ed25519");
  const spki = publicKey.export({ type: "spki", format: "der" });
  const rawPublicKey = spki.subarray(spki.length - 32);
  const privateKeyPem = privateKey.export({ type: "pkcs8", format: "pem" });

  const data = {
    device_id: deviceId,
    public_key: rawPublicKey.toString("base64"),
    private_key_pem: privateKeyPem
  };

  fs.writeFileSync(keyFile, JSON.stringify(data, null, 2) + "\n", { mode: 0o600 });

  console.log(`Wrote ${keyFile}`);
  console.log(`device_id:        ${data.device_id}`);
  console.log(`device_public_key: ${data.public_key}`);
  console.log("");
  console.log("Update the local Bruno environment with:");
  console.log(`  device_id:         ${data.device_id}`);
  console.log(`  device_public_key: ${data.public_key}`);
}

function readKeyFile() {
  if (!fs.existsSync(keyFile)) {
    console.error(`Missing ${keyFile}. Run: node scripts/device-flow.mjs init`);
    process.exit(1);
  }
  return JSON.parse(fs.readFileSync(keyFile, "utf8"));
}

function show() {
  const data = readKeyFile();
  console.log(`device_id:         ${data.device_id}`);
  console.log(`device_public_key: ${data.public_key}`);
}

function sign(nonce, deviceId, timestamp) {
  if (!nonce) {
    console.error("Usage: node scripts/device-flow.mjs sign <nonce> [device-id] [unix-timestamp]");
    process.exit(1);
  }

  const data = readKeyFile();
  const id = deviceId || data.device_id;
  const ts = timestamp ? Number(timestamp) : Math.floor(Date.now() / 1000);
  const payload = `${nonce}:${id}:${ts}`;

  const signature = crypto
    .sign(null, Buffer.from(payload), data.private_key_pem)
    .toString("base64");

  console.log(JSON.stringify({ device_id: id, timestamp: ts, signature }, null, 2));
  console.log("");
  console.log("Or set these variables in the Bruno environment:");
  console.log(`  device_id:        ${id}`);
  console.log(`  verify_timestamp: ${ts}`);
  console.log(`  verify_signature: ${signature}`);
}

const [command, ...args] = process.argv.slice(2);
const force = args.includes("--force");

switch (command) {
  case "init":
    init(args.find((a) => !a.startsWith("--")), force);
    break;
  case "show":
    show();
    break;
  case "sign":
    sign(args[0], args[1], args[2]);
    break;
  default:
    console.error("Usage: node scripts/device-flow.mjs <init|show|sign> ...");
    process.exit(1);
}
