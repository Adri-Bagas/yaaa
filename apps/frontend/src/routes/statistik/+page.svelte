<script lang="ts">
  import { api, type Attendance, type ClassSummary } from "$lib/api";
  import { handleError, requireLogin } from "$lib/auth";
  import BottomNav from "$lib/BottomNav.svelte";
  import { monthly, totals } from "$lib/stats";
  import { subjectTone } from "$lib/time";
  import Icon from "$lib/ui/Icon.svelte";
  import TabHeader from "$lib/ui/TabHeader.svelte";

  let history = $state<Attendance[] | null>(null);
  let classes = $state<ClassSummary[]>([]);
  let error = $state("");

  const t = $derived(totals(history ?? [], classes));
  const months = $derived(monthly(history ?? []));
  const bySubject = $derived([...classes].sort((a, b) => (a.percent ?? 101) - (b.percent ?? 101)));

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

<svelte:head><title>Rekap · HadirKu</title></svelte:head>

<TabHeader title="Rekap kehadiran" sub="Dihitung dari semua presensimu yang tercatat" />

<main class="mx-auto flex max-w-[430px] flex-col gap-8 px-5 pt-6 pb-28">
  {#if error}
    <p role="alert" class="rounded-[var(--radius-control)] bg-absent-soft p-3 text-sm font-semibold text-absent-ink">{error}</p>
  {:else if history === null}
    <p class="text-sm text-ink-2">Memuat rekap…</p>
  {:else if history.length === 0}
    <p class="rounded-[var(--radius-card)] border border-dashed border-rule p-6 text-center text-sm text-ink-2">Rekap muncul setelah presensi pertamamu tercatat</p>
  {:else}
    <section aria-label="Ringkasan">
      <p class="text-lg leading-snug">
        Kamu hadir di <span class="font-bold">{t.attended}</span> dari <span class="font-bold">{history.length}</span> pertemuan
        <span class="font-bold">({t.percent}%)</span>
      </p>
      <p class="mt-1 text-[15px] text-ink-2">{t.excused} izin atau sakit · {t.hours} jam belajar tercatat</p>
    </section>

    <section>
      <h2 class="text-sm font-semibold">Kehadiran per bulan</h2>
      <div class="mt-4 flex h-40 items-end justify-between gap-2 border-b border-rule">
        {#each months as m, i (m.label)}
          {@const current = i === months.length - 1}
          <div class="flex h-full flex-1 flex-col items-center justify-end gap-1">
            <span class="text-[13px] font-semibold {current ? 'text-ink' : 'text-ink-3'}">{m.percent === null ? "–" : `${m.percent}%`}</span>
            <span
              class="w-full max-w-9 rounded-t-[3px] {current ? 'bg-action' : 'bg-rule'}"
              style="height: {m.percent === null ? 2 : Math.max(m.percent, 2)}px"
            ></span>
          </div>
        {/each}
      </div>
      <div class="mt-1.5 flex justify-between gap-2" aria-hidden="true">
        {#each months as m (m.label)}<span class="flex-1 text-center text-[13px] text-ink-3">{m.label}</span>{/each}
      </div>
    </section>

    <section>
      <h2 class="text-sm font-semibold">Per mata pelajaran</h2>
      <ul class="mt-2 border-t border-rule">
        {#each bySubject as c (c.id)}
          <li class="border-b border-rule py-3">
            <span class="flex items-center justify-between gap-3 text-sm">
              <span class="flex min-w-0 items-center gap-2">
                <span class="size-2.5 shrink-0 rounded-[2px]" style="background: {subjectTone(c.subject)}"></span>
                {c.subject}
              </span>
              <span class="shrink-0 font-bold">{c.percent === null ? "–" : `${c.percent}%`} <span class="font-normal text-ink-3">· {c.attended}/{c.meetings}</span></span>
            </span>
            <span class="mt-2 block h-1.5 overflow-hidden rounded-full bg-sunken">
              <span class="block h-full rounded-full {(c.percent ?? 0) >= 75 ? 'bg-present' : 'bg-ink-3'}" style="width: {c.percent ?? 0}%"></span>
            </span>
          </li>
        {/each}
      </ul>
    </section>

    <a href="/statistik/semester" class="flex h-12 items-center justify-between rounded-[var(--radius-control)] border border-rule bg-raised px-4 font-semibold transition-colors hover:bg-sunken">
      Bandingkan dengan semester lalu <Icon name="next" size={18} class="text-ink-3" />
    </a>
    <a href="/pengajuan" class="-mt-6 flex h-12 items-center justify-between rounded-[var(--radius-control)] border border-rule bg-raised px-4 font-semibold transition-colors hover:bg-sunken">
      Pengajuan izin dan sakit <Icon name="next" size={18} class="text-ink-3" />
    </a>
    <a href="/riwayat" class="-mt-6 flex h-12 items-center justify-between rounded-[var(--radius-control)] border border-rule bg-raised px-4 font-semibold transition-colors hover:bg-sunken">
      Riwayat presensi <Icon name="next" size={18} class="text-ink-3" />
    </a>
  {/if}
</main>

<BottomNav />
