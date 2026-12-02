<script lang="ts">
  import type { Snippet } from "svelte";

  // Green band for the four main tabs (no back button)
  let { title, sub, children }: { title: string; sub?: string; children?: Snippet } = $props();
</script>

<header class="bg-band px-5 pt-[max(env(safe-area-inset-top),20px)] pb-5 text-band-ink">
  <div class="mx-auto max-w-[390px]">
    <h1 class="text-[22px] font-bold">{title}</h1>
    {#if sub}<p class="mt-1 text-sm text-band-ink-2">{sub}</p>{/if}
    {#if children}<div class="mt-4">{@render children()}</div>{/if}
  </div>
</header>
