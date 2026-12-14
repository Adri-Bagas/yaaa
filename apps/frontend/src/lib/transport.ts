import { invoke } from "@tauri-apps/api/core";
import { loginDevice } from "./device-login";

// What came back from the server: the status and the parsed body (or a file for downloads)
export type Reply = { status: number; body: unknown; file?: Blob };

// How requests reach the backend. Desktop and mobile builds go through Rust, which holds the device key and JWT; the local preview uses fetch
export abstract class Transport {
  abstract send(path: string, init: RequestInit, token: string | null): Promise<Reply>;
  abstract download(path: string, token: string | null): Promise<Reply>;
  // A successful reply carries `token` when the JWT is the WebView's to keep
  abstract login(email: string, password: string): Promise<Reply>;
  abstract logout(): Promise<void>;
}

export class HttpTransport extends Transport {
  constructor(private base: string) {
    super();
  }

  #fetch(path: string, init: RequestInit, token: string | null) {
    return fetch(this.base + path, {
      ...init,
      headers: {
        // FormData sets its own multipart content-type
        ...(init.body instanceof FormData ? {} : { "content-type": "application/json" }),
        ...(token ? { authorization: `Bearer ${token}` } : {}),
        ...init.headers,
      },
    });
  }

  async send(path: string, init: RequestInit, token: string | null): Promise<Reply> {
    const res = await this.#fetch(path, init, token);
    return { status: res.status, body: await res.json().catch(() => ({})) };
  }

  async download(path: string, token: string | null): Promise<Reply> {
    const res = await this.#fetch(path, {}, token);
    if (!res.ok) return { status: res.status, body: await res.json().catch(() => ({})) };
    return { status: res.status, body: null, file: await res.blob() };
  }

  async login(email: string, password: string): Promise<Reply> {
    return { status: 200, body: await loginDevice(email, password) };
  }

  async logout() {}
}

type RustReply = { status: number; data: unknown; raw: unknown };
type RustDownloadReply = {
  status: number;
  contentType: string | null;
  fileBase64: string | null;
  body: unknown;
};

async function base64(file: File) {
  const bytes = new Uint8Array(await file.arrayBuffer());
  let text = "";
  // Chunked so a 5 MB file does not overflow the argument list
  for (let i = 0; i < bytes.length; i += 0x8000) text += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(text);
}

// Every request goes through Rust `invoke` commands (src-tauri/src/commands.rs), so there is no CORS and the key never enters the WebView
export class TauriTransport extends Transport {
  #restored: Promise<unknown> | null = null;

  // After a restart Rust has no JWT in memory until restore_session loads the cached one
  #ready() {
    return (this.#restored ??= invoke("restore_session").catch(() => false));
  }

  async #invoke(command: string, args: Record<string, unknown>): Promise<Reply> {
    try {
      const reply = await invoke<RustReply>(command, args);
      return { status: reply.status, body: reply.raw === "" ? {} : reply.raw };
    } catch (error) {
      // Rust returns Err only when the request never got an answer
      console.error(`[tauri:${command}] failed:`, error);
      return { status: 0, body: { error: String(error) } };
    }
  }

  async send(path: string, init: RequestInit): Promise<Reply> {
    await this.#ready();
    if (init.body instanceof FormData) return this.#submitRequest(path, init.body);
    return this.#invoke("api_call", {
      method: init.method ?? "GET",
      path,
      body: typeof init.body === "string" ? JSON.parse(init.body) : null,
    });
  }

  async download(path: string): Promise<Reply> {
    await this.#ready();
    try {
      const reply = await invoke<RustDownloadReply>("download_file", { path });
      if (reply.status < 200 || reply.status >= 300) return { status: reply.status, body: reply.body };
      // Rust hands the file over base64-encoded so a PDF or photo survives the bridge
      const bytes = Uint8Array.from(atob(reply.fileBase64 ?? ""), (c) => c.charCodeAt(0));
      return {
        status: reply.status,
        body: null,
        file: new Blob([bytes], { type: reply.contentType ?? "application/octet-stream" }),
      };
    } catch (error) {
      console.error("[tauri:download_file] failed:", error);
      return { status: 0, body: { error: String(error) } };
    }
  }

  // Multipart is signed in Rust, so the only multipart endpoint has its own command
  async #submitRequest(path: string, form: FormData): Promise<Reply> {
    if (path !== "/attendance-requests") return { status: 0, body: { error: "unsupported_upload" } };
    const file = form.get("file");
    const hasFile = file instanceof File;
    return this.#invoke("submit_attendance_request", {
      kind: form.get("kind"),
      startDate: form.get("start_date"),
      endDate: form.get("end_date"),
      reason: form.get("reason"),
      fileName: hasFile ? file.name : null,
      fileType: hasFile ? file.type : null,
      fileBase64: hasFile ? await base64(file) : null,
    });
  }

  async login(email: string, password: string): Promise<Reply> {
    this.#restored = Promise.resolve(true);
    return this.#invoke("login_and_enroll", { email, password, deviceName: "HadirKu" });
  }

  async logout() {
    await invoke("logout").catch(() => {});
  }
}
