<script lang="ts">
  import { goto } from "$app/navigation";
  import { page } from "$app/state";
  import { api, ApiError, session, type Attendance, type TodayClass } from "$lib/api";
  import BottomNav from "$lib/BottomNav.svelte";

  const id = Number(page.params.id);
  let cls = $state<TodayClass | null>(null);
  let error = $state("");
  let submitting = $state(false);
  let now = $state(new Date());

  const time = (d: Date) => d.toLocaleTimeString("id-ID", { hour: "2-digit", minute: "2-digit" }).replace(".", ":");
  const attended = $derived(cls?.attendance && ["present", "late"].includes(cls.attendance.status) ? cls.attendance : null);
  const recordedLabel: Partial<Record<Attendance["status"], string>> = { excused: "Izin", sick: "Sakit", absent: "Tidak hadir" };
  const closedMessage: Record<TodayClass["window"], string> = {
    upcoming: "Absen dibuka 10 menit sebelum kelas dimulai.",
    open: "",
    closed: "Absen ditutup selama kelas. Dibuka lagi saat kelas selesai.",
    over: "Waktu absen untuk kelas ini sudah habis.",
  };

  $effect(() => {
    if (!session.token) {
      goto("/login", { replaceState: true });
      return;
    }
    load();
    const timer = setInterval(() => (now = new Date()), 1000);
    return () => clearInterval(timer);
  });

  async function load() {
    try {
      const today = await api<TodayClass[]>("/schedules/today");
      cls = today.find((c) => c.id === id) ?? null;
      if (!cls) error = "Kelas ini tidak ada di jadwal hari ini.";
    } catch (e) {
      if (e instanceof ApiError && e.status === 401) goto("/login", { replaceState: true });
      else error = (e as Error).message;
    }
  }

  async function checkIn() {
    if (submitting || !cls) return;
    submitting = true;
    error = "";
    try {
      const attendance = await api<Attendance>("/attendances", {
        method: "POST",
        body: JSON.stringify({ schedule_id: id }),
      });
      cls = { ...cls, attendance };
    } catch (e) {
      error = (e as Error).message;
      offset = 0;
    } finally {
      submitting = false;
    }
  }

  // Slide to check in. Tapping the handle also works, as the alternative to dragging (HE-01).
  let track = $state<HTMLDivElement>();
  let offset = $state(0);
  let dragging = $state(false);
  let dragStart = 0;
  let dragged = false;
  const maxOffset = () => (track ? track.clientWidth - 56 - 10 : 0);

  function onDown(e: PointerEvent) {
    dragging = true;
    dragged = false;
    dragStart = e.clientX - offset;
    (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
  }
  function onMove(e: PointerEvent) {
    if (!dragging) return;
    const next = Math.min(Math.max(e.clientX - dragStart, 0), maxOffset());
    if (Math.abs(next - offset) > 2) dragged = true;
    offset = next;
  }
  function onUp() {
    if (!dragging) return;
    dragging = false;
    if (dragged && offset >= maxOffset() * 0.9) {
      offset = maxOffset();
      checkIn();
    } else if (dragged) {
      offset = 0;
    }
  }
  function onClick() {
    if (!dragged) checkIn();
  }
</script>

<main class="mx-auto flex min-h-dvh max-w-[430px] flex-col gap-4 px-5 pt-[52px] pb-24">
  <header class="flex items-center justify-between">
    <h1 class="text-[22px] font-bold">Presensi</h1>
    <span class="flex items-center gap-1.5 rounded-xl bg-surface px-3 py-1.5 text-xs font-medium text-text-secondary">
      <img src="/icons/book-sm.svg" alt="" width="14" height="14" />
      {now.toLocaleDateString("id-ID", { weekday: "short", day: "numeric", month: "short" })}
    </span>
  </header>

  {#if cls}
    <section class="flex items-center gap-3 rounded-2xl bg-surface p-3.5">
      <span class="flex size-11 items-center justify-center rounded-xl bg-primary-soft">
        <img src="/icons/book.svg" alt="" width="22" height="22" />
      </span>
      <span class="flex min-w-0 flex-1 flex-col gap-0.5">
        <span class="text-sm font-semibold">{cls.subject}</span>
        <span class="text-xs text-text-secondary">{cls.start_time} – {cls.end_time} · {cls.room}</span>
      </span>
    </section>

    {#if attended}
      <section class="flex flex-col items-center gap-2.5 py-1.5" aria-live="polite">
        <span class="flex size-28 items-center justify-center rounded-full bg-success-soft">
          <span class="flex size-20 items-center justify-center rounded-full bg-success shadow-[0_6px_16px_rgba(33,196,94,0.35)]">
            <img src="/icons/check-lg.svg" alt="" width="40" height="40" />
          </span>
        </span>
        <p class="text-xl font-bold">Berhasil Absen</p>
        <p class="text-[13px] text-text-secondary">
          {attended.check_in_time ? time(new Date(attended.check_in_time)) : ""} WIB · {cls.room}
        </p>
        {#if attended.status === "present"}
          <span class="rounded-[10px] bg-success-soft px-3 py-[5px] text-xs font-semibold text-success-text">Tepat waktu</span>
        {:else}
          <span class="rounded-[10px] bg-warning-soft px-3 py-[5px] text-xs font-semibold text-warning-text">Terlambat</span>
        {/if}
      </section>
    {:else}
      <div class="flex flex-col items-center gap-0.5 py-1">
        <p class="text-[60px] font-bold tabular-nums">{time(now)}</p>
        <p class="text-xs text-text-secondary">
          WIB · {now.toLocaleDateString("id-ID", { weekday: "long", day: "numeric", month: "long", year: "numeric" })}
        </p>
      </div>

      {#if cls.attendance}
        <p class="rounded-[14px] bg-surface p-3 text-center text-[13px] text-text-secondary">
          Status hari ini sudah tercatat: {recordedLabel[cls.attendance.status]}.
        </p>
      {:else if cls.window === "open"}
        <div bind:this={track} class="relative h-[68px] overflow-hidden rounded-[34px] border border-primary-soft bg-primary-light">
          <div class="bg-brand absolute top-[-1px] left-[-1px] h-[68px] rounded-[34px]" style="width: {offset + 68}px"></div>
          <p class="absolute inset-0 flex items-center justify-center pl-14 text-[15px] font-semibold text-primary">
            {submitting ? "Memproses…" : "Geser untuk Absen"}
          </p>
          <button
            type="button"
            aria-label="Absen sekarang"
            disabled={submitting}
            class="absolute top-[5px] left-[5px] flex size-14 touch-none items-center justify-center rounded-full bg-background shadow-[0_4px_12px_rgba(79,69,229,0.3)] {dragging ? '' : 'transition-transform'}"
            style="transform: translateX({offset}px)"
            onpointerdown={onDown}
            onpointermove={onMove}
            onpointerup={onUp}
            onpointercancel={onUp}
            onclick={onClick}
          >
            <img src="/icons/chevs.svg" alt="" width="22" height="22" />
          </button>
        </div>
      {:else}
        <p class="rounded-[14px] bg-surface p-3 text-center text-[13px] text-text-secondary">{closedMessage[cls.window]}</p>
      {/if}
    {/if}

    {#if error}
      <p role="alert" class="rounded-[14px] bg-danger-soft p-3 text-[13px] font-medium text-danger-text">{error}</p>
    {/if}

    <!-- Disabled once checked in, like the design's success state -->
    <div class="flex gap-3 {attended ? 'pointer-events-none opacity-40' : ''}" aria-disabled={attended ? "true" : undefined}>
      <a href="/izin?jenis=izin" class="flex h-12 flex-1 items-center justify-center gap-2 rounded-[14px] border border-border bg-surface text-[13px] font-semibold">
        <img src="/icons/file.svg" alt="" width="18" height="18" />Izin
      </a>
      <a href="/izin?jenis=sakit" class="flex h-12 flex-1 items-center justify-center gap-2 rounded-[14px] border border-border bg-surface text-[13px] font-semibold">
        <img src="/icons/heart.svg" alt="" width="18" height="18" />Sakit
      </a>
    </div>

    <section class="flex flex-col gap-3 rounded-2xl bg-surface p-3.5">
      <h2 class="text-[13px] font-bold">Aktivitas Hari Ini</h2>
      <div class="flex items-center justify-between">
        <span class="flex items-center gap-2.5 text-[13px] font-medium">
          <img src="/icons/{attended ? 'dot-done' : 'dot-empty'}.svg" alt="" width="10" height="10" />Absen
        </span>
        {#if attended?.check_in_time}
          <span class="text-xs font-bold text-success-text">{time(new Date(attended.check_in_time))}</span>
        {:else}
          <span class="text-xs text-text-secondary">Belum</span>
        {/if}
      </div>
    </section>
  {:else if error}
    <p role="alert" class="rounded-[14px] bg-danger-soft p-3 text-[13px] font-medium text-danger-text">{error}</p>
  {:else}
    <p class="rounded-[14px] bg-surface p-3 text-[13px] text-text-secondary">Memuat kelas…</p>
  {/if}
</main>

<BottomNav />
