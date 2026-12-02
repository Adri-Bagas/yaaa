<script lang="ts">
  import type { Snippet } from "svelte";

  // An admin section: the list on rules, and its form beside it (desktop) or under it (phone)
  let {
    title,
    hint,
    tools,
    list,
    form,
  }: { title: string; hint?: string; tools?: Snippet; list: Snippet; form?: Snippet } = $props();

  let aside = $state<HTMLElement>();
  // On phones the form sits under a long list: picking a row (an aria-pressed button) scrolls to the form
  function showForm(e: MouseEvent) {
    if (!aside || window.matchMedia("(min-width: 1024px)").matches) return;
    if (!(e.target as HTMLElement).closest("button[aria-pressed]")) return;
    requestAnimationFrame(() => aside?.scrollIntoView({ behavior: "smooth", block: "start" }));
  }
</script>

<div class="lg:grid lg:grid-cols-[minmax(0,1fr)_360px] lg:items-start lg:gap-8">
  <!-- svelte-ignore a11y_click_events_have_key_events, a11y_no_noninteractive_element_interactions -->
  <section aria-labelledby="section-title" class="min-w-0 pt-5" onclick={showForm}>
    <div class="flex flex-wrap items-end justify-between gap-3 px-5 pb-3 lg:px-0">
      <div>
        <h2 id="section-title" class="text-lg font-bold">{title}</h2>
        {#if hint}<p class="mt-0.5 text-sm text-ink-2">{hint}</p>{/if}
      </div>
      {#if tools}{@render tools()}{/if}
    </div>
    {@render list()}
  </section>
  {#if form}
    <aside bind:this={aside} class="mt-8 border-t border-rule px-5 pt-5 lg:sticky lg:top-0 lg:mt-0 lg:border-t-0 lg:border-l lg:pr-0 lg:pl-8">
      {@render form()}
    </aside>
  {/if}
</div>
