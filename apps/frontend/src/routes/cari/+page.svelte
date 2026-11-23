<script lang="ts">
  import { api, type ClassSummary } from "$lib/api";
  import { handleError, requireLogin } from "$lib/auth";
  import PageHeader from "$lib/PageHeader.svelte";

  const DAYS = ["Minggu", "Senin", "Selasa", "Rabu", "Kamis", "Jumat", "Sabtu"];

  let classes = $state<ClassSummary[] | null>(null);
  let query = $state("");
  let error = $state("");

  const results = $derived.by(() => {
    const q = query.trim().toLowerCase();
    if (!classes || !q) return [];
    return classes.filter((c) => [c.subject, c.teacher, c.room, DAYS[c.day_of_week]].some((v) => v?.toLowerCase().includes(q)));
  });

  $effect(() => {
    if (!requireLogin()) return;
    api<ClassSummary[]>("/schedules")
      .then((list) => (classes = list))
      .catch((e) => handleError(e, (m) => (error = m)));
  });
</script>

<div class="min-h-dvh bg-surface">
  <main class="mx-auto flex max-w-[430px] flex-col gap-3.5 px-5 pt-10 pb-8">
    <PageHeader title="Cari Pertemuan" />

    <label class="flex h-12 items-center gap-2 rounded-[14px] border border-border bg-background px-4 focus-within:border-primary">
      <img src="/icons/search.svg" alt="" width="18" height="18" />
      <input
        type="search"
        bind:value={query}
        aria-label="Cari mata pelajaran, guru, ruang, atau hari"
        placeholder="Cari mata pelajaran, guru, hari…"
        class="min-w-0 flex-1 bg-transparent text-sm outline-none placeholder:text-text-secondary"
      />
    </label>

    {#if error}
      <p role="alert" class="rounded-[14px] bg-danger-soft p-3 text-[13px] text-danger-text">{error}</p>
    {:else if query.trim()}
      <p class="text-xs font-medium text-text-secondary" aria-live="polite">Hasil ({results.length})</p>
      {#each results as c (c.id)}
        <a href="/kelas/{c.id}" class="flex items-center gap-3 rounded-[14px] border border-border bg-background p-3.5">
          <span class="flex min-w-0 flex-1 flex-col gap-0.5">
            <span class="truncate text-sm font-semibold">{c.subject}</span>
            <span class="truncate text-[11px] text-text-secondary">
              {DAYS[c.day_of_week]} · {c.start_time.replace(":", ".")}{c.teacher ? ` · ${c.teacher}` : ""}
            </span>
          </span>
          <span class="text-[13px] font-semibold text-primary">Pilih</span>
        </a>
      {/each}
    {/if}
  </main>
</div>
