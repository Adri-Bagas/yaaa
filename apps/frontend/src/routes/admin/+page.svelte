<script lang="ts">
  import { MediaQuery } from "svelte/reactivity";
  import { goto } from "$app/navigation";

  // Phone: the layout shows the section list here. Desktop: open the first section.
  const wide = new MediaQuery("min-width: 1024px");
  $effect(() => {
    if (wide.current) goto("/admin/tahun-ajaran", { replaceState: true });
  });
</script>
