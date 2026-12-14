import { api } from "./api";

type Device = { id: string; key: CryptoKey };
type LoginChallenge =
  | { status: "enroll_required"; enrollment_token: string }
  | { status: "challenge_required"; nonce: string };

export class DeviceLoginError extends Error {}

function deviceStore(email: string, device?: Device): Promise<Device | undefined> {
  return new Promise((resolve, reject) => {
    const open = indexedDB.open("hadirku-devices", 1);
    open.onupgradeneeded = () => open.result.createObjectStore("devices");
    open.onerror = () => reject(open.error);
    open.onsuccess = () => {
      const db = open.result;
      const tx = db.transaction("devices", device ? "readwrite" : "readonly");
      const store = tx.objectStore("devices");
      const request = device ? store.put(device, email) : store.get(email);
      tx.oncomplete = () => {
        db.close();
        resolve(device ?? request.result);
      };
      tx.onabort = () => {
        db.close();
        reject(tx.error);
      };
    };
  });
}

function base64(bytes: ArrayBuffer): string {
  return btoa(String.fromCharCode(...new Uint8Array(bytes)));
}

async function authenticate(email: string, password: string) {
  const device = await deviceStore(email);
  const challenge = await api<LoginChallenge>("/auth/login", {
    method: "POST",
    body: JSON.stringify({ email, password, uid: device?.id }),
  });

  if (challenge.status === "enroll_required") {
    const pair = await crypto.subtle.generateKey("Ed25519", false, ["sign", "verify"]);
    const publicKey = await crypto.subtle.exportKey("raw", pair.publicKey);
    const id = crypto.randomUUID();

    // Persist the private key before the server binds the account to it.
    await deviceStore(email, { id, key: pair.privateKey });
    return api<{ token: string }>("/auth/devices", {
      method: "POST",
      headers: { authorization: `Bearer ${challenge.enrollment_token}` },
      body: JSON.stringify({ device_id: id, public_key: base64(publicKey), device_name: "HadirKu" }),
    });
  }

  if (challenge.status !== "challenge_required" || !device) {
    throw new DeviceLoginError("Verifikasi perangkat gagal. Coba masuk lagi.");
  }

  const timestamp = Math.floor(Date.now() / 1000);
  const payload = new TextEncoder().encode(`${challenge.nonce}:${device.id}:${timestamp}`);
  const signature = await crypto.subtle.sign("Ed25519", device.key, payload);
  return api<{ token: string }>("/auth/verify", {
    method: "POST",
    body: JSON.stringify({ device_id: device.id, timestamp, signature: base64(signature) }),
  });
}

export async function loginDevice(email: string, password: string) {
  if (!globalThis.crypto?.subtle || !navigator.locks || !globalThis.indexedDB) {
    throw new DeviceLoginError("Masuk lewat aplikasi HadirKu untuk desktop atau mobile.");
  }

  const account = email.trim().toLowerCase();
  try {
    return await navigator.locks.request(`hadirku-login:${account}`, () => authenticate(account, password));
  } catch (error) {
    if (error instanceof DOMException && error.name === "NotSupportedError") {
      throw new DeviceLoginError("Perangkat ini belum mendukung verifikasi perangkat. Perbarui aplikasi lalu coba lagi.");
    }
    if (error instanceof DOMException) {
      throw new DeviceLoginError("Penyimpanan perangkat gagal. Izinkan penyimpanan aplikasi lalu coba lagi.");
    }
    throw error;
  }
}
