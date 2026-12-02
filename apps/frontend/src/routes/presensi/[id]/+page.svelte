<script lang="ts">
  import { page } from "$app/state";
  import { api, type Attendance, type TodayClass } from "$lib/api";
  import { STATUS_LABEL, STATUS_TONE } from "$lib/attendance";
  import { handleError, requireLogin } from "$lib/auth";
  import { checkInBody } from "$lib/location";
  import PageHeader from "$lib/PageHeader.svelte";
  import { clock, hhmm, longDate } from "$lib/time";
  import Icon from "$lib/ui/Icon.svelte";
  import SlideCheckIn from "$lib/ui/SlideCheckIn.svelte";
  import StatusMark from "$lib/ui/StatusMark.svelte";
  import WindowStrip from "$lib/ui/WindowStrip.svelte";

  const id = Number(page.params.id);
  let cls = $state<TodayClass | null>(null);
  let error = $state("");
  let now = $state(new Date());

  const attended = $derived(cls?.attendance && ["present", "late"].includes(cls.attendance.status) ? cls.attendance : null);
  const closedMessage: Record<TodayClass["window"], string> = {
    upcoming: "Absen dibuka 10 menit sebelum pelajaran dimulai",
    open: "",
    closed: "Absen ditutup selama pelajaran. Dibuka lagi saat pelajaran selesai",
    over: "Waktu absen untuk pelajaran ini sudah habis",
  };

  $effect(() => {
    if (!requireLogin()) return;
    load();
    const timer = setInterval(() => (now = new Date()), 1000);
    return () => clearInterval(timer);
  });

  async function load() {
    try {
      const today = await api<TodayClass[]>("/schedules/today");
      cls = today.find((c) => c.id === id) ?? null;
      if (!cls) error = "Pelajaran ini tidak ada di jadwal hari ini";
    } catch (e) {
      handleError(e, (m) => (error = m));
    }
  }

  async function checkIn() {
    if (!cls) return false;
    error = "";
    try {
      const attendance = await api<Attendance>("/attendances", {
        method: "POST",
        body: await checkInBody(cls),
      });
      cls = { ...cls, attendance };
      return true;
    } catch (e) {
      handleError(e, (m) => (error = m));
      return false;
    }
  }

</script>

<svelte:head><title>{cls?.subject ?? "Presensi"} · HadirKu</title></svelte:head>

<PageHeader title={cls?.subject ?? "Presensi"} sub={cls ? `${hhmm(cls.start_time)}–${hhmm(cls.end_time)} · ${cls.room}` : undefined} />

<main class="mx-auto flex max-w-[430px] flex-col gap-6 px-5 pt-6 pb-12">
  {#if cls}
    <section class="flex flex-col gap-5">
      <div>
        <p class="text-[56px] leading-none font-bold tracking-tight">{clock(now)}</p>
        <p class="mt-2 text-sm text-ink-2">{longDate(now)} · WIB</p>
      </div>

      <WindowStrip start={cls.start_time} end={cls.end_time} {now} filled={!!attended} size="lg" />

      {#if attended}
        <div class="flex flex-col gap-2" aria-live="polite">
          <p class="flex items-center gap-2 text-xl font-bold">
            <span class="flex size-7 items-center justify-center rounded-full bg-present text-white"><Icon name="check" size={18} /></span>
            Kehadiran tercatat
          </p>
          <p class="flex items-center gap-2 text-sm text-ink-2">
            <span class="rounded-[6px] px-2 py-0.5 text-[13px] font-semibold {STATUS_TONE[attended.status]}">
              {attended.status === "present" ? "Tepat waktu" : "Terlambat"}
            </span>
            {attended.check_in_time ? `${clock(new Date(attended.check_in_time))} WIB` : ""}
          </p>
          <a href="/beranda" class="mt-4 flex h-12 items-center justify-center rounded-[var(--radius-control)] border border-rule bg-raised font-semibold transition-colors hover:bg-sunken">Kembali ke jadwal hari ini</a>
        </div>
      {:else if cls.attendance}
        <p class="flex items-center gap-2 rounded-[var(--radius-card)] bg-raised p-4 text-sm">
          <StatusMark status={cls.attendance.status} />
          Status hari ini sudah tercatat: {STATUS_LABEL[cls.attendance.status]}
        </p>
      {:else if cls.window === "open"}
        <SlideCheckIn label="Geser untuk absen" busyLabel={cls.needs_location ? "Mencari lokasimu…" : "Mencatat…"} onCheckIn={checkIn} />
        {#if cls.needs_location}
          <p class="flex items-center gap-2 text-sm text-ink-2"><Icon name="map-pin" size={16} />Lokasimu dicek saat absen, pastikan kamu di {cls.room}</p>
        {/if}
      {:else}
        <p class="rounded-[var(--radius-card)] bg-raised p-4 text-sm text-ink-2">{closedMessage[cls.window]}</p>
      {/if}
    </section>

    {#if error}
      <p role="alert" class="rounded-[var(--radius-control)] bg-absent-soft p-3 text-sm font-semibold text-absent-ink">{error}</p>
      {#if cls.needs_location}<p class="-mt-3 text-[13px] text-ink-2">Sudah di kelas tapi lokasi tetap gagal? Minta guru mapel mencatat kehadiranmu, guru bisa mengoreksi status</p>{/if}
    {/if}

    {#if !attended}
      <section class="border-t border-rule pt-4">
        <h2 class="text-sm font-semibold">Tidak bisa hadir?</h2>
        <div class="mt-2 flex gap-2">
          <a href="/izin?jenis=izin" class="flex h-12 flex-1 items-center justify-center rounded-[var(--radius-control)] border border-rule bg-raised text-sm font-semibold transition-colors hover:bg-sunken">Ajukan izin</a>
          <a href="/izin?jenis=sakit" class="flex h-12 flex-1 items-center justify-center rounded-[var(--radius-control)] border border-rule bg-raised text-sm font-semibold transition-colors hover:bg-sunken">Lapor sakit</a>
        </div>
      </section>
    {/if}
  {:else if error}
    <p role="alert" class="rounded-[var(--radius-control)] bg-absent-soft p-3 text-sm font-semibold text-absent-ink">{error}</p>
    <a href="/beranda" class="flex h-12 items-center justify-center rounded-[var(--radius-control)] border border-rule bg-raised font-semibold transition-colors hover:bg-sunken">Kembali ke jadwal hari ini</a>
  {:else}
    <p class="text-sm text-ink-2">Memuat pelajaran…</p>
  {/if}
</main>
