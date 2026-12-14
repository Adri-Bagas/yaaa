<script lang="ts">
  import { api, getMe, type Attendance, type ClassSummary, type Me, type TodayClass } from "$lib/api";
  import { STATUS_LABEL, STATUS_TONE, WINDOW_LABEL, summary } from "$lib/attendance";
  import { handleError, requireLogin } from "$lib/auth";
  import { comms, todayWIB } from "$lib/comms.svelte";
  import InquiryModal from "$lib/comms/InquiryModal.svelte";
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
  let inquiryTarget = $state<TodayClass | null>(null);
  let inquiryOpen = $state(false);
  const stats = $derived(summary(history));
  const todayStr = $derived(todayWIB(now));

  function existingInquiry(scheduleId: number) {
    return comms.threads.find(
      (t) => t.kind === "lesson_inquiry" && t.ref_schedule_id === scheduleId && t.lesson_date === todayStr,
    );
  }

  function canDispute(c: TodayClass): boolean {
    const a = c.attendance;
    return c.window === "closed" || c.window === "over" || a?.status === "absent" || a?.status === "late";
  }

  // Jam ke-N follows the order of today's lessons
  const period = (c: TodayClass) => (classes ?? []).findIndex((x) => x.id === c.id) + 1;

  const todayAttended = $derived(
    (classes ?? []).filter((c) => c.attendance && (c.attendance.status === "present" || c.attendance.status === "late")).length,
  );

  // Priority: open check-in waiting -> currently in-session by clock -> open window already checked in
  const currentLesson = $derived.by(() => {
    if (!classes?.length) return null;
    const m = minutesNow(now);
    return (
      classes.find((c) => c.window === "open" && !c.attendance) ??
      classes.find((c) => m >= minutesOf(c.start_time) && m < minutesOf(c.end_time)) ??
      classes.find((c) => c.window === "open") ??
      null
    );
  });

  const nextUpcoming = $derived((classes ?? []).find((c) => c.window === "upcoming") ?? null);
  const nextUpcomingMins = $derived(
    nextUpcoming ? Math.ceil(minutesOf(nextUpcoming.start_time) - minutesNow(now)) : null,
  );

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
      getMe(),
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

<header class="bg-band px-5 pt-[calc(var(--safe-top)+20px)] pb-5 text-band-ink">
  <div class="mx-auto max-w-[390px]">
    <div class="flex items-center justify-between gap-3">
      <h1 class="truncate text-[22px] font-bold">{longDate(now)}</h1>
      {#if me?.student?.study_group}
        <span class="shrink-0 rounded-[var(--radius-chip)] bg-white/15 px-2.5 py-0.5 text-xs font-semibold text-band-ink">
          Kelas {me.student.study_group}
        </span>
      {/if}
    </div>
    <p class="mt-1.5 flex items-center gap-1.5 text-sm text-band-ink-2">
      <Icon name="clock" size={15} class="shrink-0" />
      <span class="truncate">
        Sekarang <span class="font-semibold text-band-ink">{clock(now)} WIB</span>{me?.name ? ` · ${me.name}` : ""}
      </span>
    </p>
  </div>
</header>

<main class="mx-auto flex max-w-[430px] flex-col gap-5 px-5 pt-5 pb-28">
  {#if error}
    <p role="alert" class="rounded-[var(--radius-control)] bg-absent-soft p-3 text-sm font-semibold text-absent-ink">{error}</p>
  {/if}

  {#if comms.todayBanners.length > 0}
    <section aria-label="Info hari ini" class="space-y-2">
      {#each comms.todayBanners as banner (banner.id)}
        <a
          href="/pesan?tab=ruang&channel={banner.channel_id}"
          class="block rounded-[var(--radius-card)] border border-rule border-l-4 border-l-band bg-raised p-3.5 shadow-[var(--shadow-card)] transition-colors hover:bg-sunken"
        >
          <p class="text-[11px] font-bold tracking-wide text-action uppercase">Info Hari Ini</p>
          <p class="mt-0.5 line-clamp-2 text-sm font-semibold text-ink">{banner.body}</p>
        </a>
      {/each}
    </section>
  {/if}

  <!-- 1. Highlight Absensi -->
  <section aria-labelledby="highlight-absensi">
    {#if classes === null && !error}
      <div class="animate-pulse rounded-[var(--radius-card)] border border-rule bg-raised p-4 shadow-[var(--shadow-card)]">
        <div class="h-3 w-32 rounded bg-sunken"></div>
        <div class="mt-3 h-8 w-20 rounded bg-sunken"></div>
        <div class="mt-3 h-2 w-full rounded-full bg-sunken"></div>
        <div class="mt-3 grid grid-cols-3 gap-2">
          <div class="h-14 rounded-[var(--radius-control)] bg-sunken"></div>
          <div class="h-14 rounded-[var(--radius-control)] bg-sunken"></div>
          <div class="h-14 rounded-[var(--radius-control)] bg-sunken"></div>
        </div>
      </div>
    {:else}
      <div class="rounded-[var(--radius-card)] border border-rule bg-raised p-4 shadow-[var(--shadow-card)]">
        <div class="flex items-start justify-between gap-3">
          <div>
            <h2 id="highlight-absensi" class="text-xs font-semibold tracking-wide text-ink-3 uppercase">
              Ringkasan absensimu
            </h2>
            <div class="mt-1 flex items-baseline gap-2.5">
              <span class="text-3xl font-bold tracking-tight text-ink">
                {stats.percent !== null ? `${stats.percent}%` : "–"}
              </span>
              {#if classes && classes.length > 0}
                <span class="rounded-[var(--radius-chip)] bg-sunken px-2 py-0.5 text-xs font-semibold text-ink-2">
                  {todayAttended}/{classes.length} hari ini
                </span>
              {/if}
            </div>
          </div>
          <a
            href="/statistik"
            class="-mr-2 inline-flex min-h-11 items-center gap-1 rounded-[var(--radius-control)] px-2.5 text-xs font-semibold text-action transition-colors hover:bg-sunken"
          >
            <span>Rekap</span>
            <Icon name="next" size={16} />
          </a>
        </div>

        <div class="mt-3 h-2 overflow-hidden rounded-full bg-sunken" aria-hidden="true">
          <div
            class="h-full rounded-full bg-present transition-[width] duration-300"
            style="width: {stats.percent ?? 0}%"
          ></div>
        </div>

        <div class="mt-3 grid grid-cols-3 gap-2 text-center">
          <div class="rounded-[var(--radius-control)] bg-present-soft px-2 py-2 text-present-ink">
            <span class="block text-lg font-bold leading-tight">{stats.hadir}</span>
            <span class="block text-[11px] font-semibold">Hadir</span>
          </div>
          <div class="rounded-[var(--radius-control)] bg-leave-soft px-2 py-2 text-leave-ink">
            <span class="block text-lg font-bold leading-tight">{stats.izin}</span>
            <span class="block text-[11px] font-semibold">Izin/Sakit</span>
          </div>
          <div class="rounded-[var(--radius-control)] bg-absent-soft px-2 py-2 text-absent-ink">
            <span class="block text-lg font-bold leading-tight">{stats.alpa}</span>
            <span class="block text-[11px] font-semibold">Alpa</span>
          </div>
        </div>
      </div>
    {/if}
  </section>

  <!-- 2. Jadwal yang Sedang Berjalan Sekarang -->
  <section aria-labelledby="sedang-berjalan" class="space-y-2.5">
    <div class="flex items-center justify-between gap-2">
      <h2 id="sedang-berjalan" class="flex items-center gap-2 text-sm font-bold text-ink">
        {#if currentLesson}
          <span aria-hidden="true" class="size-2 rounded-full bg-now"></span>
        {:else}
          <Icon name="clock" size={15} class="text-ink-3" />
        {/if}
        <span>Sedang berjalan</span>
      </h2>
      <span class="text-xs font-semibold text-ink-3">{clock(now)} WIB</span>
    </div>

    {#if classes === null && !error}
      <div class="animate-pulse rounded-[var(--radius-card)] border border-rule bg-raised p-4 shadow-[var(--shadow-card)]">
        <div class="h-3.5 w-36 rounded bg-sunken"></div>
        <div class="mt-2.5 h-5 w-48 rounded bg-sunken"></div>
        <div class="mt-3 h-12 rounded-full bg-sunken"></div>
      </div>
    {:else if currentLesson}
      {@const a = currentLesson.attendance}
      {@const open = currentLesson.window === "open"}
      {@const justIn = !!a && (a.status === "present" || a.status === "late") && open}
      <div class="rounded-[var(--radius-card)] border-2 border-action/40 bg-raised p-4 shadow-[var(--shadow-card)]">
        <div class="flex items-center justify-between gap-2">
          <span class="text-xs font-semibold text-ink-2">
            Jam ke-{period(currentLesson)} · {hhmm(currentLesson.start_time)}–{hhmm(currentLesson.end_time)}
          </span>
          {#if a}
            <span class="inline-flex items-center gap-1.5 rounded-[var(--radius-chip)] px-2 py-0.5 text-xs font-semibold {STATUS_TONE[a.status]}">
              <StatusMark status={a.status} size={10} />{STATUS_LABEL[a.status]}
            </span>
          {:else if open}
            <span class="rounded-[var(--radius-chip)] bg-present-soft px-2 py-0.5 text-xs font-semibold text-present-ink">
              Absen dibuka
            </span>
          {:else}
            <span class="rounded-[var(--radius-chip)] bg-sunken px-2 py-0.5 text-xs font-semibold text-ink-2">
              {WINDOW_LABEL[currentLesson.window]}
            </span>
          {/if}
        </div>

        <a href="/presensi/{currentLesson.id}" class="group mt-2 flex items-center justify-between gap-2">
          <span class="flex min-w-0 items-center gap-2 text-lg font-bold text-ink">
            <span class="size-3 shrink-0 rounded-[2px]" style="background: {subjectTone(currentLesson.subject)}"></span>
            <span class="truncate group-hover:underline group-hover:underline-offset-4">{currentLesson.subject}</span>
          </span>
          <Icon name="next" size={18} class="shrink-0 text-ink-3" />
        </a>

        <p class="mt-1.5 flex flex-wrap items-center gap-x-2 gap-y-1 text-sm text-ink-2">
          <span class="inline-flex items-center gap-1">
            <Icon name="room" size={14} class="shrink-0 text-ink-3" />
            <span>{currentLesson.room}</span>
          </span>
          {#if a?.check_in_time}
            <span>· Masuk {clock(new Date(a.check_in_time))}</span>
          {:else if !a && currentLesson.needs_location && open}
            <span class="inline-flex items-center gap-1 text-xs font-semibold text-ink-2">
              <Icon name="map-pin" size={13} />
              <span>Cek lokasi, nyalakan GPS</span>
            </span>
          {/if}
        </p>

        {#if (open && !a) || justIn || currentLesson.window === "closed"}
          <div class="mt-3.5">
            <WindowStrip start={currentLesson.start_time} end={currentLesson.end_time} {now} filled={justIn} />
          </div>
        {/if}

        {#if open && !a}
          <div class="mt-3">
            <SlideCheckIn
              label="Geser untuk absen"
              busyLabel={currentLesson.needs_location ? "Mencari lokasimu…" : "Mencatat…"}
              onCheckIn={() => checkIn(currentLesson)}
            />
          </div>
          {#if checkInError}
            <p role="alert" class="mt-2.5 rounded-[var(--radius-control)] bg-absent-soft p-3 text-sm font-semibold text-absent-ink">
              {checkInError}
            </p>
            {#if currentLesson.needs_location}
              <p class="mt-2 text-[13px] text-ink-2">
                Sudah di kelas tapi lokasi tetap gagal? Minta guru mapel mencatat kehadiranmu, guru bisa mengoreksi status
              </p>
            {/if}
          {/if}
        {/if}

        {#if a?.status === "absent"}
          <a href="/izin" class="mt-2 inline-flex min-h-11 items-center text-sm font-semibold text-action hover:underline">
            Ajukan izin untuk hari ini
          </a>
        {/if}
      </div>
    {:else if classes}
      <div class="rounded-[var(--radius-card)] border border-rule bg-raised p-4 shadow-[var(--shadow-card)]">
        {#if nextUpcoming}
          <p class="text-sm font-semibold text-ink">Tidak ada pelajaran saat ini</p>
          <p class="mt-1 text-sm text-ink-2">
            Berikutnya: <span class="font-semibold text-ink">{nextUpcoming.subject}</span> (Jam ke-{period(nextUpcoming)})
          </p>
          <p class="mt-0.5 text-xs text-ink-3">
            {hhmm(nextUpcoming.start_time)}–{hhmm(nextUpcoming.end_time)} · {nextUpcoming.room}
            {#if nextUpcomingMins !== null}
              · {nextUpcomingMins > 0 && nextUpcomingMins <= 60
                ? `Mulai ${nextUpcomingMins} menit lagi`
                : `Mulai pukul ${hhmm(nextUpcoming.start_time)}`}
            {/if}
          </p>
        {:else if classes.length > 0}
          <p class="text-sm font-semibold text-ink">Semua pelajaran hari ini sudah selesai</p>
          <p class="mt-1 text-xs text-ink-2">Cek ringkasan kehadiranmu di menu Rekap atau jadwal esok hari di menu Jadwal.</p>
        {:else if enrolled}
          <div class="py-2 text-center">
            <p class="font-semibold text-ink">Tidak ada pelajaran hari ini</p>
            <p class="mt-1 text-sm text-ink-2">Jadwal minggu ini ada di menu Jadwal</p>
            <a
              href="/kelas"
              class="mt-3 inline-flex h-11 items-center rounded-[var(--radius-control)] px-4 text-sm font-semibold text-action transition-colors hover:bg-sunken"
            >
              Buka jadwal
            </a>
          </div>
        {:else}
          <div class="py-2 text-center">
            <p class="font-semibold text-ink">Belum terdaftar di kelas mana pun</p>
            <p class="mt-1 text-sm text-ink-2">Jadwal muncul setelah wali kelas atau TU mendaftarkanmu</p>
          </div>
        {/if}
      </div>
    {/if}
  </section>

  <!-- 3. Jadwal Saya Hari Ini -->
  {#if classes === null && !error}
    <section aria-labelledby="jadwal-hari-ini" class="space-y-2.5">
      <h2 id="jadwal-hari-ini" class="text-sm font-bold text-ink">Jadwalmu hari ini</h2>
      <div class="animate-pulse divide-y divide-rule overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
        {#each [1, 2, 3] as n (n)}
          <div class="flex gap-3 p-4">
            <div class="h-10 w-12 rounded bg-sunken"></div>
            <div class="flex-1 space-y-2">
              <div class="h-4 w-36 rounded bg-sunken"></div>
              <div class="h-3 w-24 rounded bg-sunken"></div>
            </div>
          </div>
        {/each}
      </div>
    </section>
  {:else if classes && classes.length > 0}
    <section aria-labelledby="jadwal-hari-ini" class="space-y-2.5">
      <div class="flex items-center justify-between gap-2">
        <h2 id="jadwal-hari-ini" class="text-sm font-bold text-ink">
          Jadwalmu hari ini <span class="font-normal text-ink-3">({classes.length} jam)</span>
        </h2>
        <a
          href="/kelas"
          class="-mr-2 inline-flex min-h-11 items-center gap-1 rounded-[var(--radius-control)] px-2.5 text-xs font-semibold text-action transition-colors hover:bg-sunken"
        >
          <span>Mingguan</span>
          <Icon name="next" size={16} />
        </a>
      </div>

      <ol class="overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
        {#each classes as c (c.id)}
          {@const a = c.attendance}
          {@const isCurrent = currentLesson?.id === c.id}
          <li class="grid grid-cols-[64px_1fr] border-b border-rule last:border-b-0 {isCurrent ? 'bg-action-soft/35' : ''}">
            <div class="py-3.5 pl-4 text-sm font-bold">
              <span class="block text-[11px] font-semibold text-ink-3">ke-{period(c)}</span>
              {hhmm(c.start_time)}<span class="block font-normal text-ink-3">{hhmm(c.end_time)}</span>
            </div>
            <div class="min-w-0 border-l border-rule py-3.5 pr-4 pl-3">
              <a href="/presensi/{c.id}" class="group block">
                <p class="flex items-center justify-between gap-2 font-bold">
                  <span class="flex min-w-0 items-center gap-2">
                    <span class="size-2.5 shrink-0 rounded-[2px]" style="background: {subjectTone(c.subject)}"></span>
                    <span class="truncate group-hover:underline group-hover:underline-offset-4">{c.subject}</span>
                  </span>
                  {#if isCurrent}
                    <span class="shrink-0 rounded-[var(--radius-chip)] bg-action-soft px-2 py-0.5 text-[11px] font-semibold text-action">
                      Sekarang
                    </span>
                  {/if}
                </p>
                <p class="mt-1 flex flex-wrap items-center gap-x-2 gap-y-1 text-sm text-ink-2">
                  {#if a}
                    <span class="inline-flex items-center gap-1.5 rounded-[var(--radius-chip)] px-2 py-0.5 text-[12px] font-semibold {STATUS_TONE[a.status]}">
                      <StatusMark status={a.status} size={10} />{STATUS_LABEL[a.status]}
                    </span>
                    <span>{c.room}{a.check_in_time ? ` · ${clock(new Date(a.check_in_time))}` : ""}</span>
                  {:else}
                    <span>{c.room} · {WINDOW_LABEL[c.window]}</span>
                    {#if c.needs_location && (c.window === "upcoming" || c.window === "open")}
                      <span class="inline-flex items-center gap-1 text-xs"><Icon name="map-pin" size={13} />GPS</span>
                    {/if}
                  {/if}
                </p>
              </a>
              {#if a?.status === "absent" && !isCurrent}
                <a href="/izin" class="mt-1.5 inline-flex min-h-11 items-center text-sm font-semibold text-action hover:underline">
                  Ajukan izin untuk hari ini
                </a>
              {/if}
              {#if comms.available && canDispute(c)}
                {@const existing = existingInquiry(c.id)}
                {#if existing}
                  <a
                    href="/pesan?tab=diskusi&thread={existing.id}"
                    class="mt-1 inline-flex min-h-11 items-center text-xs font-semibold text-action hover:underline"
                  >
                    Lihat sanggah kehadiran
                  </a>
                {:else}
                  <button
                    type="button"
                    onclick={() => {
                      inquiryTarget = c;
                      inquiryOpen = true;
                    }}
                    class="mt-1 inline-flex min-h-11 items-center text-xs font-semibold text-ink-2 hover:text-action hover:underline"
                  >
                    Sanggah kehadiran
                  </button>
                {/if}
              {/if}
            </div>
          </li>
        {/each}
      </ol>

      {#if classes.some((c) => !c.attendance)}
        <a
          href="/izin"
          class="flex h-12 items-center justify-between gap-2 rounded-[var(--radius-control)] border border-rule bg-raised px-4 text-sm font-semibold shadow-[var(--shadow-card)] transition-colors hover:bg-sunken"
        >
          <span class="flex items-center gap-2">
            <Icon name="plus" size={18} class="shrink-0 text-ink-3" />
            <span>Tidak bisa sekolah hari ini? Ajukan izin atau sakit</span>
          </span>
          <Icon name="next" size={18} class="shrink-0 text-ink-3" />
        </a>
      {/if}
    </section>
  {/if}
</main>

<BottomNav />

{#if inquiryTarget}
  <InquiryModal
    bind:open={inquiryOpen}
    scheduleId={inquiryTarget.id}
    subject={inquiryTarget.subject}
    lessonDate={todayStr}
  />
{/if}
