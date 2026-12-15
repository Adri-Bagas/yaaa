<script lang="ts">
  import { untrack } from "svelte";
  import "../app.css";
  import { comms } from "$lib/comms.svelte";
  import { isTauri } from "$lib/runtime";
  import { session } from "$lib/session.svelte";
  import { theme } from "$lib/theme.svelte";
  let { children } = $props();

  theme.apply();

  $effect(() => {
    if (!isTauri) return;
    if (session.signedIn) {
      void comms.init().then(() => {
        if (!comms.status.connected && !comms.connecting) {
          void comms.connect();
        }
      });
    } else {
      untrack(() => comms.reset());
    }
  });

  // Tauri ships its own files in the desktop and mobile builds, so they register no service worker.
  // This only covers the local preview used while developing.
  if (!import.meta.env.DEV && "serviceWorker" in navigator && !("__TAURI_INTERNALS__" in window)) {
    navigator.serviceWorker.register("/service-worker.js").catch(() => {});
  }
</script>

{@render children()}
