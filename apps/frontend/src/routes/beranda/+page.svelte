<script lang="ts">
  import { api, session, type Attendance, type ClassSummary, type TodayClass } from "$lib/api";
  import { classState, summary } from "$lib/attendance";
  import { handleError, requireLogin } from "$lib/auth";
  import BottomNav from "$lib/BottomNav.svelte";

  const user = session.user;
  let classes = $state<TodayClass[] | null>(null);
  let history = $state<Attendance[]>([]);
  let enrolled = $state(true);
  let error = $state("");
  const stats = $derived(summary(history));

  const tiles = [
    { href: "/kelas", label: "Kelas Saya", icon: "tile-book" },
    { href: "/riwayat", label: "Riwayat", icon: "tile-history" },
    { href: "/izin", label: "Izin / Sakit", icon: "tile-file" },
    { href: "/cari", label: "Cari Sesi", icon: "tile-search" },
  ];

  $effect(() => {
    if (!requireLogin()) return;
    Promise.all([api<TodayClass[]>("/schedules/today"), api<Attendance[]>("/attendances"), api<ClassSummary[]>("/schedules")])
      .then(([today, all, weekly]) => {
        classes = today;
        history = all;
        enrolled = weekly.length > 0;
      })
      .catch((e) => handleError(e, (m) => (error = m)));
  });
</script>

<main class="mx-auto flex min-h-dvh max-w-[430px] flex-col gap-3.5 px-5 pt-[52px] pb-24">
  <header class="flex items-center justify-between">
    <div class="flex items-center gap-2.5">
      <div class="bg-brand flex size-10 items-center justify-center rounded-full text-base font-bold text-white">
        {user?.name?.[0]?.toUpperCase() ?? "?"}
      </div>
      <div class="flex flex-col gap-px">
        <p class="text-[15px] font-semibold">Halo, {user?.name?.split(" ")[0]}</p>
        <p class="text-[11px] text-text-secondary">{user?.email}</p>
      </div>
    </div>
    <div class="flex size-10 items-center justify-center rounded-full bg-surface">
      <img src="/icons/bell.svg" alt="" width="20" height="20" class="icon-ink" />
    </div>
  </header>

  <section class="bg-hero relative flex flex-col gap-3.5 overflow-hidden rounded-[20px] p-5 shadow-[0_10px_24px_rgba(79,69,229,0.28)]">
    <img src="/icons/hero-decor-1.svg" alt="" width="150" height="150" class="absolute top-[-55px] left-[225px]" />
    <img src="/icons/hero-decor-2.svg" alt="" width="90" height="90" class="absolute top-[95px] left-[160px]" />
    <div class="relative flex items-start justify-between">
      <div class="flex flex-col gap-0.5">
        <p class="text-xs font-medium text-white/85">Kehadiran Kamu</p>
        <p class="text-[38px] font-bold text-white">{stats.percent ?? "–"}{stats.percent !== null ? "%" : ""}</p>
      </div>
      <span class="rounded-[10px] bg-background/20 px-2.5 py-[5px] text-[11px] font-semibold text-white">{stats.grade}</span>
    </div>
    <div class="relative h-2 overflow-hidden rounded bg-background/25">
      <div class="h-2 rounded bg-background" style="width: {stats.percent ?? 0}%"></div>
    </div>
    <div class="relative flex gap-1.5">
      {#each [[stats.hadir, "Hadir"], [stats.izin, "Izin"], [stats.alpa, "Alpa"]] as [count, label]}
        <span class="flex items-center gap-[5px] rounded-[10px] bg-background/18 px-2.5 py-[5px] text-[11px] font-medium text-white">
          <img src="/icons/dot-white.svg" alt="" width="6" height="6" />{count} {label}
        </span>
      {/each}
    </div>
  </section>

  <nav class="flex gap-2.5">
    {#each tiles as tile}
      <a href={tile.href} class="flex flex-1 flex-col items-center justify-center gap-1.5 rounded-[14px] border border-border bg-background px-1 py-2.5">
        <span class="flex size-[34px] items-center justify-center rounded-full bg-primary-light">
          <img src="/icons/{tile.icon}.svg" alt="" width="18" height="18" />
        </span>
        <span class="text-[10.5px] font-medium">{tile.label}</span>
      </a>
    {/each}
  </nav>

  <section class="flex flex-col gap-2">
    <div class="flex items-center justify-between">
      <h2 class="text-sm font-bold">Kelas Hari Ini</h2>
      <a href="/kelas" class="text-xs font-medium text-primary">Lihat jadwal</a>
    </div>
    {#if error}
      <p role="alert" class="rounded-[14px] bg-danger-soft p-3 text-[13px] text-danger-text">{error}</p>
    {:else if classes === null}
      <p class="rounded-[14px] bg-surface p-3 text-[13px] text-text-secondary">Memuat jadwal…</p>
    {:else if classes.length === 0}
      <a href="/kelas" class="flex flex-col items-center gap-1.5 rounded-2xl border border-dashed border-border bg-background px-4 py-[18px] text-center">
        <span class="flex size-11 items-center justify-center rounded-full bg-primary-light">
          <img src="/icons/calendar.svg" alt="" width="22" height="22" />
        </span>
        {#if enrolled}
          <span class="text-sm font-semibold">Tidak ada kelas hari ini</span>
          <span class="text-[11.5px] text-text-secondary">Nikmati harimu! Cek jadwal minggu ini di menu Kelas.</span>
        {:else}
          <span class="text-sm font-semibold">Belum ada kelas terdaftar</span>
          <span class="text-[11.5px] text-text-secondary">Jadwal akan muncul setelah kamu terdaftar di kelas.</span>
        {/if}
      </a>
    {:else}
      {#each classes as c (c.id)}
        {@const state = classState(c)}
        <div class="flex items-center gap-3 rounded-[14px] bg-surface p-3">
          <a href="/presensi/{c.id}" class="flex min-w-0 flex-1 items-center gap-3">
            <span class="flex flex-col items-center gap-0.5">
              <span class="text-[13px] font-bold">{c.start_time}</span>
              <span class="text-[11px] text-text-secondary">{c.end_time}</span>
            </span>
            <span class="h-9 w-[3px] shrink-0 rounded-sm {state.bar}"></span>
            <span class="flex min-w-0 flex-1 flex-col gap-[3px]">
              <span class="truncate text-[13px] font-semibold">{c.subject}</span>
              <span class="flex items-center gap-1.5 text-[11px] text-text-secondary">
                {#if state.chip}
                  <span class="rounded-lg px-2 py-px font-semibold {state.chip.tone}">{state.chip.label}</span>
                {/if}
                <span class="truncate">{state.detail}</span>
              </span>
            </span>
          </a>
          {#if c.attendance?.status === "absent"}
            <a href="/izin" class="shrink-0 text-[11px] font-medium text-primary">Ajukan izin</a>
          {/if}
        </div>
      {/each}
    {/if}
  </section>
</main>

<BottomNav />
