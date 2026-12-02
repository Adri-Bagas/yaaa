<script lang="ts">
  import { MediaQuery } from "svelte/reactivity";
  import { api, apiBlob } from "$lib/api";
  import { handleError } from "$lib/auth";
  import { requireRole } from "$lib/roles";
  import { isoDay, type HomeroomGroup, type Recap, type Tally } from "$lib/teacher";
  import { teacherNav } from "$lib/teacher/nav";
  import { subjectTone } from "$lib/time";
  import AppHeader from "$lib/ui/AppHeader.svelte";
  import AppNav from "$lib/ui/AppNav.svelte";
  import Icon from "$lib/ui/Icon.svelte";
  import Segmented from "$lib/ui/Segmented.svelte";
  import StatusMark from "$lib/ui/StatusMark.svelte";
  import { alert, empty, field, textButton } from "$lib/ui/form";

  const wide = new MediaQuery("min-width: 1024px");
  const nav = teacherNav();

  const todayIso = isoDay(new Date());
  const now = new Date();
  // Semester start: 1 July (Ganjil) or 1 January (Genap)
  const semesterStart = isoDay(new Date(now.getFullYear(), now.getMonth() >= 6 ? 6 : 0, 1));

  let groups = $state<HomeroomGroup[] | null>(null);
  let groupId = $state<string>("");
  let from = $state(semesterStart);
  let to = $state(todayIso);
  let view = $state<"students" | "subjects" | "dates">("students");
  let subjectId = $state<number | null>(null);
  let recap = $state<Recap | null>(null);
  let error = $state("");
  let exporting = $state(false);
  let exportError = $state("");

  const group = $derived(groups?.find((g) => String(g.id) === groupId) ?? null);
  const under = $derived(recap?.students.filter((s) => s.under_threshold).length ?? 0);
  const subjectName = $derived(recap?.subjects.find((s) => s.id === subjectId)?.name ?? null);

  $effect(() => {
    if (!requireRole("homeroom")) return;
    api<HomeroomGroup[]>("/homeroom/groups")
      .then((g) => {
        groups = g;
        groupId = String(g[0]?.id ?? "");
      })
      .catch((e) => handleError(e, (m) => (error = m)));
  });

  $effect(() => {
    if (!groupId || !from || !to) return;
    const query = new URLSearchParams({ from, to, ...(subjectId ? { subject_id: String(subjectId) } : {}) });
    recap = null;
    error = "";
    api<Recap>(`/homeroom/groups/${groupId}/recap?${query}`)
      .then((r) => (recap = r))
      .catch((e) => handleError(e, (m) => (error = m)));
  });

  async function exportCsv() {
    exporting = true;
    exportError = "";
    try {
      const blob = await apiBlob(`/homeroom/groups/${groupId}/recap.csv?from=${from}&to=${to}`);
      const url = URL.createObjectURL(blob);
      const a = document.createElement("a");
      a.href = url;
      a.download = `rekap-${group?.name ?? "kelas"}-${from}-${to}.csv`;
      a.click();
      setTimeout(() => URL.revokeObjectURL(url), 1000);
    } catch (e) {
      handleError(e, (m) => (exportError = m));
    } finally {
      exporting = false;
    }
  }

  function pickSubject(id: number) {
    subjectId = id;
    view = "students";
  }

  const pct = (t: Tally) => (t.percent === null ? "–" : `${t.percent}%`);
  const weekday = (iso: string) => new Date(iso).toLocaleDateString("id-ID", { weekday: "short" });
  const monthDay = (iso: string) => new Date(iso).toLocaleDateString("id-ID", { month: "short" });
  const bandField = "h-12 w-full rounded-[var(--radius-control)] border border-white/25 bg-white/10 px-3 text-[15px] text-band-ink [color-scheme:dark] focus:border-band-ink focus:outline-none focus-visible:outline-2 focus-visible:outline-band-ink";
</script>

<svelte:head><title>Wali kelas · HadirKu Guru</title></svelte:head>

<AppHeader
  title={group ? `Kelas ${group.name}` : "Wali kelas"}
  sub={recap ? `${recap.students.length} siswa · ${under ? `${under} di bawah ${recap.threshold}%` : `semua di atas ${recap.threshold}%`}` : "Rekap kehadiran semua mata pelajaran"}
  {nav}
>
  <div class="flex flex-col gap-3 lg:flex-row lg:items-end">
    {#if groups && groups.length > 1}
      <label class="flex flex-col gap-1.5 lg:w-40">
        <span class="text-sm font-semibold text-band-ink-2">Kelas</span>
        <select bind:value={groupId} class={bandField}>
          {#each groups as g (g.id)}<option value={String(g.id)} class="text-ink">{g.name}</option>{/each}
        </select>
      </label>
    {/if}
    <div class="grid grid-cols-2 gap-3 lg:w-[360px]">
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold text-band-ink-2">Dari</span>
        <input type="date" bind:value={from} max={to} class={bandField} />
      </label>
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold text-band-ink-2">Sampai</span>
        <input type="date" bind:value={to} min={from} max={todayIso} class={bandField} />
      </label>
    </div>
    <button type="button" onclick={exportCsv} disabled={exporting || !groupId} class="inline-flex h-12 items-center justify-center rounded-[var(--radius-control)] bg-band-ink px-4 font-semibold text-band transition-opacity hover:opacity-90 disabled:opacity-60 lg:ml-auto">
      {exporting ? "Menyiapkan…" : "Unduh CSV"}
    </button>
  </div>
</AppHeader>

<main class="mx-auto max-w-[430px] pb-24 lg:max-w-[1280px] lg:px-8 lg:pb-12">
  <div class="flex flex-col gap-3 px-5 pt-4 lg:flex-row lg:items-center lg:justify-between lg:px-0">
    <div class="lg:w-[420px]">
      <Segmented
        label="Lihat rekap menurut"
        options={[
          { value: "students", label: "Siswa" },
          { value: "subjects", label: "Mapel" },
          { value: "dates", label: "Tanggal" },
        ]}
        bind:value={view}
      />
    </div>
    <p class="text-[13px] text-ink-3">Persentase = hadir + terlambat dibagi pertemuan yang tercatat</p>
  </div>
  {#if exportError}<p role="alert" class="mx-5 mt-3 {alert} lg:mx-0">{exportError}</p>{/if}

  {#if error}
    <p role="alert" class="m-5 {alert} lg:mx-0">{error}</p>
  {:else if groups && groups.length === 0}
    <p class="m-5 {empty}">Kamu belum ditetapkan sebagai wali kelas. TU yang menetapkannya</p>
  {:else if !recap}
    <p class="p-5 text-sm text-ink-2 lg:px-0">Memuat rekap…</p>
  {:else if view === "students"}
    {#if subjectName}
      <p class="mt-4 flex items-center justify-between gap-2 px-5 text-sm lg:px-0">
        <span>Hanya <span class="font-semibold">{subjectName}</span></span>
        <button type="button" onclick={() => (subjectId = null)} class={textButton}>Semua mapel</button>
      </p>
    {/if}
    {#if recap.students.length === 0}
      <p class="m-5 {empty}">Belum ada siswa di kelas ini</p>
    {:else if wide.current}
      <div class="mt-4 overflow-x-auto">
        <table class="w-full border-t border-rule text-left text-sm">
          <thead class="text-ink-2">
            <tr class="border-b border-rule">
              <th scope="col" class="h-11 w-24 pl-5 font-semibold">NIS</th>
              <th scope="col" class="font-semibold">Nama</th>
              <th scope="col" class="w-28 text-right font-semibold">Kehadiran</th>
              <th scope="col" class="w-24 text-right font-semibold">Pertemuan</th>
              <th scope="col" class="w-20 text-right font-semibold">Hadir</th>
              <th scope="col" class="w-24 text-right font-semibold">Terlambat</th>
              <th scope="col" class="w-16 text-right font-semibold">Izin</th>
              <th scope="col" class="w-16 text-right font-semibold">Sakit</th>
              <th scope="col" class="w-16 pr-5 text-right font-semibold">Alpa</th>
            </tr>
          </thead>
          <tbody>
            {#each recap.students as s (s.id)}
              <tr class="h-14 border-b border-rule {s.under_threshold ? 'bg-raised' : ''}">
                <td class="pl-5 text-ink-3">{s.nis}</td>
                <td class="max-w-0">
                  <span class="flex items-center gap-2">
                    <span class="truncate font-semibold" title={s.name}>{s.name}</span>
                    {#if s.under_threshold}<span class="shrink-0 rounded-[6px] bg-absent-soft px-2 py-0.5 text-[13px] font-semibold text-absent-ink">Di bawah {recap.threshold}%</span>{/if}
                  </span>
                </td>
                <td class="text-right font-bold">{pct(s.tally)}</td>
                <td class="text-right text-ink-2">{s.tally.total}</td>
                <td class="text-right">{s.tally.present}</td>
                <td class="text-right">{s.tally.late}</td>
                <td class="text-right">{s.tally.excused}</td>
                <td class="text-right">{s.tally.sick}</td>
                <td class="pr-5 text-right {s.tally.absent ? 'font-semibold text-absent-ink' : ''}">{s.tally.absent}</td>
              </tr>
            {/each}
          </tbody>
        </table>
      </div>
    {:else}
      <ul class="mt-4 border-t border-rule">
        {#each recap.students as s (s.id)}
          <li class="grid min-h-16 grid-cols-[68px_1fr_auto] items-center border-b border-rule {s.under_threshold ? 'bg-raised' : ''}">
            <span class="pl-5 text-[13px] text-ink-3">{s.nis}</span>
            <span class="min-w-0 border-l border-rule py-3 pl-3">
              <span class="line-clamp-2 font-semibold" title={s.name}>{s.name}</span>
              <span class="block text-[13px] text-ink-2">{s.tally.absent} alpa · {s.tally.excused + s.tally.sick} izin/sakit · {s.tally.total} pertemuan</span>
              {#if s.under_threshold}<span class="mt-1 inline-block rounded-[6px] bg-absent-soft px-2 py-0.5 text-[13px] font-semibold text-absent-ink">Di bawah {recap.threshold}%</span>{/if}
            </span>
            <span class="pr-5 pl-2 text-right font-bold">{pct(s.tally)}</span>
          </li>
        {/each}
      </ul>
    {/if}
  {:else if view === "subjects"}
    {#if recap.subjects.length === 0}
      <p class="m-5 {empty}">Kelas ini belum punya jadwal pelajaran</p>
    {:else}
      <ul class="mt-4 border-t border-rule lg:grid lg:grid-cols-2 lg:border-t-0">
        {#each recap.subjects as sub (sub.id)}
          <li class="border-b border-rule lg:border-t">
            <button type="button" onclick={() => pickSubject(sub.id)} class="grid min-h-16 w-full grid-cols-[1fr_auto] items-center gap-3 px-5 py-3 text-left transition-colors hover:bg-raised">
              <span class="min-w-0">
                <span class="flex items-center gap-2 font-bold"><span class="size-2.5 shrink-0 rounded-[2px]" style="background: {subjectTone(sub.name)}"></span><span class="truncate">{sub.name}</span></span>
                <span class="mt-0.5 block truncate text-sm text-ink-2">{sub.teachers.join(", ") || "Belum ada guru"} · {sub.tally.total} catatan · {sub.tally.absent} alpa</span>
              </span>
              <span class="flex items-center gap-2"><span class="font-bold">{pct(sub.tally)}</span><Icon name="next" size={18} class="text-ink-3" /></span>
            </button>
          </li>
        {/each}
      </ul>
    {/if}
  {:else}
    {#if recap.dates.length === 0}
      <p class="m-5 {empty}">Belum ada presensi di rentang tanggal ini</p>
    {:else}
      <ul class="mt-4 border-t border-rule lg:grid lg:grid-cols-2 lg:border-t-0">
        {#each recap.dates as d (d.date)}
          <li class="border-b border-rule lg:border-t">
            <a href="/guru/wali/hari/{d.date}?kelas={groupId}" class="grid h-16 grid-cols-[68px_1fr_auto] items-center transition-colors hover:bg-raised">
              <span class="pl-5 leading-tight"><span class="block text-lg font-bold">{new Date(d.date).getDate()}</span><span class="text-[13px] text-ink-3">{weekday(d.date)} · {monthDay(d.date)}</span></span>
              <span class="flex min-w-0 flex-wrap items-center gap-x-3 border-l border-rule pl-3 text-[13px] text-ink-2">
                <span class="inline-flex items-center gap-1.5"><StatusMark status="present" size={10} />{d.tally.present + d.tally.late} hadir</span>
                <span class="inline-flex items-center gap-1.5"><StatusMark status="excused" size={10} />{d.tally.excused + d.tally.sick} izin/sakit</span>
                <span class="inline-flex items-center gap-1.5"><StatusMark status="absent" size={10} />{d.tally.absent} alpa</span>
              </span>
              <span class="flex items-center gap-2 pr-5 pl-2"><span class="font-bold">{pct(d.tally)}</span><Icon name="next" size={18} class="text-ink-3" /></span>
            </a>
          </li>
        {/each}
      </ul>
    {/if}
  {/if}
</main>

<AppNav items={nav} />
