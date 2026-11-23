<script lang="ts">
  import { api, type Attendance, type ClassSummary } from "$lib/api";
  import { handleError, requireLogin } from "$lib/auth";
  import PageHeader from "$lib/PageHeader.svelte";
  import { bySemester, totals } from "$lib/stats";

  let history = $state<Attendance[] | null>(null);
  let classes = $state<ClassSummary[]>([]);
  let error = $state("");
  let pair = $state(0);

  const semesters = $derived(bySemester(history ?? []).map((s) => ({ label: s.label, ...totals(s.rows, classes) })));
  // Each tab compares one semester with the one before it (at most two tabs, like the design)
  const pairs = $derived(semesters.slice(0, 3).flatMap((s, i) => (semesters[i + 1] ? [[s, semesters[i + 1]]] : [])).slice(0, 2));
  const current = $derived(pairs[pair]);
  const diff = $derived(current && current[0].percent !== null && current[1].percent !== null ? current[0].percent - current[1].percent : null);

  $effect(() => {
    if (!requireLogin()) return;
    Promise.all([api<Attendance[]>("/attendances"), api<ClassSummary[]>("/schedules")])
      .then(([a, c]) => {
        history = a;
        classes = c;
      })
      .catch((e) => handleError(e, (m) => (error = m)));
  });
</script>

<div class="min-h-dvh bg-surface">
  <main class="mx-auto flex max-w-[430px] flex-col gap-3.5 px-5 pt-10 pb-8">
    <PageHeader title="Perbandingan Semester" />

    {#if error}
      <p role="alert" class="rounded-[14px] bg-danger-soft p-3 text-[13px] text-danger-text">{error}</p>
    {:else if history === null}
      <p class="text-[13px] text-text-secondary">Memuat data…</p>
    {:else if !current}
      <p class="rounded-2xl border border-border bg-background p-4 text-[13px] text-text-secondary">
        Perbandingan muncul setelah kamu punya data kehadiran di dua semester.
      </p>
    {:else}
      <div class="flex gap-2 overflow-x-auto" role="tablist">
        {#each pairs as [a, b], i}
          <button
            type="button"
            role="tab"
            aria-selected={pair === i}
            onclick={() => (pair = i)}
            class="shrink-0 rounded-full px-3.5 py-[7px] text-[13px] font-medium {pair === i ? 'bg-primary text-white' : 'border border-border bg-surface text-text-secondary'}"
          >
            {a.label} vs {b.label.split(" ")[0]}
          </button>
        {/each}
      </div>

      <section class="flex flex-col gap-3 rounded-2xl border border-border bg-background p-4">
        <h2 class="text-[13px] font-semibold">Rata-rata kehadiran</h2>
        {#each current as s, i}
          <div class="flex items-center gap-2.5">
            <span class="w-[104px] text-xs font-medium">{s.label}</span>
            <span class="h-2 flex-1 overflow-hidden rounded bg-surface">
              <span class="block h-2 {i === 0 ? 'bg-primary' : 'bg-primary-soft'}" style="width: {s.percent ?? 0}%"></span>
            </span>
            <span class="text-xs font-semibold">{s.percent === null ? "–" : `${s.percent}%`}</span>
          </div>
        {/each}
      </section>

      {#if diff !== null}
        <section class="flex flex-col gap-1 rounded-2xl border border-border bg-background p-4">
          <span class="flex items-center gap-1.5">
            {#if diff >= 0}<img src="/icons/trend-up.svg" alt="" width="22" height="22" />{/if}
            <span class="text-2xl font-bold {diff >= 0 ? 'text-success-text' : 'text-danger-text'}">{diff > 0 ? "+" : ""}{diff}%</span>
          </span>
          <p class="text-xs text-text-secondary">
            {diff > 0 ? "Kehadiranmu naik dibanding semester lalu. Pertahankan!" : diff < 0 ? "Kehadiranmu turun dibanding semester lalu." : "Kehadiranmu sama dengan semester lalu."}
          </p>
        </section>
      {/if}

      <section class="flex flex-col gap-2.5 rounded-2xl border border-border bg-background p-4">
        <h2 class="text-[13px] font-semibold">Detail</h2>
        {#each [["Total jam belajar", `${current[0].hours} jam`, `${current[1].hours} jam`], ["Kelas dihadiri", current[0].attended, current[1].attended], ["Izin / Sakit", current[0].excused, current[1].excused]] as [label, now, before]}
          <div class="flex items-center gap-2.5 text-xs">
            <span class="flex-1 text-text-secondary">{label}</span>
            <span class="font-semibold text-primary">{now}</span>
            <span class="text-text-secondary">vs {before}</span>
          </div>
        {/each}
      </section>
    {/if}
  </main>
</div>
