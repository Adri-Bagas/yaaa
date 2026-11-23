<script lang="ts">
  import "../app.css";
  import { isDark, setDark } from "$lib/theme";
  let { children } = $props();

  setDark(isDark());
</script>

{@render children()}
