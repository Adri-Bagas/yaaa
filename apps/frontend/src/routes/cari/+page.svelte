<script lang="ts">
  import { api, type ClassSummary } from "$lib/api";
  import { handleError, requireLogin } from "$lib/auth";
  import PageHeader from "$lib/PageHeader.svelte";
  import { DAYS, hhmm, subjectTone } from "$lib/time";
  import Icon from "$lib/ui/Icon.svelte";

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

<svelte:head><title>Cari pelajaran · HadirKu</title></svelte:head>

<PageHeader title="Cari pelajaran">
  <label class="flex h-12 items-center gap-2 rounded-[var(--radius-control)] bg-raised px-3 text-ink focus-within:outline-2 focus-within:outline-offset-2 focus-within:outline-band-ink">
    <Icon name="search" size={20} class="shrink-0 text-ink-3" />
    <input
      type="search"
      bind:value={query}
      aria-label="Cari mata pelajaran, guru, ruang, atau hari"
      placeholder="Mata pelajaran, guru, ruang, hari"
      class="min-w-0 flex-1 bg-transparent text-[15px] outline-none placeholder:text-ink-3"
    />
  </label>
</PageHeader>

<main class="mx-auto max-w-[430px] pb-12">
  {#if error}
    <p role="alert" class="m-5 rounded-[var(--radius-control)] bg-absent-soft p-3 text-sm font-semibold text-absent-ink">{error}</p>
  {:else if query.trim()}
    <p class="px-5 pt-5 pb-2 text-sm font-semibold text-ink-2" aria-live="polite">
      {results.length ? `${results.length} pelajaran` : "Tidak ada yang cocok"}
    </p>
    <ul class="border-t border-rule">
      {#each results as c (c.id)}
        <li class="border-b border-rule">
          <a href="/kelas/{c.id}" class="flex min-h-16 items-center gap-3 px-5 py-3 transition-colors hover:bg-raised">
            <span class="size-2.5 shrink-0 rounded-[2px]" style="background: {subjectTone(c.subject)}"></span>
            <span class="min-w-0 flex-1">
              <span class="block truncate font-bold">{c.subject}</span>
              <span class="block truncate text-sm text-ink-2">{DAYS[c.day_of_week]} {hhmm(c.start_time)}{c.teacher ? ` · ${c.teacher}` : ""}</span>
            </span>
            <Icon name="next" size={18} class="shrink-0 text-ink-3" />
          </a>
        </li>
      {/each}
    </ul>
  {:else}
    <p class="px-5 pt-6 text-sm text-ink-2">Ketik nama pelajaran, guru, ruang, atau hari</p>
  {/if}
</main>
