<script lang="ts">
  import { api, type Attendance, type ClassSummary } from "$lib/api";
  import { handleError, requireLogin } from "$lib/auth";
  import PageHeader from "$lib/PageHeader.svelte";
  import { bySemester, totals } from "$lib/stats";
  import Segmented from "$lib/ui/Segmented.svelte";

  let history = $state<Attendance[] | null>(null);
  let classes = $state<ClassSummary[]>([]);
  let error = $state("");
  let pair = $state("0");

  const semesters = $derived(bySemester(history ?? []).map((s) => ({ label: s.label, ...totals(s.rows, classes) })));
  // Each option compares one semester with the one before it (the two most recent comparisons)
  const pairs = $derived(semesters.slice(0, 3).flatMap((s, i) => (semesters[i + 1] ? [[s, semesters[i + 1]]] : [])).slice(0, 2));
  const current = $derived(pairs[Number(pair)]);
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

<svelte:head><title>Perbandingan semester · HadirKu</title></svelte:head>

<PageHeader title="Perbandingan semester" sub="Ganjil Juli–Desember, Genap Januari–Juni">
  {#if pairs.length > 1}
    <Segmented
      label="Pilih perbandingan"
      options={pairs.map(([a, b], i) => ({ value: String(i), label: `${a.label.split(" ")[0]} vs ${b.label.split(" ")[0]} ${b.label.split(" ")[1]}` }))}
      bind:value={pair}
    />
  {/if}
</PageHeader>

<main class="mx-auto flex max-w-[430px] flex-col gap-8 px-5 pt-6 pb-12">
  {#if error}
    <p role="alert" class="rounded-[var(--radius-control)] bg-absent-soft p-3 text-sm font-semibold text-absent-ink">{error}</p>
  {:else if history === null}
    <p class="text-sm text-ink-2">Memuat data…</p>
  {:else if !current}
    <p class="rounded-[var(--radius-card)] border border-dashed border-rule p-6 text-center text-sm text-ink-2">
      Perbandingan muncul setelah kamu punya presensi di dua semester
    </p>
  {:else}
    {#if diff !== null}
      <section aria-label="Perubahan">
        <p class="text-lg leading-snug">
          Kehadiranmu di {current[0].label} <span class="font-bold">{current[0].percent}%</span>,
          {diff > 0 ? `naik ${diff} poin` : diff < 0 ? `turun ${-diff} poin` : "sama"} dibanding {current[1].label}
        </p>
      </section>
    {/if}

    <section>
      <h2 class="text-sm font-semibold">Rata-rata kehadiran</h2>
      <ul class="mt-2">
        {#each current as s, i (s.label)}
          <li class="flex h-12 items-center gap-3">
            <span class="w-32 text-sm">{s.label}</span>
            <span class="h-2 flex-1 overflow-hidden rounded-full bg-sunken">
              <span class="block h-full rounded-full {i === 0 ? 'bg-action' : 'bg-ink-3'}" style="width: {s.percent ?? 0}%"></span>
            </span>
            <span class="w-11 text-right text-sm font-bold">{s.percent === null ? "–" : `${s.percent}%`}</span>
          </li>
        {/each}
      </ul>
    </section>

    <section>
      <h2 class="text-sm font-semibold">Rincian</h2>
      <table class="mt-2 w-full text-[15px]">
        <thead>
          <tr class="border-b border-rule text-left text-[13px] text-ink-3">
            <th class="py-2 font-normal"><span class="sr-only">Ukuran</span></th>
            <th class="py-2 text-right font-normal">{current[0].label.split(" ")[0]}</th>
            <th class="py-2 text-right font-normal">{current[1].label.split(" ")[0]}</th>
          </tr>
        </thead>
        <tbody>
          {#each [["Jam belajar", `${current[0].hours} jam`, `${current[1].hours} jam`], ["Pertemuan dihadiri", current[0].attended, current[1].attended], ["Izin / sakit", current[0].excused, current[1].excused]] as [label, now, before] (label)}
            <tr class="border-b border-rule">
              <th scope="row" class="py-3 text-left font-normal text-ink-2">{label}</th>
              <td class="py-3 text-right font-bold">{now}</td>
              <td class="py-3 text-right text-ink-2">{before}</td>
            </tr>
          {/each}
        </tbody>
      </table>
    </section>
  {/if}
</main>
