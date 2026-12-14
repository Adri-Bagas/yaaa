<script lang="ts">
  // Small definition list for the profile pages: one card of label/value rows.
  let {
    title,
    rows,
  }: {
    title: string;
    rows: { label: string; value: string | number | null | undefined }[];
  } = $props();
</script>

<section class="rounded-[var(--radius-card)] border border-rule bg-raised p-5 shadow-[var(--shadow-card)]">
  <h3 class="text-base font-bold text-ink">{title}</h3>
  <dl class="mt-3 divide-y divide-rule text-sm">
    {#each rows as row (row.label)}
      <div class="flex items-start justify-between gap-4 py-2.5 first:pt-0 last:pb-0">
        <dt class="text-ink-3">{row.label}</dt>
        <dd class="text-right font-semibold text-ink">{row.value ?? "—"}</dd>
      </div>
    {/each}
  </dl>
</section>
