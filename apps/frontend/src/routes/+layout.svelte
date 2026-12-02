<script lang="ts">
  import "../app.css";
  import { isDark, setDark } from "$lib/theme";
  let { children } = $props();

  setDark(isDark());

  // PWA: offline app shell for the browser build. Tauri ships its own files, so it needs no service worker.
  if (!import.meta.env.DEV && "serviceWorker" in navigator && !("__TAURI_INTERNALS__" in window)) {
    navigator.serviceWorker.register("/service-worker.js").catch(() => {});
  }
</script>

{@render children()}
