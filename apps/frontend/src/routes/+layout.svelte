<script lang="ts">
  import "../app.css";
  import { theme } from "$lib/theme.svelte";
  let { children } = $props();

  theme.apply();

  // Tauri ships its own files in the desktop and mobile builds, so they register no service worker.
  // This only covers the local preview used while developing.
  if (!import.meta.env.DEV && "serviceWorker" in navigator && !("__TAURI_INTERNALS__" in window)) {
    navigator.serviceWorker.register("/service-worker.js").catch(() => {});
  }
</script>

{@render children()}
