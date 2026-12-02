<script lang="ts">
  import { api, type Attendance, type ClassSummary, type Me, type TodayClass } from "$lib/api";
  import { STATUS_LABEL, STATUS_TONE, WINDOW_LABEL, summary } from "$lib/attendance";
  import { handleError, requireLogin } from "$lib/auth";
  import { checkInBody } from "$lib/location";
  import BottomNav from "$lib/BottomNav.svelte";
  import { clock, hhmm, longDate, minutesNow, minutesOf, subjectTone } from "$lib/time";
  import Icon from "$lib/ui/Icon.svelte";
  import SlideCheckIn from "$lib/ui/SlideCheckIn.svelte";
  import StatusMark from "$lib/ui/StatusMark.svelte";
  import WindowStrip from "$lib/ui/WindowStrip.svelte";

  let classes = $state<TodayClass[] | null>(null);
  let history = $state<Attendance[]>([]);
  let me = $state<Me | null>(null);
  let enrolled = $state(true);
  let error = $state("");
  let checkInError = $state("");
  let now = $state(new Date());
  const stats = $derived(summary(history));

  // Jam ke-N follows the order of today's lessons
  const period = (c: TodayClass) => (classes ?? []).findIndex((x) => x.id === c.id) + 1;

  // One line under the date that says what to do next
  const nextLine = $derived.by(() => {
    if (!classes?.length) return "Tidak ada pelajaran hari ini";
    const open = classes.find((c) => c.window === "open" && !c.attendance);
    if (open) return `Absen jam ke-${period(open)} (${open.subject}) sedang dibuka`;
    const upcoming = classes.find((c) => c.window === "upcoming");
    if (upcoming) {
      const mins = Math.ceil(minutesOf(upcoming.start_time) - minutesNow(now));
      return mins <= 60 ? `Jam ke-${period(upcoming)} dimulai ${mins} menit lagi` : `Jam ke-${period(upcoming)} mulai pukul ${hhmm(upcoming.start_time)}`;
    }
    return "Semua pelajaran hari ini sudah lewat";
  });

  async function checkIn(c: TodayClass) {
    checkInError = "";
    try {
      const attendance = await api<Attendance>("/attendances", { method: "POST", body: await checkInBody(c) });
      classes = (classes ?? []).map((x) => (x.id === c.id ? { ...x, attendance } : x));
      history = [attendance, ...history];
      return true;
    } catch (e) {
      handleError(e, (m) => (checkInError = m));
      return false;
    }
  }

  $effect(() => {
    if (!requireLogin()) return;
    Promise.all([
      api<TodayClass[]>("/schedules/today"),
      api<Attendance[]>("/attendances"),
      api<ClassSummary[]>("/schedules"),
      api<Me>("/users/me"),
    ])
      .then(([today, all, weekly, profile]) => {
        classes = today;
        history = all;
        enrolled = weekly.length > 0;
        me = profile;
      })
      .catch((e) => handleError(e, (m) => (error = m)));
    const timer = setInterval(() => (now = new Date()), 30_000);
    return () => clearInterval(timer);
  });
</script>

<svelte:head><title>Hari ini · HadirKu</title></svelte:head>

<header class="bg-band px-5 pt-[max(env(safe-area-inset-top),20px)] pb-5 text-band-ink">
  <div class="mx-auto max-w-[390px]">
    <div class="flex items-baseline justify-between gap-3">
      <h1 class="text-[22px] font-bold">{longDate(now)}</h1>
      {#if me?.student?.study_group}<span class="shrink-0 text-sm text-band-ink-2">Kelas {me.student.study_group}</span>{/if}
    </div>
    <p class="mt-2 text-sm text-band-ink-2">
      Sekarang <span class="font-semibold text-band-ink">{clock(now)}</span> · {nextLine}
    </p>
    {#if stats.percent !== null}
      <p class="mt-1 text-sm text-band-ink-2">
        Kehadiranmu <span class="font-semibold text-band-ink">{stats.percent}%</span> · {stats.hadir} hadir · {stats.izin} izin/sakit · {stats.alpa} alpa
      </p>
    {/if}
  </div>
</header>

<main class="mx-auto max-w-[430px] pb-24">
  <h2 class="sr-only">Jadwal hari ini</h2>
  {#if error}
    <p role="alert" class="m-5 rounded-[var(--radius-control)] bg-absent-soft p-3 text-sm font-semibold text-absent-ink">{error}</p>
  {:else if classes === null}
    <p class="p-5 text-sm text-ink-2">Memuat jadwal…</p>
  {:else if classes.length === 0}
    <div class="m-5 rounded-[var(--radius-card)] border border-dashed border-rule p-6 text-center">
      {#if enrolled}
        <p class="font-semibold">Tidak ada pelajaran hari ini</p>
        <p class="mt-1 text-sm text-ink-2">Jadwal minggu ini ada di menu Jadwal</p>
        <a href="/kelas" class="mt-4 inline-flex h-12 items-center rounded-[var(--radius-control)] px-4 text-sm font-semibold text-action hover:bg-sunken">Buka jadwal</a>
      {:else}
        <p class="font-semibold">Belum terdaftar di kelas mana pun</p>
        <p class="mt-1 text-sm text-ink-2">Jadwal muncul setelah wali kelas atau TU mendaftarkanmu</p>
      {/if}
    </div>
  {:else}
    <ol>
      {#each classes as c (c.id)}
        {@const a = c.attendance}
        {@const open = c.window === "open"}
        {@const justIn = !!a && (a.status === "present" || a.status === "late") && c.window === "open"}
        <li class="grid grid-cols-[68px_1fr] border-b border-rule {open ? 'bg-raised' : ''}">
          <div class="pt-4 pl-5 text-sm font-bold">
            <span class="block text-[12px] font-semibold text-ink-3">ke-{period(c)}</span>
            {hhmm(c.start_time)}<span class="block font-normal text-ink-3">{hhmm(c.end_time)}</span>
          </div>
          <div class="border-l border-rule py-4 pr-5 pl-3">
            <a href="/presensi/{c.id}" class="group block">
              <p class="flex items-center gap-2 font-bold">
                <span class="size-2.5 shrink-0 rounded-[2px]" style="background: {subjectTone(c.subject)}"></span>
                <span class="group-hover:underline group-hover:underline-offset-4">{c.subject}</span>
              </p>
              <p class="mt-1 flex items-center gap-2 text-sm text-ink-2">
                {#if a}
                  <span class="inline-flex items-center gap-1.5 rounded-[6px] px-2 py-0.5 text-[13px] font-semibold {STATUS_TONE[a.status]}">
                    <StatusMark status={a.status} size={10} />{STATUS_LABEL[a.status]}
                  </span>
                  {c.room}{a.check_in_time ? ` · ${clock(new Date(a.check_in_time))}` : ""}
                {:else}
                  {c.room} · {WINDOW_LABEL[c.window]}
                  {#if c.needs_location && (c.window === "upcoming" || c.window === "open")}<span class="inline-flex items-center gap-1"><Icon name="map-pin" size={14} />Cek lokasi, nyalakan GPS</span>{/if}
                {/if}
              </p>
            </a>
            {#if (open && !a) || justIn}
              <div class="mt-4"><WindowStrip start={c.start_time} end={c.end_time} {now} filled={justIn} /></div>
            {/if}
            {#if open && !a}
              <div class="mt-3"><SlideCheckIn label="Geser untuk absen" busyLabel={c.needs_location ? "Mencari lokasimu…" : "Mencatat…"} onCheckIn={() => checkIn(c)} /></div>
              {#if checkInError}
                <p role="alert" class="mt-2 rounded-[var(--radius-control)] bg-absent-soft p-3 text-sm font-semibold text-absent-ink">{checkInError}</p>
                {#if c.needs_location}<p class="mt-2 text-[13px] text-ink-2">Sudah di kelas tapi lokasi tetap gagal? Minta guru mapel mencatat kehadiranmu, guru bisa mengoreksi status</p>{/if}
              {/if}
            {/if}
            {#if a?.status === "absent"}
              <a href="/izin" class="mt-2 inline-flex h-11 items-center text-sm font-semibold text-action hover:underline">Ajukan izin untuk hari ini</a>
            {/if}
          </div>
        </li>
      {/each}
    </ol>
    {#if classes.some((c) => !c.attendance)}
      <a href="/izin" class="mx-5 mt-4 flex h-12 items-center justify-between gap-2 rounded-[var(--radius-control)] border border-rule bg-raised px-4 text-sm font-semibold transition-colors hover:bg-sunken">
        <span class="flex items-center gap-2"><Icon name="plus" size={18} class="shrink-0 text-ink-3" />Tidak bisa sekolah hari ini? Ajukan izin atau sakit</span>
        <Icon name="next" size={18} class="shrink-0 text-ink-3" />
      </a>
    {/if}
  {/if}
</main>

<BottomNav />
