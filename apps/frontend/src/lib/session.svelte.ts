import type { User } from "./api";

export const isTauri = typeof window !== "undefined" && "__TAURI_INTERNALS__" in window;

function read(key: string): string | null {
  try {
    return localStorage.getItem(key);
  } catch {
    return null;
  }
}

function write(key: string, value: string | null) {
  try {
    if (value === null) localStorage.removeItem(key);
    else localStorage.setItem(key, value);
  } catch {
    // Storage blocked: the session lasts until the tab closes
  }
}

// The signed-in user. In the browser the JWT lives here too; inside Tauri the JWT stays in Rust, so token is null
export class Session {
  #token = $state<string | null>(read("token"));
  #user = $state<User | null>(JSON.parse(read("user") ?? "null"));

  get token() {
    return this.#token;
  }

  get user() {
    return this.#user;
  }

  get signedIn() {
    return this.#user !== null && (isTauri || this.#token !== null);
  }

  // Without a token, the current one is kept (used to refresh the stored roles)
  save(user: User, token: string | null = this.#token) {
    this.#user = user;
    this.#token = token;
    this.#persist();
  }

  clear() {
    this.#user = null;
    this.#token = null;
    this.#persist();
  }

  #persist() {
    write("token", this.#token);
    write("user", this.#user && JSON.stringify(this.#user));
  }
}

export const session = new Session();
