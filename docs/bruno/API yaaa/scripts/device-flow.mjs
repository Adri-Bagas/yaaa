#!/usr/bin/env node
/**
 * Helper for the yaaa Ed25519 device flow in Bruno.
 *
 * Usage:
 *   node scripts/device-flow.mjs init [device-id]
 *   node scripts/device-flow.mjs show
 *   node scripts/device-flow.mjs sign <nonce> [device-id] [unix-timestamp]
 *   node scripts/device-flow.mjs sign-checkin <schedule_id> [latitude longitude accuracy]
 *   node scripts/device-flow.mjs sign-request <kind> <start_date> <reason> [--end=YYYY-MM-DD] [--file=path]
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
const fileTypes = {
  ".pdf": "application/pdf",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".png": "image/png"
};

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

function requestHeaders(data, action, contentSha256, timestamp, requestNonce) {
  const ts = timestamp ?? Math.floor(Date.now() / 1000);
  const nonce = requestNonce ?? crypto.randomBytes(24).toString("base64url");
  const payload = [
    "yaaa-request-v1",
    "POST",
    action,
    data.device_id,
    String(ts),
    nonce,
    contentSha256
  ].join("\n");

  const signature = crypto
    .sign(null, Buffer.from(payload), data.private_key_pem)
    .toString("base64");

  return {
    "X-Device-Timestamp": String(ts),
    "X-Device-Nonce": nonce,
    "X-Device-Signature": signature
  };
}

function signCheckIn(scheduleId, latitude, longitude, accuracy) {
  if (!scheduleId) {
    console.error("Usage: node scripts/device-flow.mjs sign-checkin <schedule_id> [latitude longitude accuracy]");
    process.exit(1);
  }

  const hasLocation = [latitude, longitude, accuracy].some((value) => value !== undefined);
  if (hasLocation && [latitude, longitude, accuracy].some((value) => value === undefined)) {
    console.error("Location needs all three values: latitude longitude accuracy");
    process.exit(1);
  }

  const body = { schedule_id: Number(scheduleId) };
  if (hasLocation) {
    body.latitude = Number(latitude);
    body.longitude = Number(longitude);
    body.accuracy = Number(accuracy);
  }

  const bodyText = JSON.stringify(body);
  const contentSha256 = crypto.createHash("sha256").update(bodyText).digest("hex");
  const data = readKeyFile();
  const headers = requestHeaders(data, "attendance.check_in", contentSha256);

  console.log(JSON.stringify({ body: bodyText, content_sha256: contentSha256, headers }, null, 2));
  console.log("");
  console.log("Send the body exactly as printed. Reformatting it changes the digest.");
}

function signRequest(kind, startDate, reason, endDate, filePath) {
  if (!kind || !startDate || !reason) {
    console.error("Usage: node scripts/device-flow.mjs sign-request <kind> <start_date> <reason> [--end=YYYY-MM-DD] [--file=path]");
    process.exit(1);
  }

  if (!["excused", "sick"].includes(kind)) {
    console.error("kind must be excused or sick");
    process.exit(1);
  }

  let fileName = "";
  let fileType = "";
  let fileSha256 = "";

  if (filePath) {
    const extension = path.extname(filePath).toLowerCase();
    fileType = fileTypes[extension];
    if (!fileType) {
      console.error(`Unsupported proof file type: ${extension}`);
      process.exit(1);
    }

    fileName = path.basename(filePath);
    fileSha256 = crypto.createHash("sha256").update(fs.readFileSync(filePath)).digest("hex");
  }

  const canonical = JSON.stringify({
    kind,
    start_date: startDate,
    end_date: endDate ?? "",
    reason,
    file_name: fileName,
    file_type: fileType,
    file_sha256: fileSha256
  });
  const contentSha256 = crypto.createHash("sha256").update(canonical).digest("hex");
  const data = readKeyFile();
  const headers = requestHeaders(data, "attendance_request.create", contentSha256);

  console.log(JSON.stringify({
    canonical,
    content_sha256: contentSha256,
    headers,
    form: {
      kind,
      start_date: startDate,
      end_date: endDate ?? "",
      reason,
      file: filePath ?? ""
    }
  }, null, 2));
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
  case "sign-checkin":
    signCheckIn(args[0], args[1], args[2], args[3]);
    break;
  case "sign-request": {
    const positional = args.filter((arg) => !arg.startsWith("--"));
    const flag = (name) => {
      const prefix = `--${name}=`;
      const value = args.find((arg) => arg.startsWith(prefix));
      return value ? value.slice(prefix.length) : undefined;
    };
    signRequest(positional[0], positional[1], positional[2], flag("end"), flag("file"));
    break;
  }
  default:
    console.error("Usage: node scripts/device-flow.mjs <init|show|sign|sign-checkin|sign-request> ...");
    process.exit(1);
}
