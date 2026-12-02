<script lang="ts">
  import { api, type ClassSummary } from "$lib/api";
  import { handleError, requireLogin } from "$lib/auth";
  import BottomNav from "$lib/BottomNav.svelte";
  import { DAYS, hhmm, subjectTone } from "$lib/time";
  import Icon from "$lib/ui/Icon.svelte";
  import Segmented from "$lib/ui/Segmented.svelte";
  import TabHeader from "$lib/ui/TabHeader.svelte";

  let classes = $state<ClassSummary[] | null>(null);
  let error = $state("");

  const today = new Date().getDay();
  // Monday to Friday always, plus Saturday/Sunday only when lessons fall on them
  const days = $derived(
    [...new Set([1, 2, 3, 4, 5, ...(classes ?? []).map((c) => c.day_of_week)])].sort((a, b) => ((a + 6) % 7) - ((b + 6) % 7)),
  );
  let day = $state(String(today === 0 || today === 6 ? 1 : today));
  const shown = $derived((classes ?? []).filter((c) => c.day_of_week === Number(day)).sort((a, b) => a.start_time.localeCompare(b.start_time)));

  $effect(() => {
    if (!requireLogin()) return;
    api<ClassSummary[]>("/schedules")
      .then((list) => (classes = list))
      .catch((e) => handleError(e, (m) => (error = m)));
  });
</script>

<svelte:head><title>Jadwal · HadirKu</title></svelte:head>

<TabHeader title="Jadwal pelajaran" sub="Kehadiranmu per mata pelajaran ada di tiap baris">
  <Segmented
    label="Pilih hari"
    options={days.map((d) => ({ value: String(d), label: DAYS[d].slice(0, 3) }))}
    bind:value={day}
  />
</TabHeader>

<main class="mx-auto max-w-[430px] pb-24">
  <div class="flex items-center justify-between px-5 pt-3 pb-1">
    <h2 class="text-sm font-semibold text-ink-2">{DAYS[Number(day)]}{Number(day) === today ? " · hari ini" : ""}</h2>
    <a href="/cari" class="-mr-3 inline-flex h-12 items-center gap-1.5 px-3 text-sm font-semibold text-action hover:underline">
      <Icon name="search" size={18} />Cari
    </a>
  </div>
  {#if error}
    <p role="alert" class="m-5 rounded-[var(--radius-control)] bg-absent-soft p-3 text-sm font-semibold text-absent-ink">{error}</p>
  {:else if classes === null}
    <p class="px-5 text-sm text-ink-2">Memuat jadwal…</p>
  {:else if shown.length === 0}
    <p class="mx-5 rounded-[var(--radius-card)] border border-dashed border-rule p-6 text-center text-sm text-ink-2">
      {classes.length ? "Tidak ada pelajaran di hari ini" : "Belum ada jadwal. Jadwal muncul setelah kamu terdaftar di kelas"}
    </p>
  {:else}
    <ol class="border-t border-rule">
      {#each shown as c (c.id)}
        <li class="border-b border-rule">
          <a href="/kelas/{c.id}" class="grid grid-cols-[68px_1fr_auto] items-start transition-colors hover:bg-raised">
            <span class="pt-4 pl-5 text-sm font-bold">{hhmm(c.start_time)}<span class="block font-normal text-ink-3">{hhmm(c.end_time)}</span></span>
            <span class="min-w-0 border-l border-rule py-4 pl-3">
              <span class="flex items-center gap-2 font-bold">
                <span class="size-2.5 shrink-0 rounded-[2px]" style="background: {subjectTone(c.subject)}"></span>
                <span class="truncate">{c.subject}</span>
              </span>
              <span class="mt-1 block truncate text-sm text-ink-2">{[c.teacher, c.room].filter(Boolean).join(" · ")}</span>
            </span>
            <span class="py-4 pr-5 pl-2 text-right">
              <span class="block font-bold">{c.percent === null ? "–" : `${c.percent}%`}</span>
              <span class="block text-[13px] text-ink-3">{c.attended}/{c.meetings} hadir</span>
            </span>
          </a>
        </li>
      {/each}
    </ol>
  {/if}
</main>

<BottomNav />
