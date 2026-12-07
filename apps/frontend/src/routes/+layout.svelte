<script lang="ts">
  import "../app.css";
  import { theme } from "$lib/theme.svelte";
  let { children } = $props();

  theme.apply();

  // PWA: offline app shell for the browser build. Tauri ships its own files, so it needs no service worker.
  if (!import.meta.env.DEV && "serviceWorker" in navigator && !("__TAURI_INTERNALS__" in window)) {
    navigator.serviceWorker.register("/service-worker.js").catch(() => {});
  }
</script>

{@render children()}
