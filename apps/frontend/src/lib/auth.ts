import { goto } from "$app/navigation";
import { ApiError, client, session } from "./api";
import { comms } from "./comms.svelte";
import { onboarding } from "./onboarding";

// Sends the user to /login when there is no session; returns false in that case.
export function requireLogin() {
  if (session.signedIn) return true;
  goto("/login", { replaceState: true });
  return false;
}

// Shared catch handler: 401 goes to /login, anything else becomes a message.
export function handleError(e: unknown, setError: (message: string) => void) {
  if (e instanceof ApiError && e.status === 401) goto("/login", { replaceState: true });
  else setError(e instanceof Error ? e.message : "Terjadi kesalahan");
}

export async function logout() {
  await client.logout();
  comms.reset();
  onboarding.reset();
  goto("/login", { replaceState: true });
}
