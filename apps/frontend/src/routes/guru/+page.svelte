<script lang="ts">
  import { MediaQuery } from "svelte/reactivity";
  import { api, session } from "$lib/api";
  import { handleError } from "$lib/auth";
  import { requireRole } from "$lib/roles";
  import { serverClock } from "$lib/servertime";
  import type { Counts, Lesson, TeacherToday } from "$lib/teacher";
  import LessonRow from "$lib/teacher/LessonRow.svelte";
  import Roster from "$lib/teacher/Roster.svelte";
  import { teacherNav } from "$lib/teacher/nav";
  import { clock as hhmmNow, longDate, minutesNow, minutesOf } from "$lib/time";
  import AppHeader from "$lib/ui/AppHeader.svelte";
  import AppNav from "$lib/ui/AppNav.svelte";
  import { alert, empty } from "$lib/ui/form";

  const wide = new MediaQuery("min-width: 1024px");
  const nav = teacherNav();

  let today = $state<TeacherToday | null>(null);
  let error = $state("");
  let clock = $state<() => Date>(() => new Date());
  let now = $state(new Date());
  let selected = $state<number | null>(null);

  const lessons = $derived(today?.lessons ?? []);
  const current = $derived(lessons.find((l) => l.id === selected) ?? null);

  // What needs the teacher next, in one line
  const nextLine = $derived.by(() => {
    if (!today) return "";
    if (!lessons.length) return "Tidak ada jadwal mengajar hari ini";
    const open = lessons.find((l) => l.window === "open");
    if (open) return `Absen ${open.subject} ${open.study_group} sedang dibuka · ${open.counts.none} belum absen`;
    const next = lessons.find((l) => l.window === "upcoming");
    if (next) {
      const mins = Math.ceil(minutesOf(next.start_time) - minutesNow(now));
      return mins <= 60 ? `${next.subject} ${next.study_group} dimulai ${mins} menit lagi` : `Berikutnya ${next.subject} ${next.study_group}`;
    }
    return "Semua pelajaran hari ini sudah lewat";
  });

  async function load() {
    try {
      const next = await api<TeacherToday>("/teacher/today");
      today = next;
      clock = serverClock(next.now);
      now = clock();
      // Desktop opens the lesson that matters now: open window first, then the next one, then the last
      if (selected === null || !next.lessons.some((l) => l.id === selected)) {
        const pick = next.lessons.find((l) => l.window === "open") ?? next.lessons.find((l) => l.window === "upcoming" || l.window === "closed") ?? next.lessons.at(-1);
        selected = pick?.id ?? null;
      }
    } catch (e) {
      handleError(e, (m) => (error = m));
    }
  }

  $effect(() => {
    if (!requireRole("teacher")) return;
    load();
    const tick = setInterval(() => (now = clock()), 15_000);
    const poll = setInterval(() => {
      if (today?.lessons.some((l) => l.window === "open" || l.window === "upcoming")) load();
    }, 20_000);
    return () => {
      clearInterval(tick);
      clearInterval(poll);
    };
  });

  function choose(e: MouseEvent, l: Lesson) {
    if (!wide.current) return; // phone: follow the link to the roster page
    e.preventDefault();
    selected = l.id;
  }

  // Keep the selected row's counts in step with the roster beside it
  function syncCounts(counts: Counts) {
    if (!today || selected === null) return;
    const l = today.lessons.find((x) => x.id === selected);
    if (l && JSON.stringify(l.counts) !== JSON.stringify(counts)) l.counts = counts;
  }
</script>

<svelte:head><title>Hari ini · HadirKu Guru</title></svelte:head>

<AppHeader title={today ? longDate(now) : "Hari ini"} {nav}>
  <p class="-mt-2 text-sm text-band-ink-2">
    {#if today}Sekarang <span class="font-semibold text-band-ink">{hhmmNow(now)}</span> · {nextLine}{:else}{session.user?.name ?? ""}{/if}
  </p>
</AppHeader>

<main class="mx-auto max-w-[430px] pb-24 lg:grid lg:max-w-[1280px] lg:grid-cols-[420px_1fr] lg:items-start lg:gap-0 lg:px-8 lg:pb-12">
  <section aria-labelledby="jadwal-heading" class="lg:sticky lg:top-0 lg:border-r lg:border-rule">
    <h2 id="jadwal-heading" class="px-5 pt-5 pb-2 text-sm font-semibold text-ink-2">Jadwal mengajarmu hari ini</h2>
    {#if error}
      <p role="alert" class="m-5 {alert}">{error}</p>
    {:else if !today}
      <p class="px-5 text-sm text-ink-2">Memuat jadwal…</p>
    {:else if lessons.length === 0}
      <div class="m-5 {empty}">
        <p class="font-semibold text-ink">Tidak ada jadwal mengajar hari ini</p>
        <p class="mt-1">Jadwal mengajar diatur oleh TU. Hubungi TU kalau jadwalmu belum muncul</p>
      </div>
    {:else}
      <ol class="border-t border-rule">
        {#each lessons as l (l.id)}
          <LessonRow lesson={l} {now} href="/guru/pelajaran/{l.id}?tanggal={today.date}" selected={wide.current && l.id === selected} onselect={(e) => choose(e, l)} />
        {/each}
      </ol>
    {/if}
  </section>

  {#if wide.current}
    <section aria-label="Daftar siswa" class="min-w-0">
      {#if current && today}
        {#key current.id}
          <Roster scheduleId={current.id} date={today.date} showHeading onchange={syncCounts} />
        {/key}
      {:else if today && lessons.length}
        <p class="m-8 {empty}">Pilih pelajaran di kiri untuk melihat daftar siswa</p>
      {/if}
    </section>
  {/if}
</main>

<AppNav items={nav} />
