<script lang="ts">
  import type { Snippet } from "svelte";

  // Reusable admin section: header + tools bar and full-width list/table content
  let {
    title,
    hint,
    tools,
    list,
  }: {
    title: string;
    hint?: string;
    tools?: Snippet;
    list: Snippet;
  } = $props();
</script>

<div class="space-y-5">
  <div class="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
    <div class="min-w-0">
      <h2 id="section-title" class="text-xl font-bold tracking-tight text-ink sm:text-[22px]">
        {title}
      </h2>
      {#if hint}
        <p class="mt-0.5 text-sm text-ink-2">{hint}</p>
      {/if}
    </div>
    {#if tools}
      <div class="flex flex-wrap items-center gap-2.5">
        {@render tools()}
      </div>
    {/if}
  </div>

  <section aria-labelledby="section-title" class="min-w-0">
    {@render list()}
  </section>
</div>
