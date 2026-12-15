<script lang="ts">
  import { goto } from "$app/navigation";
  import type { Snippet } from "svelte";
  import Icon from "$lib/ui/Icon.svelte";

  // Green band for sub-pages: back button, title, optional line under it
  let { title, sub, backHref, children }: { title: string; sub?: string; backHref?: string; children?: Snippet } = $props();

  function goBack() {
    if (backHref) void goto(backHref);
    else history.back();
  }
</script>

<header class="bg-band px-2 pt-[calc(var(--safe-top)+12px)] pb-4 text-band-ink">
  <div class="mx-auto flex max-w-[430px] items-center gap-1">
    <button
      type="button"
      aria-label="Kembali"
      onclick={goBack}
      class="flex size-12 shrink-0 items-center justify-center rounded-full transition-colors hover:bg-white/10"
    >
      <Icon name="back" size={22} />
    </button>
    <div class="min-w-0">
      <h1 class="truncate text-lg font-bold">{title}</h1>
      {#if sub}<p class="truncate text-[13px] text-band-ink-2">{sub}</p>{/if}
    </div>
  </div>
  {#if children}
    <div class="mx-auto max-w-[430px] px-3 pt-3">{@render children()}</div>
  {/if}
</header>
