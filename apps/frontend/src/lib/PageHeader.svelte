<script lang="ts">
  let { title }: { title: string } = $props();
</script>

<header class="flex items-center gap-3 pt-2">
  <button
    type="button"
    aria-label="Kembali"
    onclick={() => history.back()}
    class="flex size-10 shrink-0 items-center justify-center rounded-full border border-border bg-background"
  >
    <img src="/icons/chevron-left.svg" alt="" width="22" height="22" class="icon-ink" />
  </button>
  <h1 class="text-lg font-bold">{title}</h1>
</header>
