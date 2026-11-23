<script lang="ts">
  import { api, type Attendance, type ClassSummary } from "$lib/api";
  import { handleError, requireLogin } from "$lib/auth";
  import BottomNav from "$lib/BottomNav.svelte";
  import { monthly, totals } from "$lib/stats";

  let history = $state<Attendance[] | null>(null);
  let classes = $state<ClassSummary[]>([]);
  let error = $state("");
  let selected = $state<number | null>(null);

  const t = $derived(totals(history ?? [], classes));
  const months = $derived(monthly(history ?? []));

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
  <main class="mx-auto flex max-w-[430px] flex-col gap-3.5 px-5 pt-12 pb-24">
    <h1 class="text-2xl font-bold">Statistik</h1>

    {#if error}
      <p role="alert" class="rounded-[14px] bg-danger-soft p-3 text-[13px] text-danger-text">{error}</p>
    {:else if history === null}
      <p class="text-[13px] text-text-secondary">Memuat statistik…</p>
    {:else}
      <div class="flex gap-2.5">
        {#each [[t.attended, "Kelas dihadiri"], [t.percent === null ? "–" : `${t.percent}%`, "Rata-rata hadir"], [`${t.hours} jam`, "Total jam belajar"]] as [value, label]}
          <div class="flex flex-1 flex-col gap-0.5 rounded-2xl border border-border bg-background p-3">
            <span class="text-lg font-bold text-primary">{value}</span>
            <span class="text-[10px] text-text-secondary">{label}</span>
          </div>
        {/each}
      </div>

      <section class="flex flex-col gap-3 rounded-2xl border border-border bg-background p-4">
        <h2 class="text-[13px] font-semibold">Kehadiran per bulan</h2>
        <div class="flex h-[130px] items-end justify-between">
          {#each months as m, i}
            <div class="relative flex flex-col items-center gap-1">
              {#if selected === i}
                <span class="absolute -top-6 rounded-lg bg-text-primary px-2 py-1 text-[11px] font-semibold whitespace-nowrap text-background">
                  {m.percent === null ? "Tidak ada data" : `${m.percent}%`}
                </span>
              {/if}
              <button
                type="button"
                aria-label="{m.label}: {m.percent === null ? 'tidak ada data' : `${m.percent}% hadir`}"
                aria-pressed={selected === i}
                onclick={() => (selected = selected === i ? null : i)}
                class="w-[30px] rounded-lg {selected === i ? 'bg-primary' : 'bg-primary-soft'}"
                style="height: {Math.max(m.percent ?? 0, 4)}px"
              ></button>
              <span class="text-[10px] text-text-secondary">{m.label}</span>
            </div>
          {/each}
        </div>
      </section>

      <section class="flex flex-col gap-2.5 rounded-2xl border border-border bg-background p-4">
        <h2 class="text-[13px] font-semibold">Per mata pelajaran</h2>
        {#each classes as c (c.id)}
          <div class="flex items-center gap-2.5">
            <span class="w-[70px] truncate text-xs font-medium">{c.subject}</span>
            <span class="h-2 flex-1 overflow-hidden rounded bg-surface">
              <span class="block h-2 {(c.percent ?? 0) >= 75 ? 'bg-success' : 'bg-warning'}" style="width: {c.percent ?? 0}%"></span>
            </span>
            <span class="text-xs font-semibold">{c.percent === null ? "–" : `${c.percent}%`}</span>
          </div>
        {:else}
          <p class="text-[13px] text-text-secondary">Belum ada jadwal kelas.</p>
        {/each}
      </section>

      <a href="/statistik/semester" class="flex h-[52px] items-center justify-center rounded-2xl border-[1.5px] border-primary bg-background text-base font-semibold text-primary">
        Bandingkan Semester
      </a>
    {/if}
  </main>
</div>

<BottomNav />
